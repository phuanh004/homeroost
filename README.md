<p align="center">
  <img src="docs/assets/logo.png" width="160" height="160" alt="HomeRoost logo">
</p>

<h1 align="center">🪺 HomeRoost</h1>

<p align="center">Use an always-on Mac as your Apple Home hub, with remote access and automations.<br>Apple normally requires an Apple TV or HomePod for this.</p>

> [!WARNING]
> **The hub Mac must have System Integrity Protection (SIP) turned off.** That weakens the security of the whole Mac. Use a spare machine, not your main one. Your iPhone, iPad and other Macs stay unmodified.

HomeRoost is an early, independent project. It is not affiliated with or endorsed by Apple, and it is not MFi certified. A macOS update can break it at any time.

## ✨ What it does

- 🏠 **Acts as a home hub.** The Mac becomes the resident hub for homes you own that have no hub.
- 🌍 **Works away from home.** Control accessories from another network.
- ⏰ **Unlocks automations.** The Automation tab appears in the Home app.
- 🤝 **Leaves existing hubs alone.** Homes with an Apple TV or HomePod are skipped by default.
- 🔄 **Updates itself.** The app checks GitHub for new versions. You choose how often, or never.
- 🔌 **Shows the Mac as an outlet (experimental).** See its estimated watts in Apple Home and switch its display off and on. Apple Silicon only, off by default.
- 🛟 **Easy to undo.** It has a kill switch, backups and an uninstaller.

## 🖼️ Screenshots

Taken on a MacBook Air with SIP on, using a Mac mini as the hub. The device owner's name is hidden.

<p align="center">
  <strong>The Mac mini listed as the home hub</strong><br><br>
  <img src="docs/screenshots/home-hub-connected.png" width="560" alt="Home Settings in the Home app. Under Home Hub it lists Default Room Mac mini with the Apple TV icon and no errors.">
</p>

<p align="center">
  <strong>The Automation tab</strong><br><br>
  <img src="docs/screenshots/automation-tab.png" width="560" alt="The Home app on a Mac with the Automation tab open">
</p>

<p align="center">
  <strong>HomeRoost Mac app</strong><br><br>
  <img src="docs/screenshots/homeroost-app.png" width="560" alt="HomeRoost macOS app showing smooth chamfer cards, seamless Client only badge, System/Light/Dark switcher, walkthrough button, live next-step hint, SIP warning banner, live homed status output, and the Updates link">
</p>

<p align="center">
  <strong>Pre-install confirmation sheet</strong><br><br>
  <img src="docs/screenshots/homeroost-app-install-sheet.png" width="560" alt="HomeRoost pre-install confirmation sheet listing every file written before entering the admin password">
</p>

<p align="center">
  <strong>The experimental outlet</strong><br><br>
  <img src="docs/screenshots/homeroost-app-outlet.png" width="560" alt="HomeRoost with Experimental settings open. Show this Mac in Apple Home is on and paired.">
</p>

## 🧭 App walkthrough

1. **Install the app.** Open `HomeRoost.dmg` and drag **HomeRoost.app** to **Applications**.
2. **Check this Mac.** Launch HomeRoost to inspect your model, architecture, macOS version, SIP status, live `homed` state, and the status pill (`Client only`, `Ready (SIP off)`, `Installed`, or `Hub active`).
3. **Client-only safeguard.** On a Mac with SIP enabled, **Install Hub** stays disabled and a warning banner confirms `com.apple.homed` will not be touched.
4. **Back up first.** On your spare hub Mac (SIP disabled), click **Back Up** to save the stock LaunchAgent state before changing anything.
5. **Review files & install.** Click **Install Hub** (optionally enable *Restart after reboot (`--persist`)*). A confirmation sheet lists every file written before macOS shows the admin password prompt.
6. **Theme & diagnostics.** Switch **System / Light / Dark** from the header pill (macOS *Increase Contrast* is followed automatically), use **Refresh** to re-check `homed`, or **Copy** the **Status & Output** log.
7. **Updates.** Open **HomeRoost → Settings** to choose how often to check, or to install updates automatically. An update never changes the installed hub.
8. **Refresh Home & undo.** Reopen Apple Home to see the Mac listed as a hub with the **Automation** tab unlocked. To revert anytime, click **Uninstall** (check *Clean persisted rows on uninstall* to also delete persisted CoreData/CloudKit records).

## 🎯 Goal

