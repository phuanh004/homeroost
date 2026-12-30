# 📝 Changelog

## 0.2.0-test.1 (2026-12-30, test build)

- Added an experimental, opt-in outlet that shows this Mac in Apple Home with live watts (#16). Turn it on under **Experimental settings**, then scan the QR code. Off sleeps the display, not the Mac or the hub. Apple Silicon only, no admin password, works with SIP on. Thanks @Wazza151.
- The app window opens right away. The status report loads in the background.
- `uninstall.sh` also removes the outlet. Its pairing is kept unless you run `outlet.sh uninstall --forget-pairing`.
- The app now warns when the installed hub will not reload after a restart, because it was installed without *Restart after reboot*.

## 0.1.4 (2026-12-30)

- Fixed Matter accessories showing "No Response" when this Mac is the main hub: `homed` tried to pass Matter commands on to itself. Homes led by another hub are unchanged. `HOMEROOST_DISABLE_MATTER=1` turns this off.

## 0.1.3 (2026-12-30)

- The app can now update itself from GitHub releases. Choose how often to check (or never), whether to install automatically (off by default) and whether to include test builds. It never touches the installed hub.
- Fixed Back Up stopping after the first file on a Mac with the hub installed, which left a backup without its settings. Take a new backup after updating.
- Added an experimental, opt-in APNs keepalive for networks where idle Apple push connections stall. Off by default, ends on Stop or restart. Thanks @WangChuDi.

## 0.1.2 (2026-12-22)

- Added macOS 14 support. Without `HMDResidentDeviceManagerRoarV3`, a failed primary discovery now elects this Mac when it is the only resident of a home you own.

## 0.1.1 (2026-12-22)

- Added an experimental, untested opt-in to also join homes that already have an Apple TV or HomePod: a per-home picker under Experimental settings in the app with a risk warning you must accept, `install.sh --all-homes=<UUID,…|ALL> --accept-risk`, and a list of those homes in `status.sh`. Homes are still skipped by default, and `HOMEROOST_PERSIST_RESIDENT_HOME_UUID=ALL` never writes records into a home that has another hub.
- Fixed `homed` logging "cannot send message to ourselves" about every 2 minutes on a hub with persisted records: it no longer opens a resident event router to this Mac's own media accessory. Covered by a new `test_shim` check that fails without the fix.
- Fixed Install Hub in the app doing nothing (#7): the admin prompt ran the scripts as root, so they restarted root's `homed` (`gui/0`) instead of the signed-in user's. The scripts now act on the signed-in user, and print which user and `homed` state they changed.
- Fixed the app replacing the install output with the status output, which hid install errors.
- The app shows its version in the footer, and the version now follows the releases (`0.1.1`).

## 0.1.0 (2026-12-19)

- Fixed StatusKit `Failed to create state domain data from record` error by default with a 1-byte empty OPACK `ddp` payload (opt out via `HOMEROOST_DISABLE_DDP_FIX=1`).
- Added opt-in CoreData/CloudKit persistence (`HOMEROOST_PERSIST_RESIDENT_HOME_UUID`) and reversal (`HOMEROOST_REMOVE_PERSISTED_HOME_UUID`, `scripts/uninstall.sh --clean-persisted`) linking `MKFResident` and `MKFAppleMediaAccessory` so unmodified macOS 26 clients show the hub as reachable with the Apple TV icon (`hasCapableResident = YES`, no `"Software Update Required"`, no `"No Response"`).
- Verified live on Mac mini M2 (`15.8.1`) that once persisted, stock unmodified `homed` stayed primary resident across a full reboot without loading `libhomeroost.dylib`.
- Added opt-in A/B environment variables `HOMEROOST_SPOOF_VERSION` and `HOMEROOST_HK_VERSION`.
- Added a 4-step plain-language first-launch & `?` in-app walkthrough (`WalkthroughSheet`), live dynamic one-line next-step coach hints in the main `ACTIONS` card and Step 3, responsive `840px` hero layout fix, and `isPreviewAppearance` guard ensuring true **System** default on first launch.
- Added native universal SwiftUI Mac app (`mac-app/` → `build/HomeRoost.dmg`) with smooth filleted Chamfer UI, WCAG AAA (`>= 7.0:1`) neutral obsidian Dark/Light/High Contrast palettes, automatic macOS Increase Contrast support, System/Light/Dark switcher, seamless `LiveBadge` status pill, bundled MIT Tabler Icons, pre-install confirmation sheet (2-file default / 4-file `--persist`), and custom `dmgbuild` drag-to-Applications Finder window.
- Replaced the `python3` plist edit in `scripts/install.sh` with `/usr/libexec/PlistBuddy` + `plutil -lint`.
- Expanded test suite to 7/7 scenarios (231/231 assertions).
- Corrected tested x86_64 machine description from Intel to AMD Ryzen 7 4800HS Hackintosh.
- First public version: the library, tests, scripts and docs.
