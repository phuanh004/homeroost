# Troubleshooting — `homeroost` (macOS 15.8.x)

Practical diagnostics and recovery steps for running `libhomeroost.dylib` with `com.apple.homed` on macOS 15.8.x (`x86_64` and Apple Silicon `arm64e`).

## Quick Diagnostic Checklist

Run the bundled health script on the hub Mac first:

```bash
./scripts/status.sh
```

A healthy, active Mac hub shows **all five** of these signals:
1. `launchctl print gui/$(id -u)/com.apple.homed` shows `path = /Library/Application Support/homeroost/com.apple.homed.plist` and `DYLD_INSERT_LIBRARIES => /Library/Apple/usr/lib/libhomeroost.dylib`.
2. `lsof -p <homed_pid> | grep homeroost` shows `/Library/Apple/usr/lib/libhomeroost.dylib` mapped (`txt`).
3. Zero recent crash reports in `~/Library/Logs/DiagnosticReports/homed*` or `/Library/Logs/DiagnosticReports/homed*`.
4. `os_log` (`subsystem == "dev.anhpham.homeroost"`) shows `installed 28 hooks` (macOS 15), `local HMDDeviceCapabilities model mutated`, `residentEnabledState orig=0 -> forcing 2`, `findResidents injected local HMDResidentDevice`, and `_startActingAsResident entered!`.
5. `os_log` (`process == "homed"`) shows `Initialize resident mesh: YES`, `Became primary resident`, and `Set presence payload: <private> completed with error: (null)`.

---

## 1. Automation Tab Still Missing / Mac Not Shown Under Home Hubs

**Symptoms:** `homed` is running with the shim, but Apple Home on iPhone/Mac still hides the **Automation** tab or does not show the Mac as a connected hub.

**Checks & fixes:**
1. **Relaunch or switch homes in Apple Home.** If the Home app was already open before `homed` elected itself, force-quit and reopen Home (or switch between homes once) to refresh cached `HMHomeHubState`.
2. **Check whether the home already has another hub.** By default HomeRoost skips homes that already have an Apple TV or HomePod. `status.sh` lists them under "homes that already have a hub".
   - To join one anyway (experimental, untested), pick it in the app or run `install.sh --all-homes=<home UUID>`. Everyone in that home depends on this Mac staying on if Apple Home makes it the main hub.
3. **Verify you are the Home Owner.** The shim intentionally skips shared homes where `[home isOwnerUser]` is `NO`.
4. **Verify iCloud / HomeKit sync on the hub Mac.** Run `defaults read com.apple.homed | grep -E 'isHH2Enabled|kHomesConfigured|HMConfiguredHomesCountStatusKey'`. On an HH2 hub, `isHH2Enabled = 1` and `kHomesConfigured = 1` should be present.
5. **Confirm StatusKit published cleanly:**
   ```bash
   /usr/bin/log show --predicate 'process == "homed" AND (category CONTAINS[c] "StatusChannel" OR category CONTAINS[c] "Roar")' --last 5m --style compact
   ```
   Look for `Set presence payload: <private> completed with error: (null)` and `Setting reachability to YES for resident <private>. isPrimary: YES`.

---

### The first remote command after a quiet period is slow

