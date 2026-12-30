# Uninstall / Delete Guide

## Clean Rollback to Stock Apple `homed`

Run `uninstall.sh` on the target Mac:

```bash
./scripts/uninstall.sh
```

If you used `HOMEROOST_PERSIST_RESIDENT_HOME_UUID`, pass `--clean-persisted` to delete the persisted `MKFResident` and `MKFAppleMediaAccessory` records from CoreData/CloudKit before restoring stock `homed`:

```bash
./scripts/uninstall.sh --clean-persisted
```

What it does:
1. Stops the optional APNs keepalive if it is running.
2. Unloads and deletes `~/Library/LaunchAgents/dev.anhpham.homeroost.loader.plist` (if `--persist` was installed).
3. Unloads `/Library/Application Support/homeroost/com.apple.homed.plist`.
4. Bootstraps and kickstarts stock `/System/Library/LaunchAgents/com.apple.homed.plist`.
5. Deletes `/Library/Apple/usr/lib/libhomeroost.dylib` and `/Library/Application Support/homeroost/`.
6. Stops and removes the outlet helper, if installed. Its pairing stays in `~/Library/Application Support/homeroost/outlet`. To delete that too, run `./scripts/outlet.sh uninstall --forget-pairing`, then remove the outlet from Apple Home.

Verify stock state:

```bash
launchctl print "gui/$(id -u)/com.apple.homed" | grep -E "path =|state =|pid =|DYLD_INSERT_LIBRARIES"
```

Expected: `path = /System/Library/LaunchAgents/com.apple.homed.plist`, `state = running`, and no `DYLD_INSERT_LIBRARIES`.

---

## Remove Local Staging & Backup Folders (Optional)

If you want to remove all staged files and local backups after uninstalling:

```bash
rm -rf ~/homeroost-deploy ~/homeroost-backups
```

---

## Temporary Disable Without Deleting

If you only want to pause the shim temporarily without deleting files:

```bash
touch /tmp/homeroost.disable
launchctl kickstart -k "gui/$(id -u)/com.apple.homed"
```

Remove `/tmp/homeroost.disable` and kickstart `com.apple.homed` again to re-enable.
