# Fork notes

What this fork (matthewdyso/tether) adds on top of upstream (viktor-svirsky/tether), what was decided and tested, and where work left off. Update it at the end of each session.

## Where things stand (2026-12-07)

- `fork-main` is upstream's `main` (`56f8abd`, v1.15.1 plus #416–#420) plus the fork's commits. Rebased 2026-12-07; the old branch is `backup/fork-main-pre-rebase-6`.
- On the iPhone: build 822 (`8031b79`: VPN blocking rule, Android QR fix), installed 2026-12-09 at the user's request; **don't install on the phone** unless asked. A company VPN on the Mac that routes 192.168.1.0/24 blocks installs: disconnect it first.
- `swift test`: 977 pass (the live VPN check skips without `TETHER_LIVE_VPN`). Settings UI tests: 37 pass on the iPhone 18 Pro simulator (2026-12-07).

## Fork-only features

| Feature | Files | Why it isn't upstream |
|---|---|---|
| On an IPv6-only carrier every config names the iPhone (`tether-xxxx.local`), with the IPv6 address as a comment, as before 1.13 (#65) | `HotspotSession.swift` (`deviceHost`, `address(reachedFrom:)`, `codeGiven`), `WireGuardSetup.clientConfig(fallback:)` | Upstream names it only in a separate Mac link on the page |
| Settings > Hotspot name: pick the `.local` name in place of `tether-xxxx` | `HostName.swift` (`PickedHostName`), `SettingsView.swift` | Upstream names it from the key only. The fork had it before 1.13 and lost it in that rebase; restored 2026-12-07 with the same Keychain item (`tether.hostname`) |
| Stop Tether and Get Tether Status Shortcuts actions | `Shortcuts.swift`, `ShortcutReply.swift` | Upstream has Is Tether Sharing?, List, Pause and Resume, not these |
| Keep running with location, through calls, Siri and alarms | `LocationKeepAlive.swift`, Settings > Keep running | App Store-unfriendly, like the silent sound |
| A copy of the settings in the Keychain, put back after an install clears the app's data | `SettingsBackup.swift` | Upstream 1.15 has a manual encrypted Backup file (#372) instead; both are kept |

Each one is marked "Fork only" in its doc comments.

## Decisions

- **Upstream's version wins where both exist.**
- **Every config names the iPhone, as before 1.13 (2026-12-07).** QR code, Computer or router file and page download, also before the IPv6 address comes, while mDNS can answer the name; otherwise the address. The current IPv6 address goes in a comment for routers. No Mac link. Details in `560e80e` and `691afbe`. No PR.
- **The Keychain copy of settings stays next to upstream's Backup** (automatic vs a file by hand). It writes at most once a minute and skips the Local Network intro flag.
- **Signing (2026-12-03).** Stay on free SideStore, or pay $99 for the Apple Developer Program. Cheap certificate sellers give wildcard profiles (no App Groups, so widgets say No data) and get revoked; a new Team ID strands Tether's keys. Details in `0cee79f`'s body.
- **The fork sits on upstream `main` (2026-12-07)**, newer than `release-1.15` then. Why and how in FORK.md's git history (2026-12-07).
- **VPN tests on a real network (2026-12-07).** Unit tests fake the interfaces and UI tests run in demo mode, so neither checks real VPN detection. `InterfacesLiveTests` (`TETHER_LIVE_VPN=none|utun|ipv4only swift test --filter InterfacesLiveTests`) reads the Mac's network, which the simulator shares, and real readings are kept in `InterfacesRecordedTests`.
- **No Go server job in CI (2026-12-09).** GitHub couldn't give it a macOS runner; the user asked for it gone. Run `go -C WireGuard test ./...` (and `-race`) locally after Go changes. Keep it removed on a rebase.
- **Upstream PRs.** #277 (Only share through a VPN) and #278 (widgets) were merged into upstream 1.13. Upstream wants features as PRs into the current `release-x.y` branch. No Claude attribution lines on anything going upstream.

## Tested on devices

- iPhone 18 Pro Max, iOS 27.2.1, T-Mobile (US Mobile), IPv6-only.
- **QR code with the `.local` name:** an iPhone or iPad scans it and keeps connecting after the iPhone's IPv6 address changes. Worked, before the rebase.
- **Proton VPN reads "No VPN" on 813/816**, Tailscale's exit node reads as a VPN (log pulled with `devicectl device copy from`). Proton's own code (`ProTUNExtension/Settings.swift`) routes IPv4 `0/0` and IPv6 `::/0` into its tunnel (dummy `fd00:7076:706e::2`), so IPv6 neither bypasses nor lacks a route: cause still unknown. `7ac06d6` (count a tunnel that blocks the other family after 20 s) is kept: the user's company VPN on the Mac does exactly that (IPv4 on utun4, IPv6 defaults only interface-scoped, so no route), and the app in the simulator counts it after 22 s. Proton is installed on the Mac (shares that settings file) for a live check.
- **Android QR:** didn't scan (version 15 code at 200 pt, from the fallback comment). Fixed in `3022239`: no comment in the QR, drawn up to 280 pt. Decodes in the simulator; not scanned on Android yet.
- **The Computer file on build 810** had `Endpoint = 172.20.10.1`, which a Mac can't reach there. Fixed in 813, not yet retried.

## Next

1. **Proton:** connect it on the Mac, run `TETHER_LIVE_VPN=utun swift test --filter InterfacesLiveTests`, read the probes; see whether it's the same pattern.
1. **Android:** scan the new code (needs an install the user asks for).
1. **Build 813 on the Mac:** the Computer or router file should have the `.local` name; Settings > Hotspot name should show the name picked before 1.13.
1. **Android and the name:** untested; see `1496c3c`'s body for the steps.
2. **Try in use:** Stop Tether, Get Tether Status, Keep running with location, settings after a reinstall.
4. **Maybe:** tidy up old local branches: `fork-main-new`, `backup/fork-main-pre-rebase*`, `65-mdns-spike`, `port-in-use`.

## How to

- **Build and test:** `scripts/build-wireguard.sh` once, then `swift test`, then `xcodegen generate` for the app.
- **Install on the iPhone:** `scripts/send-to-phone.sh`. It builds and hands the IPA to SideStore.
  - The iPhone must be on Wi-Fi with SideStore's LocalDevVPN on.
  - When the iPhone lists as "connected" rather than "available (paired)", pass `DEVICE=<udid>`.
  - `IPA=path` sends a build made before.
- **Claude hooks** (`scripts/claude/`): `session-context.sh` prints this file, the fork's commits and the newest body, capped at 9 KB (Claude Code previews only 2 KB past 10 KB), so keep this file under 6 KB. `stop-check.sh` asks to update it. Keep `.gitignore`'s `!.claude/settings.json` on a rebase.
- **Catch up with upstream:**
  - `git rebase` onto `origin/main` or the newest `origin/release-x.y`, whichever is newer.
  - Drop what upstream now has.
  - Run `swift test`, the Settings UI tests and the deep-review skill.
  - Keep a `backup/` branch, then force-push `fork-main` to `fork main`. Never push to `origin`.
