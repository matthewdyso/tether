# Fork notes

What this fork (matthewdyso/tether) adds on top of upstream (viktor-svirsky/tether), what was decided and tested, and where work left off. Update it at the end of each session.

## Where things stand (2026-12-07)

- `fork-main` is upstream's `main` (`56f8abd`, v1.15.1 plus #416–#420) plus the fork's commits. Rebased 2026-12-07; the old branch is `backup/fork-main-pre-rebase-6`.
- On the iPhone: build 812 (`560e80e`, every config named); the review fixes after it aren't installed yet. Not yet tried in use.
- `swift test`: 963 pass. Settings UI tests (Help, Reset day, VPN, Notifications, Region and orientation, Keep running, DNS, Local networks, Backup): 37 pass on the iPhone 18 Pro simulator, iOS 27.2. One hung on "Timed out while synthesizing event" (the simulator, not the app) and passed alone.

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
- **Every config names the iPhone, as before 1.13 (2026-12-07).** The Dec 3 version named only a phone's QR code, so a Mac given the Computer file got `172.20.10.1`, which it can't reach on an IPv6-only hotspot. Now the QR code, the Computer or router file and the page's download all have the name, even before the hotspot's IPv6 address comes, while mDNS can answer it (not before the Local Network screen, nor while the name is taken or refused: then the address, so Give it a new config recovers). A router swaps in the commented address, which is only the one Tether listens on now. The page's addresses on the Computer tab stay addresses. No separate Mac link. A handshake is saved on the name only if the code that device got had it (`address(reachedFrom:)`), so a device with an old address config is still told to update. No PR.
- **The Keychain copy of settings stays next to upstream's Backup.** One is automatic, the other a file made by hand.
  - It writes at most once a minute.
  - It doesn't put back the Local Network intro flag, since a reinstall resets that permission.
- **Signing (2026-12-03).** Stay on free SideStore, or pay $99 for the Apple Developer Program. Cheap certificate sellers give wildcard profiles (no App Groups, so widgets say No data) and get revoked; a new Team ID strands Tether's keys. Details in `0cee79f`'s body.
- **LiveContainer.** Not a fit: Tether needs its extension, App Intents, background modes and its own Keychain.
- **Rebase onto `main` (2026-12-07).** `main` was newer than `release-1.15`, so the fork now sits on `main`. Only conflict: `HotspotSession.init` gained upstream's `settingsDefaults:` and the fork's `pickedHostName:`; both kept. Upstream's restore record (#396) and the fork's Keychain copy of settings don't clash: the copy carries the restore's applied note.
- **Upstream PRs.** #277 (Only share through a VPN) and #278 (widgets) were merged into upstream 1.13. Upstream wants features as PRs into the current `release-x.y` branch. No Claude attribution lines on anything going upstream.

## Tested on devices

- iPhone 18 Pro Max, iOS 27.2.1, T-Mobile (US Mobile), IPv6-only.
- **QR code with the `.local` name:** an iPhone or iPad scans it and keeps connecting after the iPhone's IPv6 address changes. Worked, before the rebase.
- **Build 780 (after the rebase):** installed. Not yet tried in use.

## Next

1. **Check build 810:** Settings > Hotspot name shows the name picked before 1.13 (from `tether.hostname`), and Get Tether Status gives it.
1. **Android and the QR name.** Android 12+ should resolve `.local`; WireGuard for Android resolves it once, as the tunnel starts. Check `adb shell ping6 -c1 <name>.local`, add the phone by QR on the IPv6-only hotspot, toggle the iPhone's airplane mode, then turn Android's tunnel off, wait 2 minutes, and on.
2. **Try the new build in use:**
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
- **Claude hooks** (`.claude/settings.json`, `scripts/claude/`):
  - `session-context.sh` (start, resume, compaction) prints this file, the fork's commit subjects since the closer of the newest `origin/release-*` and `origin/main`, the newest commit's body and uncommitted files, capped at 9 KB: past 10 KB Claude Code shows only a 2 KB preview. Keep this file short.
  - `stop-check.sh` asks once to update this file when commits are newer than it.
  - After editing `.claude/settings.json`, open `/hooks` or restart. Keep `.gitignore`'s `.claude/*` with `!.claude/settings.json` on a rebase.
- **Catch up with upstream:**
  - `git rebase` onto `origin/main` or the newest `origin/release-x.y`, whichever is newer.
  - Drop what upstream now has.
  - Run `swift test`, the Settings UI tests and the deep-review skill.
  - Keep a `backup/` branch, then force-push `fork-main` to `fork main`. Never push to `origin`.
