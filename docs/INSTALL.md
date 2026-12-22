# Install & Upgrade Guide (macOS 15.8.x)

## Prerequisites

1. **Target Hub Mac** (e.g., Apple Silicon Mac mini M2):
   - macOS 15.8.x (14.8 is reported to work, but the hub needs `--persist` to come back after a reboot)
   - **SIP disabled** (`csrutil status` -> `System Integrity Protection status: disabled`)
   - Signed into your iCloud / Apple Home account (`defaults read com.apple.homed` shows `isHH2Enabled = 1`, `kHomesConfigured = 1`).
2. **Build Mac** (can be the same Mac or another Mac with Xcode installed, e.g. `x86_64` or Apple Silicon):
   - Xcode (tested with Xcode 26.3 / SDK macOS 15+).

---

## 1. Build & Verify Locally

```bash
make universal   # builds build/libhomeroost.dylib (x86_64 + arm64e), ad-hoc signed
make test        # runs all 6 test scenarios (186 assertions)
```

If you are building on an `x86_64` Mac for an Apple Silicon target Mac, also build the `arm64e` test binary:

```bash
make test_arm64e
```

---

## 2. Non-Destructive Probe (Recommended Before First Install)

Copy `build/libhomeroost.dylib` (and `scripts/`) to the target Mac (e.g., `~/homeroost-deploy/`), then verify `dyld` accepts the dylib on a platform binary without touching `homed`:

```bash
DYLD_INSERT_LIBRARIES=~/homeroost-deploy/libhomeroost.dylib /bin/echo probe_ok
```

Expected output: `probe_ok` with exit code `0`.
*(Note: If the target Mac's login shell is `fish`, wrap commands in `/bin/sh -c '...'`.)*

---

## 3. Install (Live LaunchAgent Swap)

### Option A — Non-Persistent (Recommended While Testing)
Installs `/Library/Apple/usr/lib/libhomeroost.dylib` (explicitly allowed by `system.sb` / `com.apple.homed.sb`) and swaps `gui/$UID/com.apple.homed` to `/Library/Application Support/homeroost/com.apple.homed.plist`. **Reverts automatically on reboot.**

```bash
./scripts/install.sh ./build/libhomeroost.dylib
```

### Option B — Persistent Across Reboots
Also installs `~/Library/LaunchAgents/dev.anhpham.homeroost.loader.plist` + `/Library/Application Support/homeroost/reload_homed.sh` so the override is re-applied on login:

```bash
./scripts/install.sh --persist ./build/libhomeroost.dylib
```

---

## 4. Verify Installation

```bash
./scripts/status.sh
```

Confirm:
- `homed` PID is running with `DYLD_INSERT_LIBRARIES => /Library/Apple/usr/lib/libhomeroost.dylib`
- `lsof` lists `/Library/Apple/usr/lib/libhomeroost.dylib`
- Zero crash reports in `DiagnosticReports`
- `os_log` shows `installed 24 hooks`, `Initialize resident mesh: YES`, and `Set presence payload: <private> completed with error: (null)`.

---

## 5. Upgrade to a Newer Build

Re-run `install.sh` (with `--persist` if you want persistence kept) pointing at the newly built `libhomeroost.dylib`. Taking a backup first via [`backup.sh`](BACKUP-RESTORE.md) is recommended.