Some networks drop Apple push connections that stay idle. Try the experimental [APNs keepalive](USAGE.md#optional-apns-keepalive-for-idle-connections) and report what you see. Whether it helps depends on your network.

---

### The outlet shows "No Response" or cannot be added

1. Right after opening Home, wait a few seconds. The hub reconnects to Matter accessories when a Home app opens.
2. Run `./scripts/outlet.sh status`, or look at the switch in the app. It must say running. The Mac must be on and signed in.
3. Check **System Settings → Privacy & Security → Local Network**. If HomeRoost is listed, it must be on.
4. If the QR code does not work, use **Reset Pairing**, remove the old outlet from Apple Home and scan the new code.

---

### The hub shows "Software Update Required"

The Home app on macOS 26.6.2 shows this for a hub on macOS 15.8.1. If you see it, report both macOS versions and whether remote control and automations work.

---

## 2. `libhomeroost.dylib` Is Not Mapped in `homed` (`lsof` Empty)

**Symptoms:** `homed` runs, but `lsof` does not show `libhomeroost.dylib` and `os_log` has no `dev.anhpham.homeroost` entries.

**Checks & fixes:**
1. **Verify SIP status:**
   ```bash
   csrutil status
   ```
   With SIP fully `enabled`, `dyld` strips `DYLD_INSERT_LIBRARIES` from platform binaries like `homed`. Test non-destructively with:
   ```bash
   DYLD_INSERT_LIBRARIES=/Library/Apple/usr/lib/libhomeroost.dylib /bin/echo probe_ok
   ```
2. **Verify sandbox-allowed path.** `com.apple.homed.sb` denies `file-map-executable` everywhere except paths allowed by `system.sb`, which explicitly permits `/Library/Apple/usr/lib`. Do **not** load the dylib from `~/Downloads`, `/tmp`, or `/usr/local/lib`.
3. **Verify architecture slice and signature:**
   ```bash
   lipo -info /Library/Apple/usr/lib/libhomeroost.dylib   # must include x86_64 and/or arm64e
   codesign -dv /Library/Apple/usr/lib/libhomeroost.dylib
   ```
   On Apple Silicon (`arm64e`), `homed` runs as `arm64e` (not `arm64`), so the dylib must contain an `arm64e` slice and be ad-hoc signed (`sudo codesign -f -s - --timestamp=none /Library/Apple/usr/lib/libhomeroost.dylib`).
4. **Apple Silicon ABI/AMFI rejection (on newer macOS builds):** If `/bin/echo` fails with an `arm64e` ABI mismatch or AMFI library-validation error even with SIP disabled, Apple Silicon requires `-arm64e_preview_abi` (and optionally `amfi_get_out_of_my_way=1`) in `nvram boot-args` + a reboot. *(Not required on macOS 15.8.1 M2 with `csrutil status: disabled`.)*

---

## 3. Emergency Recovery / `homed` Crash-Looping

If `homed` ever crashes or destabilizes after an OS update:

1. **Instant kill-switch (no `sudo` needed):**
   ```bash
   touch /tmp/homeroost.disable
   launchctl kickstart -k "gui/$(id -u)/com.apple.homed"
   ```
   The constructor sees `/tmp/homeroost.disable`, logs `disabled by kill-switch`, and skips all hooks.
2. **Per-user defaults kill-switch:**
   ```bash
   defaults write com.apple.homed HomeRoostDisabled -bool YES
   launchctl kickstart -k "gui/$(id -u)/com.apple.homed"
   ```
3. **Full uninstall back to stock Apple `homed`:**
   ```bash
   ./scripts/uninstall.sh
   ```
4. **If crashes occur only in Matter/Thread code paths:** Set `HOMEROOST_DISABLE_MATTER=1` in the override plist's `EnvironmentVariables` to leave `supportsNativeMatter` at macOS's stock `NO`.
5. **Inspect crash reports:**
   ```bash
   ls -lt ~/Library/Logs/DiagnosticReports/homed* /Library/Logs/DiagnosticReports/homed* 2>/dev/null | head -n 5
   ```

---

## 4. Hooks Not Firing / `dyld4` Late-Load Notes (For Developers)

- `homed` does **not** link `HomeKitDaemon.framework` at load time (`otool -L` shows only `HMFoundation`, `Foundation`, `MatterPlugin`, `SoftLinking`). It loads `HomeKitDaemon.framework` (HH2) or `HomeKitDaemonLegacy.framework` (HH1) dynamically at runtime.
- On macOS 15 (`dyld4`), `_dyld_register_func_for_add_image` fires **before** `libobjc` maps the new image's classes, so relying solely on `_dyld_register_func_for_add_image` misses `HMDDeviceCapabilities`.
- Do **not** swizzle from inside `objc_addLoadImageFunc` — `libobjc` holds `runtimeLock` during that callback, and calling `class_replaceMethod` triggers `runtimeLock.assertUnlocked()` (`SIGILL` / `Illegal instruction: 4`).
- The shim uses `DYLD_INTERPOSE(hk_dlopen, dlopen)` (built with `-Wl,-not_for_dyld_shared_cache`) plus `NSBundle` `load` / `loadAndReturnError:` swizzles, which run after `libobjc` finishes mapping classes and releases `runtimeLock`.

---

## 5. Interpreting `homed` Log Messages

| Log Message | Meaning | Action Needed? |
|---|---|---|
| `[com.apple.HomeKit:HMDHomeManager] Initialize resident mesh: YES` | `homed` accepted `isResidentCapable` + `isResidentEnabled` and started the resident mesh. | Normal (good). |
| `[com.apple.HomeKit:StatusChannel] Set presence payload: <private> completed with error: (null)` | Apple's production StatusKit accepted the Mac's primary-resident presence. | Normal (good). |
| `[com.apple.HomeKit:HMDResidentSyncManager] Became primary resident...` | Mac won election for that home. | Normal (good). |
| `[com.apple.HomeKit:HMDResidentSyncManager] Failed to fetch home data ... Code=23 "Cannot send message because the current device is the primary resident"` | Transient self-fetch right as the Mac transitions from non-primary to primary. | Normal / benign. |
| `[com.apple.HomeKit:ResidentChannel] Failed to create state domain data from record <private>` | Non-fatal warning when parsing one optional domain-data field on the StatusKit record; primary reachability & remote control still succeed. Silenced by default since 0.1.0. | Harmless. |
| `[com.apple.HomeKit:Resident.Device.Primary.Discovery.Manager] Primary discovery failed with error: Error Domain=HMErrorDomain Code=91` | `HMErrorCodeNoHomeHub` — no resident exists for that home yet (`findResidents` returned empty). | Check Issue #1 above. |

---

## 6. Persistence & Remote Shell Notes

- **Non-persistent by default:** `install.sh` swaps `gui/$UID/com.apple.homed` in memory only. A reboot reverts to stock `com.apple.homed`. Pass `--persist` to `install.sh` to install `~/Library/LaunchAgents/dev.anhpham.homeroost.loader.plist`.
- **`fish` login shell over SSH:** If the target Mac's default shell is `fish`, wrap POSIX shell commands in `/bin/sh -c '...'` when running remote scripts over SSH.
