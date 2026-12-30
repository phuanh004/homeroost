# 🧩 How it works

macOS already contains the code that runs a home hub. It stays off because a Mac does not report itself as a device that can be one.

1. `install.sh` starts Apple's home service, `homed`, from a copy of its launch settings. The copy also loads `libhomeroost.dylib`.
2. The library checks that it is inside `homed` and that the kill switch is off. Otherwise it does nothing.
3. Once the HomeKit framework has loaded, the library replaces a small set of Objective-C methods while the service runs. This Mac then reports that it can be a hub. Other devices are still reported as they are.
4. For a home you own that has no hub, the library adds this Mac as a hub candidate. Apple's own code does the rest.

No Apple file is changed on disk. With the default install, a reboot brings back the normal service.

## Persisted mode & post-reboot behavior

By default, HomeRoost only injects an in-memory `HMDResidentDevice`. Because HH2 clients check `[resident hf_linkedAccessory]` and `rawCapabilities` from CloudKit/CoreData, unmodified clients may display a `?` icon, "No Response", or "Software Update Required".

When `HOMEROOST_PERSIST_RESIDENT_HOME_UUID=<UUID|ALL>` is set, HomeRoost writes a linked `MKFResident` + `MKFAppleMediaAccessory` pair through Apple's own `materializeOrCreate*` helpers so CloudKit syncs full capabilities to unmodified clients. On Mac mini M2 (`15.8.1`), stock `homed` continued acting as primary resident across a reboot even without `libhomeroost.dylib` loaded. Remove these records cleanly with `./scripts/uninstall.sh --clean-persisted`.

## The outlet

The optional outlet is a separate program, `homeroost-outlet`, started by a LaunchAgent for the signed-in user. It is a Matter accessory built with [rs-matter](https://github.com/project-chip/rs-matter). It does not touch `homed` or the library and needs no admin rights.

- **Watts** come from the System Management Controller key `PSTR`. Apple does not document this key and can change it. Without a reading, the outlet reports no value.
- **Energy** is added up from the watts and saved every minute.
- **Pairing** uses a random code made on this Mac. iOS also adds an Apple Keychain entry and leaves it behind when you remove the outlet from Home. The helper then removes that entry, so the outlet can be added again.

## Why SIP must be off (at least for setup)

`homed` is part of macOS. With SIP on, macOS does not load outside libraries into it. After saving the hub records once, one Mac mini M2 (macOS 15.8.1) stayed the hub with SIP turned back on. Other Macs have not been tested.

## Where to look

| Path | What it holds |
| :--- | :--- |
| `src/homeroost.m` | The library (28 Objective-C runtime hooks on macOS 15) |
| `tests/test_shim.m` | The 7-scenario test harness |
| `tests/test_updates.swift` | Tests for app updates |
| `tests/test_keepalive.pl` | Tests for the APNs keepalive relay |
| `matter-outlet/` | The optional outlet (Rust) |
| `tests/test_outlet.sh` | Tests for installing and removing the outlet |
| `mac-app/` | Native universal SwiftUI app, its updater and the `.dmg` packaging script |
| `scripts/` | Install, status, backup, restore, uninstall, the optional outlet and the optional APNs keepalive |
