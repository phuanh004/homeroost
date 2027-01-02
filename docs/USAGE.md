# Usage Guide

## How It Works Day-to-Day

Once installed on your always-on Mac (e.g., Mac mini):
1. `com.apple.homed` loads `libhomeroost.dylib` via `DYLD_INSERT_LIBRARIES`.
2. For any **hubless home you own** (`orig.count == 0` in `HMDDefaultResidentDeviceManagerRoarBackingStore`), the shim registers the Mac as a local `HMDResidentDevice`, elects it **Primary Resident** (`Resident Selection v3`), and publishes presence to Apple StatusKit.
3. Homes that **already have an official Apple TV or HomePod** are left untouched by default.
4. Your unmodified, SIP-on iPhone, iPad, and MacBook Air on the same or **different Wi-Fi / cellular networks** automatically discover the Mac as the home hub, unlocking:
   - Remote accessory control & live states
   - The **Automation** tab in Apple Home

---

## Checking Status

```bash
./scripts/status.sh
```

### Optional APNs keepalive for idle connections

On the hub Mac, expand **Experimental settings** under **Actions** and
toggle **APNs Keepalive**. Choose an idle interval next to the switch.
The default is 45 seconds and the CLI accepts whole seconds from 30
through 60.

```bash
sudo /bin/bash scripts/keepalive.sh start 45
sudo /bin/bash scripts/keepalive.sh restart 60
/bin/bash scripts/keepalive.sh status
sudo /bin/bash scripts/keepalive.sh stop
```

This experimental option starts off. Enabling it installs a root-owned
LaunchDaemon at `/Library/LaunchDaemons/dev.anhpham.homeroost.apns.plist`
that runs root-owned scripts from `/private/var/db/dev.anhpham.homeroost.apns`.
After a reboot, the LaunchDaemon clears leftovers from the previous boot
and starts again automatically. The app remembers the selected interval
and shows the actual running state of the relay. Refresh the status after
the next Apple push connection. A count of zero means the listener is
waiting. Existing connections keep their current route.

The local TCP relay covers system-wide push traffic, including other
apps. Its PF rule matches new root-owned IPv4 TCP connections to
`17.0.0.0/8` on port 5223. IPv6 and port 443 take their usual routes.
The worker runs as `nobody` and copies encrypted bytes to the original
server. Both sockets use the selected idle time, a 10-second probe
interval and a retry count of three.

The module uses macOS Perl, the standard PF wildcard anchors, loopback
port 15223 and a system LaunchDaemon. Turning the switch off, running
`keepalive.sh stop`, or running `uninstall.sh` unloads the LaunchDaemon
and removes its plist, its runtime files under
`/private/var/db/dev.anhpham.homeroost.apns`, its PF rules and its PF
enable reference. Creating `/tmp/homeroost.disable` (or setting
`HOMEROOST_DISABLE=1`) also prevents startup and stops a running relay;
run Stop afterward to remove the LaunchDaemon. Run the offline checks
with `/usr/bin/perl tests/test_keepalive.pl`.

---

## Runtime Environment Flags

To customize behavior, edit `EnvironmentVariables` in `/Library/Application Support/homeroost/com.apple.homed.plist` and restart `homed`:

```bash
launchctl kickstart -k "gui/$(id -u)/com.apple.homed"
```