Make an always-on spare Mac act as a stable, reversible Apple Home hub with **one-time setup and no ongoing SIP-off requirement**. **Milestone achieved:** after persisting the linked resident records once, we re-enabled **SIP** on the Mac mini M2 (`macOS 15.8.1`), and stock unmodified `homed` continued acting as the primary hub with live off-LAN control and `hasCapableResident = YES` on macOS 26.6.2.

## 📊 Progress

- [x] Universal library (`x86_64` + `arm64e`, 28 hooks on macOS 15, `-Wall -Wextra -Werror`) running live on Mac mini M2 (`macOS 15.8.1`).
- [x] Test suite passing **7/7 scenarios × 38 assertions (266/266)** on macOS 15.8.3 (Xcode 26.3).
- [x] `scripts/install.sh` uses `/usr/libexec/PlistBuddy` + `plutil -lint` (no `python3` dependency).
- [x] Native universal SwiftUI Mac app (`mac-app/` → `HomeRoost.dmg`) with smooth Chamfer UI, WCAG AAA Dark/Light/High Contrast palettes, System/Light/Dark switcher, Tabler Icons, pre-install confirmation sheet, and custom `dmgbuild` drag-to-Applications installer.
- [x] StatusKit `Failed to create state domain data from record` error silenced by default (1-byte empty OPACK `ddp` payload; opt out via `HOMEROOST_DISABLE_DDP_FIX=1`).
- [x] Opt-in CoreData/CloudKit resident persistence (`HOMEROOST_PERSIST_RESIDENT_HOME_UUID`) + verified reversal (`HOMEROOST_REMOVE_PERSISTED_HOME_UUID` / `uninstall.sh --clean-persisted`) clears `No Response`, `Software Update Required`, `?` icon, and `hasCapableResident = NO` on macOS 26.6.2 clients.
- [x] Post-reboot check: stock unmodified `homed` stayed primary resident with `libhomeroost.dylib` not loaded after persisting once.
- [x] **One-time setup milestone achieved:** verified live off-LAN control on stock `homed`, re-enabled **SIP** on Mac mini M2 (`macOS 15.8.1`), and confirmed stock `homed` stayed primary resident with `hasCapableResident = YES` and `0 of 1 resident devices unreachable` on macOS 26.6.2.
- [x] First public GitHub Release (`v0.1.0`) published with universal `libhomeroost.dylib`, `HomeRoost.dmg`, and `SHA256SUMS.txt`.
- [x] App updates from GitHub releases (`v0.1.3`).
- [x] Experimental outlet with live watts, paired with Apple Home from an iPhone on iOS 27.0.
- [ ] Compare the outlet's watts with a wall meter.
- [ ] Find out if the experimental APNs keepalive makes the first command after a quiet period faster.
- [ ] Avoid the "Teach Siri Your Voice" HomePod banner triggered by the persisted linked accessory.
- [ ] Test remote access on an M1 Mac, and `--persist` across a reboot on macOS 15.
- [ ] Developer ID signing & notarization for distributing `HomeRoost.dmg`.

## 🧪 Tested on (SIP On vs SIP Off)

