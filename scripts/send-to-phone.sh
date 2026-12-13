#!/usr/bin/env bash
# Builds Tether and hands it to SideStore on a paired iPhone, which installs it over the Tether
# that's there, keeping its keys and devices:
#   scripts/send-to-phone.sh            build from this checkout, then send
#   IPA=path/Tether.ipa scripts/send-to-phone.sh   send a build made before
# It serves the ipa from this Mac for a moment and opens sidestore://install?url=... on the
# iPhone, which needs the iPhone and this Mac on one network. When SideStore doesn't fetch it, the
# ipa goes into SideStore's own folder instead, and SideStore opens: tap + and pick it there.
# Tether is closed first: SideStore's install hangs while Tether runs (README). Once the new build
# is installed, Tether opens again.
# DEVICE picks the iPhone by its UDID when more than one is paired.
# SideStore installs through LocalDevVPN, so it's turned on first (localdevvpn://enable) and off
# again once the build is in. iOS runs one VPN at a time, so another VPN on the iPhone (Proton,
# say) drops while it's on and has to be turned on again. LOCALDEVVPN=skip leaves it alone,
# LOCALDEVVPN_AFTER=on leaves it on afterwards.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
server=
closed=
installed_new=
# Tether closed for the install and not opened again: open it on the way out, whatever failed.
finish() {
    [[ -n $server ]] && kill "$server" 2>/dev/null
    if [[ -n $closed && -z $installed_new ]]; then
        xcrun devicectl device process launch --device "$device" "${tether:-com.vsvirskyi.phoneshare}" >/dev/null 2>&1 &&
            echo "opened Tether again" || echo "open Tether on the iPhone: it was closed for the install" >&2
    fi
    rm -rf "$work"
}
trap finish EXIT

device=${DEVICE:-$(xcrun devicectl list devices 2>/dev/null | awk '/available \(paired\)/ && /physical/ { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9A-F]{8}-[0-9A-F]{16}$/) { print $i; exit } }')}
[[ -n $device ]] || { echo "no paired iPhone is available, connect it by USB or Wi-Fi" >&2; exit 1; }
sidestore=$(xcrun devicectl device info apps --device "$device" 2>/dev/null | awk '$1 == "SideStore" { print $2; exit }')
[[ -n $sidestore ]] || { echo "SideStore isn't installed on $device" >&2; exit 1; }
tether=$(xcrun devicectl device info apps --device "$device" 2>/dev/null | awk '$1 == "Tether" { print $2; exit }')

installed() { xcrun devicectl device info apps --device "$device" 2>/dev/null | awk '$1 == "Tether" { print $NF; exit }'; }
# Where Tether's bundle is: iOS moves it with every install, also of the same build.
bundle() {
    xcrun devicectl device info apps --device "$device" --bundle-id "${tether:-x}" --json-output "$work/apps.json" >/dev/null 2>&1 &&
        python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["result"]["apps"][0]["url"])' "$work/apps.json" 2>/dev/null || true
}
close_tether() {
    local pid
    for pid in $(xcrun devicectl device info processes --device "$device" 2>/dev/null | awk '$2 ~ /\/Tether$/ { print $1 }'); do
        xcrun devicectl device process terminate --device "$device" --pid "$pid" --kill >/dev/null 2>&1 &&
            echo "closed Tether (it would hang the install)" && closed=1
    done
}

if [[ -z ${IPA:-} ]]; then
    version=$(git -C "$root" describe --tags --abbrev=0 2>/dev/null | sed 's/^v//')
    "$root/scripts/build-ipa.sh" "${version:-0.0.0}" "$work/build" | tail -1
    IPA=$work/build/Tether.ipa
fi
mkdir -p "$work/serve"
cp "$IPA" "$work/serve/Tether.ipa"
build=$(unzip -p "$IPA" Payload/Tether.app/Info.plist | plutil -extract CFBundleVersion raw -)
echo "sending build $build to $device, which has build $(installed)"