| Variable / Setting | Default | Effect |
|---|---|---|
| `HOMEROOST_ALL_HOMES=<UUID,…\|ALL>` | unset | **Experimental, untested.** Also join these homes that already have an Apple TV or HomePod (`1` = `ALL`). Set it with `install.sh --all-homes=…` or the app's home picker. Which hub Apple Home makes primary is not known yet; please report what you see. |
| `HOMEROOST_DISABLE_MATTER=1` | unset (`0`) | Leave `supportsNativeMatter` at macOS stock `NO`, and do not run Matter accessories from this Mac, while keeping all other hub capabilities enabled. |
| `HOMEROOST_SPOOF_VERSION=X.Y` | `18.5` | Override the software version string reported in the scoped Apple TV `HMFProductInfo` (experimental; default `18.5`). |
| `HOMEROOST_HK_VERSION=X.Y` | unset | Experimental: override `+[HMDHomeKitVersion currentVersion]` (e.g., `13.4`) to test client version gates. Leave unset for stock macOS 15.8.x `12.5`. |
| `HOMEROOST_DISABLE_DDP_FIX=1` | unset (`0`) | Opt out of returning an empty OPACK `ddp` dictionary when `domainDataPairsPayload` is empty (enabled by default to silence StatusKit's `Failed to create state domain data from record` log). |
| `HOMEROOST_PERSIST_RESIDENT_HOME_UUID=<UUID\|ALL>` | unset | Experimental: persist a linked `MKFAppleMediaAccessory` + `MKFResident` record into CoreData/CloudKit for the specified home UUID so unmodified remote clients receive `rawCapabilities` (`supportsResidentSelection`). |
| `HOMEROOST_REMOVE_PERSISTED_HOME_UUID=<UUID\|ALL>` | unset | Experimental: cleanly remove the persisted `MKFResident` + `MKFAppleMediaAccessory` records created by `HOMEROOST_PERSIST_RESIDENT_HOME_UUID` for the specified home UUID. |
| `HOMEROOST_DISABLE=1` | unset (`0`) | Disable all hooks at `homed` startup without uninstalling files. |
| `/tmp/homeroost.disable` | absent | File-based kill-switch: if present, skips all hooks on next `homed` launch (no `sudo` required). |
| `defaults write com.apple.homed HomeRoostDisabled -bool YES` | `NO` | Per-user defaults kill-switch for `residentEnabledState` / `isResidentEnabled` / `findResidents`. |

---

## Using the Mac App (`HomeRoost.dmg`)

Open `build/HomeRoost.dmg` and drag **HomeRoost.app** to **Applications**.

- **Client-only safeguard:** On Macs with SIP enabled, **Install Hub** stays disabled and a warning banner explains why `com.apple.homed` is untouched.
- **First-launch walkthrough (`?`):** Opens automatically once on first launch with 4 plain-language steps (live Mac readiness verdict, numbered install steps with green checkmarks, and a dynamic one-line next-step hint). Re-open anytime via the **`?`** button in the header.
- **Appearance switcher:** Toggle **System / Light / Dark** in the top-right header pill (defaults to **System** and saved in `UserDefaults`; preview env flags never overwrite saved preferences). macOS **Increase Contrast** is followed automatically.
- **Pre-install review sheet:** Clicking **Install Hub** opens a confirmation sheet listing every file written (2 files by default, or 4 files with `--persist`) before the macOS admin password prompt appears.
- **Status & diagnostics:** Displays live `homed` status output with one-click **Copy** and **Refresh**, plus **Back Up** and **Uninstall** (with optional `--clean-persisted` toggle).

### Updates

HomeRoost checks GitHub for a new release once a day and shows its release notes. Open **HomeRoost → Settings** (or **Updates** in the footer) to change this:

- **Check for updates:** every time HomeRoost opens, every day (default), every week, or never. With *Never*, the app makes no network requests unless you click **Check Now**.
- **Download and install automatically:** off by default. When on, the update is installed when you restart or quit HomeRoost.
- **Include test builds:** off by default.

**Skip This Version** hides one release. **HomeRoost → Check for Updates…** shows it again.

Before replacing itself, the app checks the download against the release's `SHA256SUMS.txt` and GitHub's own checksum, and checks the app's identity, version and signature seal. The app is ad-hoc signed, so these checks prove the file is intact, not who built it.

An update replaces the **app only**. If this Mac is your hub, it keeps running the installed version until you click **Install Hub** again.

---

## Refreshing Apple Home After Install

If Apple Home was already open on your iPhone or MacBook before `homed` elected itself, force-quit and reopen Apple Home (or switch between homes once) to refresh the cached hub state and reveal the **Automation** tab.
