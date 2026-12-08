# Fork notes

What this fork (matthewdyso/tether) adds on top of upstream (viktor-svirsky/tether), what was decided and tested, and where work left off. Update it at the end of each session.

## Where things stand (2026-12-07)

- `fork-main` is upstream's `main` (`56f8abd`, v1.15.1 plus #416–#420) plus the fork's commits. Rebased 2026-12-07; the old branch is `backup/fork-main-pre-rebase-6`.
- On the iPhone: build 816 (same app as 813: every config named, with review fixes), installed 2026-12-08 at the user's request; **don't install on the phone** (they use it, and LocalDevVPN replaces their VPN). Test on the simulator.
- `swift test`: 974 pass (the live VPN check skips without `TETHER_LIVE_VPN`). Settings UI tests (Help, Reset day, VPN, Notifications, Region and orientation, Keep running, DNS, Local networks, Backup): 37 pass on the iPhone 18 Pro simulator, iOS 27.2. One hung on "Timed out while synthesizing event" (the simulator, not the app) and passed alone.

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

- **Upstream's version wins where both exist.** On the 1.15 rebase the fork dropped its own List, Pause and Resume device actions and the Remove dialog fix, since upstream has them.
- **Every config names the iPhone, as before 1.13 (2026-12-07).** QR code, Computer or router file and page download, also before the IPv6 address comes, while mDNS can answer the name; otherwise the address. The current IPv6 address goes in a comment for routers. No Mac link. Details in `560e80e` and `691afbe`. No PR.
- **The Keychain copy of settings stays next to upstream's Backup** (automatic vs a file by hand). It writes at most once a minute and skips the Local Network intro flag.
- **Signing (2026-12-03).** Stay on free SideStore, or pay $99 for the Apple Developer Program. Cheap certificate sellers give wildcard profiles (no App Groups, so widgets say No data) and get revoked; a new Team ID strands Tether's keys. Details in `0cee79f`'s body.
- **The fork sits on upstream `main` (2026-12-07)**, newer than `release-1.15` then. Why and how in FORK.md's git history (2026-12-07).
- **VPN tests on a real network (2026-12-07).** Unit tests fake the interfaces and UI tests run in demo mode, so neither checks real VPN detection. `InterfacesLiveTests` (`TETHER_LIVE_VPN=none|utun|ipv4only swift test --filter InterfacesLiveTests`) reads the Mac's network, which the simulator shares, and real readings are kept in `InterfacesRecordedTests`.
- **Upstream PRs.** #277 (Only share through a VPN) and #278 (widgets) were merged into upstream 1.13. Upstream wants features as PRs into the current `release-x.y` branch. No Claude attribution lines on anything going upstream.

## Tested on devices

- iPhone 18 Pro Max, iOS 27.2.1, T-Mobile (US Mobile), IPv6-only.
- **QR code with the `.local` name:** an iPhone or iPad scans it and keeps connecting after the iPhone's IPv6 address changes. Worked, before the rebase.
- **Proton VPN read "No VPN" on 813/816** (log pulled with `devicectl device copy from`, which works while the iPhone is reachable): Proton blocks IPv6, so IPv6 probes find no route. Fixed after 816: a tunnel that blocks the other family counts after 20 s. Checked in the simulator on the Mac's WireGuard-to-Tether tunnel, which reads the same; not yet on the iPhone.
- **The Computer file on build 810** had `Endpoint = 172.20.10.1`, which a Mac can't reach there. Fixed in 813, not yet retried.

## Next

1. **Proton on the iPhone:** with the fix installed (only when the user asks), Settings > VPN > Now should say Through a VPN about 20 s after Proton connects; the log has a `VPN check:` line.
1. **Build 813 on the Mac:** the Computer or router file should have the `.local` name; Settings > Hotspot name should show the name picked before 1.13.
1. **Android and the name:** untested; see `1496c3c`'s body for the steps.
2. **Try in use:** Stop Tether, Get Tether Status, Keep running with location, settings after a reinstall.
3. **Maybe:** run the full UI test suite (about 150 minutes).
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