# SideStore can't open on a locked iPhone, so nothing is closed until it's unlocked.
locked() {
    xcrun devicectl device info lockState --device "$device" --json-output "$work/lock.json" >/dev/null 2>&1 &&
        python3 -I -c 'import json, sys; sys.exit(0 if json.load(open(sys.argv[1]))["result"]["passcodeRequired"] else 1)' "$work/lock.json"
}
if locked; then
    echo "unlock the iPhone..."
    for _ in $(seq 60); do locked || break; sleep 2; done
    locked && { echo "the iPhone stayed locked, nothing was sent" >&2; exit 1; }
fi
# LocalDevVPN's own URL commands (localdevvpn://enable, disable), from its LocalDevVPNApp.swift.
localdevvpn() {
    xcrun devicectl device process launch --device "$device" --terminate-existing \
        --payload-url "localdevvpn://$1" "${LOCALDEVVPN_APP:-com.jkcoxson.LocalDevVPN}" >/dev/null 2>&1
}
vpn_on=
if [[ ${LOCALDEVVPN:-on} != skip ]]; then
    if localdevvpn enable; then
        vpn_on=1
        echo "turned LocalDevVPN on (any other VPN on the iPhone drops meanwhile)"
        sleep 4 # the tunnel comes up a moment after the app opens
    else
        echo "couldn't open LocalDevVPN: turn it on by hand if SideStore can't install" >&2
    fi
fi

before=$(bundle)
close_tether

# Over the network SideStore downloads it itself: one tap at most.
host=$(ipconfig getifaddr en0 || true)
if [[ -n $host ]]; then
    port=$(python3 -I -c 'import socket; s = socket.socket(); s.bind(("", 0)); print(s.getsockname()[1])')
    python3 -I -m http.server "$port" --bind "$host" --directory "$work/serve" >"$work/http.log" 2>&1 &
    server=$!
    disown # no "Terminated" line when it's stopped
    url="http://$host:$port/Tether.ipa"
    xcrun devicectl device process launch --device "$device" --terminate-existing \
        --payload-url "sidestore://install?url=$(python3 -I -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$url")" \
        "$sidestore" >/dev/null
    echo "SideStore opened with $url, waiting for it to download..."
    for _ in $(seq 60); do
        grep -q '"GET /Tether.ipa HTTP/1.1" 200' "$work/http.log" && break
        sleep 1
    done
    if grep -q '"GET /Tether.ipa HTTP/1.1" 200' "$work/http.log"; then
        echo "SideStore downloaded it, installing: confirm on the iPhone if it asks"
        for _ in $(seq 120); do
            now=$(bundle)
            if [[ -n $now && $now != "$before" && $(installed) == "$build" ]]; then
                close_tether # a Tether that opened by itself meanwhile is the old one
                installed_new=1
                if [[ -n $vpn_on && ${LOCALDEVVPN_AFTER:-off} != on ]]; then
                    localdevvpn disable && echo "turned LocalDevVPN off: turn your own VPN on again if you use one"
                    sleep 1
                fi
                xcrun devicectl device process launch --device "$device" "${tether:-com.vsvirskyi.phoneshare}" >/dev/null 2>&1 || true
                echo "installed build $build, and Tether is open again"
                exit 0
            fi
            close_tether
            sleep 2
        done
        echo "SideStore downloaded it but the install didn't finish in 4 minutes: open SideStore and look" >&2
        exit 1
    fi
    echo "SideStore didn't download it" >&2
fi

# The way that always works: SideStore's own folder, then + in SideStore.
xcrun devicectl device copy to --device "$device" --domain-type appDataContainer --domain-identifier "$sidestore" \
    --source "$IPA" --destination "Documents/Tether-$build.ipa" >/dev/null
xcrun devicectl device process launch --device "$device" --terminate-existing "$sidestore" >/dev/null
echo "Tether-$build.ipa is in SideStore's folder: in SideStore tap +, On My iPhone, SideStore, and pick it"
