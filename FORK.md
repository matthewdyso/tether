# Fork notes

What this fork (matthewdyso/tether) adds on top of upstream (viktor-svirsky/tether), what was decided and tested, and where work left off. Update it at the end of each session.

## Where things stand (2026-12-03)

- `fork-main` (pushed as `main` on the fork) is upstream's `release-1.15` (`c07c338`) plus the fork's commits. Rebased on 2026-12-03; the old branch is kept locally as `backup/fork-main-pre-rebase-5`.
- On the iPhone: build 780, from `4f1cdf9`.
- Claude hooks (CLAUDE.md) are live and were seen firing on a resume.
- `swift test`: 914 pass. Settings UI tests (Help, Reset day, VPN, Notifications, Region and orientation, Keep running): 28 pass, on the iPhone 18 Pro simulator, iOS 27.2.

## Fork-only features

| Feature | Files | Why it isn't upstream |
|---|---|---|
| The QR code names the iPhone (`tether-xxxx.local`) on an IPv6-only hotspot, so a device follows the next IPv6 address (#65) | `HotspotSession.swift` (`wireGuardConfig(for:named:)`, `codeGiven`, `claimReady`), `AddDeviceSheet.swift` | Decided to keep it fork-only, no PR. Upstream gives the name only to a Mac, through the page |
| Settings > Hotspot name: pick the `.local` name in place of `tether-xxxx` | `HostName.swift` (`PickedHostName`), `SettingsView.swift` | Upstream names it from the key only. The fork had it before 1.13 and lost it in that rebase; restored 2026-12-07 with the same Keychain item (`tether.hostname`) |
| Stop Tether and Get Tether Status Shortcuts actions | `Shortcuts.swift`, `ShortcutReply.swift` | Upstream has Is Tether Sharing?, List, Pause and Resume, not these |
| Keep running with location, through calls, Siri and alarms | `LocationKeepAlive.swift`, Settings > Keep running | App Store-unfriendly, like the silent sound |
| A copy of the settings in the Keychain, put back after an install clears the app's data | `SettingsBackup.swift` | Upstream 1.15 has a manual encrypted Backup file (#372) instead; both are kept |

Each one is marked "Fork only" in its doc comments.

## Decisions

- **Upstream's version wins where both exist.** On the 1.15 rebase the fork dropped its own List, Pause and Resume device actions and the Remove dialog fix, since upstream has them.
- **The QR name stays on the fork (2026-12-03).** No upstream PR.
  - A phone's QR code gets the name.
  - The file for a computer or router keeps the address: a travel router can't look up `.local`.
  - A device is saved on the name only if every code the sheet drew for that key had the name.
- **The Keychain copy of settings stays next to upstream's Backup.** One is automatic, the other a file made by hand.
  - It writes at most once a minute.
  - It doesn't put back the Local Network intro flag, since a reinstall resets that permission.
- **Signing (researched 2026-12-03).** Stay on free SideStore, or pay $99 for the Apple Developer Program if the 7-day refresh gets old.
  - Cheap certificate sellers (~$10–15 a year, e.g. RustSign) mostly give wildcard profiles, which can't carry App Groups. The widgets and Live Activity would then say No data.
  - Sellers' certificates get revoked: there was a wave in August 2025, and KravaSign closed in March 2026. A replacement usually has a new Team ID, which strands Tether's keys in the Keychain.
- **LiveContainer.** Not a fit for Tether, which needs its extension (widgets, Control Center button, Live Activity), App Intents, background modes and its own Keychain. Install Tether directly through SideStore and keep its app extension.
- **Upstream PRs.** #277 (Only share through a VPN) and #278 (widgets) were merged into upstream 1.13. Upstream wants features as PRs into the current `release-x.y` branch. No Claude attribution lines on anything going upstream.

## Tested on devices

- iPhone 18 Pro Max, iOS 27.2.1, T-Mobile (US Mobile), IPv6-only.
- **QR code with the `.local` name:** an iPhone or iPad scans it and keeps connecting after the iPhone's IPv6 address changes. Worked, before the rebase.
- **Build 780 (after the rebase):** installed. Not yet tried in use.

## Next

1. **Install the Hotspot name build** (not yet on the iPhone): check Settings > Hotspot name shows the name picked before 1.13 (read from `tether.hostname`), and Get Tether Status gives it.
1. **Android and the QR name.** Research says Android 12+ resolves `.local` over mDNS, and WireGuard for Android resolves the endpoint once, as the tunnel starts. To test:
   - On a USB-connected Android phone, run `adb shell ping6 -c1 tether-xxxx.local` (empty or 1 from `adb shell device_config get netd_native mdns_resolution` means the lookup is on).
   - Add the phone with the QR code on the IPv6-only hotspot.
   - Toggle airplane mode on the iPhone.
   - On Android, turn the tunnel off, wait 2 minutes, and turn it on again, with no other VPN on.
2. **Try build 780 in use:**
   - Stop Tether: widgets update, no "iOS closed Tether" notice, refused while locked.
   - Get Tether Status: `.local Name Answered`.
   - Keep running with location: the permission flow (While Using, then Always).
   - Settings come back after a SideStore reinstall.
3. **Maybe:** run the full UI test suite (about 150 minutes).
4. **Maybe:** tidy up old local branches: `fork-main-new`, `backup/fork-main-pre-rebase*`, `65-mdns-spike`, `port-in-use`.

## How to

- **Build and test:** `scripts/build-wireguard.sh` once, then `swift test`, then `xcodegen generate` for the app.
- **Install on the iPhone:** `scripts/send-to-phone.sh`. It builds and hands the IPA to SideStore.
  - The iPhone must be on Wi-Fi with SideStore's LocalDevVPN on.
  - When the iPhone lists as "connected" rather than "available (paired)", pass `DEVICE=<udid>`.
  - `IPA=path` sends a build made before.
- **Claude hooks** (`.claude/settings.json`, scripts in `scripts/claude/`):
  - `session-context.sh` runs on start, resume and compaction. It prints this file, the fork commits' subjects since the newest `origin/release-*`, the newest commit's body and the uncommitted files.
  - `stop-check.sh` runs when Claude stops. If commits are newer than this file's last commit, it asks once to update and commit it. `stop_hook_active` keeps it from looping.
  - Keep `session-context.sh` output under about 10 KB. Past that, Claude Code saves it to a file and shows only a 2 KB preview. The first version printed every commit body (10.1 KB) and got cut off, so it's now capped at 9 KB. Keep this file short for the same reason.
  - After editing `.claude/settings.json`, open `/hooks` once or restart (`/exit`, then `claude -c`) so Claude Code reloads it. Test a script by piping JSON into it, e.g. `echo '{"stop_hook_active":false}' | scripts/claude/stop-check.sh`.
  - `.gitignore`'s `.claude/` line became `.claude/*` with `!.claude/settings.json`, so the settings can be committed. Keep this on a rebase.
- **Rebase onto a new upstream release:**
  - Branch from `origin/release-x.y` and cherry-pick the fork commits.
  - Drop what upstream now has.
  - Run `swift test`, the Settings UI tests and the deep-review skill.
  - Keep a `backup/` branch, then force-push `fork-main` to `fork main`. Never push to `origin`.