| Mac | Chip / Arch | macOS | SIP On | SIP Off |
| :--- | :--- | :--- | :--- | :--- |
| Mac mini (`Mac14,3`) | Apple M2 (`arm64`) | 15.8.1 | **Verified (post-persistence).** Stock unmodified `homed` stayed primary resident (`isPrimary: YES`, `Primary resident status changed to 1`) after re-enabling SIP; macOS 26.6.2 client confirmed `hasCapableResident = YES`, `isAutomatable:1`, `0 of 1 resident devices unreachable`. | **Verified (one-time setup).** Runs `libhomeroost.dylib` to persist hub records; live off-LAN control verified on stock `homed` before re-enabling SIP. The v0.1.3 library runs as the live hub, with remote control confirmed from outside the home network. |
| ASUS Hackintosh (`MacBookPro16,2`) | AMD Ryzen 7 4800HS (`x86_64`) | 15.8.3 | **Verified (build & client).** Stock `homed` runs cleanly; builds universal `libhomeroost.dylib` & `HomeRoost.dmg`; passes 7/7 tests (266/266 assertions). Cannot inject `homed` while SIP is on. | **Partial SIP. Install, uninstall and APNs keepalive verified live.** Not tested as a hub in a real home. |
| Mac mini (`Macmini9,1`) | Apple M1 (`arm64`) | 27.3 | Not tested. | **Reported by @judge ([#7](https://github.com/phuanh004/homeroost/issues/7)).** Shows as a hub in Home with the v0.1.1 test build. Remote access and cameras not tested yet. |
| Mac mini (`Macmini7,1`) | Intel (`x86_64`) | 14.8.10 (OpenCore Legacy Patcher) | Not tested. | **Partial SIP. Reported by @daviddorneda ([#9](https://github.com/phuanh004/homeroost/pull/9)).** Remote control and a time-of-day automation work. After a reboot the hub only comes back with `--persist`, even with persisted records. Confirmed again with v0.1.2. |
| MacBook Air (`Mac14,15`) | Apple M2 (`arm64`) | 26.6.2 | **Verified (client-only).** Stock `homed` runs cleanly; `HomeRoost.dmg` mounts, passes `codesign`, and disables Install Hub. Sees persisted hub as Apple TV with `hasCapableResident = YES` (no `"Software Update Required"`, no `"No Response"`). | Not tested (main laptop, left SIP on). |

Rows marked "reported by" come from users and were not repeated here. Other Macs and macOS versions are untested. `--persist` after a reboot is untested on macOS 15.

### ⚠️ Known issues

- **HomePod Siri banner:** With `HOMEROOST_PERSIST_RESIDENT_HOME_UUID` enabled, Apple Home may show a "Teach Siri Your Voice" banner on the dashboard. (The earlier "Software Update Required" / "No Response" issue is **solved** when persistence is enabled; in-memory-only mode intentionally skips CoreData writes unless opted in.)

## 🚀 Quick start

You need macOS 15.8.x (14.8 is reported to work), SIP off on the hub Mac, and Xcode on the Mac that builds it. The app also needs [Rust](https://rustup.rs) with the `aarch64-apple-darwin` target, for the outlet.

```bash
make universal          # build for Intel and Apple Silicon
make test               # run the tests (macOS 15 only)
make test_updates       # run the app update tests
./scripts/backup.sh     # save the current state
./scripts/install.sh    # install until the next reboot
./scripts/status.sh     # check that it is running
```

To remove it, run `./scripts/uninstall.sh` (add `--clean-persisted` to also delete persisted CoreData/CloudKit resident records).

To build the native Mac app (`.dmg`, requires Xcode CLT and Rust):

```bash
make universal outlet
./mac-app/build_dmg.sh  # outputs build/HomeRoost.dmg
```

## 📚 Docs

- 📦 [Install](docs/INSTALL.md)
- 🎛️ [Use and settings](docs/USAGE.md)
- 💾 [Back up and restore](docs/BACKUP-RESTORE.md)
- 🧹 [Uninstall](docs/UNINSTALL.md)
- 🩺 [Troubleshooting](docs/TROUBLESHOOTING.md)
- 🧩 [How it works](docs/HOW-IT-WORKS.md)

## 🤝 Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md) before you open an issue or pull request. AI agents must also follow [AGENTS.md](AGENTS.md). Submissions that skip the rules are closed without review.

Found a security problem? See [SECURITY.md](SECURITY.md).

## 🙏 Credits

- **[Elias Limneos](https://github.com/limneos)** made HomeKit Remote Hub Enabler (`net.limneos.homekithub`), the iOS tweak that first showed this idea. HomeRoost is a separate macOS implementation and includes none of its files.
- **[u/Fantastic-Proposal11](https://www.reddit.com/r/HomeKit/comments/1y9muto/)** showed a Mac mini working as a home hub on Reddit, which inspired this project.
- **[rs-matter](https://github.com/project-chip/rs-matter)**, the Rust Matter library by the Project CHIP authors, inspired the experimental outlet and runs inside it. Thank you!

Made by Anh Pham · [anhpham.dev](https://anhpham.dev)

## ☕ Support

If HomeRoost saved you an Apple TV or helped you reuse a spare Mac, you can support the project here:

<p align="center">
  <a href="https://buymeacoffee.com/phuanh004"><strong>buymeacoffee.com/phuanh004</strong></a><br><br>
  <a href="https://buymeacoffee.com/phuanh004">
    <img src="docs/assets/buymeacoffee-qr.png" width="160" alt="Buy Me a Coffee QR code for phuanh004">
  </a>
</p>

## 📄 License

[Apache-2.0](LICENSE). See [NOTICE](NOTICE).
