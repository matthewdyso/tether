# Fork notes

What this fork (matthewdyso/tether) adds on top of upstream (viktor-svirsky/tether), what was decided and tested, and where work left off. Update it at the end of each session.

## Where things stand (2026-12-07)

- `fork-main` is upstream's `main` (`b998d33`: v1.15.1, #416–#423) merged into the fork (`f8906eb`, 2026-12-13), plus #421's Go crypto bump from `release-1.15`. Before the merge: `backup/fork-main-pre-rebase-7`.
- On the iPhone: build 843 (`498076d`: the upstream merge, main screen VPN line, UI Sicko), installed 2026-12-13 at the user's request; **don't install on the phone** unless asked. Disconnect the Mac's company VPN first (it routes 192.168.1.0/24).
- `swift test`: 983 pass after the merge. The full UI suite (213 tests, ~1.5 h serial) was stopped at the user's request; the 14 classes UI Sicko touched passed before the merge. Use `-parallel-testing-enabled YES` next time (the live VPN check skips without `TETHER_LIVE_VPN`). Settings UI tests: 37 pass on the iPhone 18 Pro simulator (2026-12-07).

## Fork-only features

| Feature | Files | Why it isn't upstream |
|---|---|---|
| Settings > Hotspot name: pick the `.local` name in place of `tether-xxxx` | `HostName.swift` (`PickedHostName`), `SettingsView.swift` | Upstream names it from the key only. The fork had it before 1.13 and lost it in that rebase; restored 2026-12-07 with the same Keychain item (`tether.hostname`) |
| Add a device > Android: its code has `172.20.10.1` (iPhone/iPad keep the name) | `AddDeviceSheet.swift` (`Kind.android`), `HotspotSession.wireGuardConfig(for:android:)` | Upstream has one Phone or tablet code |
| Main screen VPN line (Through a VPN / Checking / No VPN) with a check-again button | `MainView.swift` (`VPNStatusRow`), `VPNText.home`, `HotspotSession.vpnConfirming` | Upstream shows the VPN only in Settings and when devices are kept out |
| Stop Tether and Get Tether Status Shortcuts actions | `Shortcuts.swift`, `ShortcutReply.swift` | Upstream has Is Tether Sharing?, List, Pause and Resume, not these |
| Keep running with location, through calls, Siri and alarms | `LocationKeepAlive.swift`, Settings > Keep running | App Store-unfriendly, like the silent sound |
| A copy of the settings in the Keychain, put back after an install clears the app's data | `SettingsBackup.swift` | Upstream 1.15 has a manual encrypted Backup file (#372) instead; both are kept |

Fork-only code was marked "Fork only" in comments; Comment Sicko removed most of those (`e4bb4d0`), so `git diff origin/main` is the map now.

## Decisions

- **Upstream's version wins where both exist.**
- **Comment Sicko (pstack) on fork code only (2026-12-12, user's choice).** The fork's own comments are cut to platform/vendor gotchas and issue links; upstream's stay, so rebases don't conflict.
- **The Keychain copy of settings stays next to upstream's Backup.**
- **Signing (2026-12-03).** Free SideStore, or $99 Apple Developer Program; not cheap certificate sellers (`0cee79f`).
- **The fork sits on upstream `main` (2026-12-07).**
- **VPN tests on a real network (2026-12-07).** `TETHER_LIVE_VPN=none|utun|ipv4only|blocks swift test --filter InterfacesLiveTests` reads the Mac's network (the simulator shares it); real readings are kept as tests.
- **No Go server job in CI (2026-12-09).** GitHub couldn't give it a macOS runner; the user asked for it gone. Run `go -C WireGuard test ./...` (and `-race`) locally after Go changes. Keep it removed on a rebase.
- **Android gets `172.20.10.1` (2026-12-12).** WireGuard for Android couldn't resolve `.local` ("DNS host ... failed to resolve", LG V60, Android 13), but Android takes IPv4 on the hotspot even on the IPv6-only carrier, and 172.20.10.1 never changes. Proven on that phone by hand (endpoint edited, pings through tun0).
- **UI Sicko applied to all screens (2026-12-13, user: "apply all").** `d829ed2` removes upstream's elements too (step counter, caps labels, footers, Last handshake), so expect conflicts there on a rebase; keep the fork's version.
- **Upstream took the `.local` configs as #423 (2026-12-09)**, from the fork's commits, without the picked name. Upstream's version wins: `hadIPv6` gates the name, and `claimReady` no longer guesses the name for a code the sheet never showed. Only a name or IPv6 code is recorded in `codeGiven` (fork), so Android's 172.20.10.1 doesn't make it mixed.
- **Catch-up by merge, not rebase (2026-12-13)**, when upstream rewrote what many fork commits touch: one resolution instead of ten. No force-push needed.
- **Upstream PRs:** into the current `release-x.y`, no Claude attribution lines.

## Tested on devices

- iPhone 18 Pro Max, iOS 27.2.1, T-Mobile (US Mobile), IPv6-only.
- **QR code with the `.local` name:** an iPhone or iPad scans it and keeps connecting after the iPhone's IPv6 address changes. Worked, before the rebase.
- **Proton VPN** reads as a VPN on build 822 (user, 2026-12-12). The blocking rule only accepts IPv4 via the tunnel with IPv6 blocked (`1711c84`).
- **Android (LG V60, Android 13):** the QR now scans (`3022239`). The `.local` name never resolves in WireGuard; `172.20.10.1` connects. `adb` is installed (Homebrew) for checks over USB.

## Next

1. **Push** `fork-main` when the user asks (build 843 is on the phone, not pushed) when the user asks. The user is building a Share shortcut (Set Personal Hotspot On, Set VPN Proton Connect, Wait 5 s, Start Tether); Shortcuts can't be made from the app.
1. **Android:** scan Add a device > Android on build 830; check with `adb logcat | grep WireGuard/`.
1. **Comment Sicko's 7 MUST KILL refactors** (listed in `e4bb4d0`'s body), if the user wants them.
2. **Try in use:** Stop Tether, Get Tether Status, Keep running with location, settings after a reinstall.
4. **Maybe:** tidy up old local branches: `fork-main-new`, `backup/fork-main-pre-rebase*`, `65-mdns-spike`, `port-in-use`.

## How to

- **Build and test:** `scripts/build-wireguard.sh` once, then `swift test`, then `xcodegen generate` for the app.
- **Install on the iPhone:** `scripts/send-to-phone.sh`. It builds and hands the IPA to SideStore.
  - The iPhone must be on Wi-Fi and unlocked; the script turns LocalDevVPN on and off itself.
  - When the iPhone lists as "connected" rather than "available (paired)", pass `DEVICE=<udid>`.
  - `IPA=path` sends a build made before.
- **Claude hooks** (`scripts/claude/`): `session-context.sh` prints this file, the fork's 15 newest commits and the newest body, capped at 9 KB (Claude Code previews only 2 KB past 10 KB), so keep this file under 6 KB. `stop-check.sh` asks to update it. Keep `.gitignore`'s `!.claude/settings.json` on a rebase.
- **Catch up with upstream:**
  - `git rebase` onto `origin/main` or the newest `origin/release-x.y`, whichever is newer.
  - Drop what upstream now has.
  - Run `swift test`, the Settings UI tests and the deep-review skill.
  - Keep a `backup/` branch, then force-push `fork-main` to `fork main`. Never push to `origin`.
