#!/usr/bin/env bash
set -euo pipefail

CLEAN_PERSISTED=0
for arg in "$@"; do
  case "$arg" in
    --clean-persisted) CLEAN_PERSISTED=1 ;;
    -h|--help)
      echo "Usage: $0 [--clean-persisted]"
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $arg" >&2
      exit 1
      ;;
  esac
done

INSTALL_PATH="/Library/Apple/usr/lib/libhomeroost.dylib"
SUPPORT_DIR="/Library/Application Support/homeroost"
OVERRIDE_PLIST="${SUPPORT_DIR}/com.apple.homed.plist"
STOCK_PLIST="/System/Library/LaunchAgents/com.apple.homed.plist"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/target-user.sh"
resolve_target_user
UID_NUM="${TARGET_UID}"
LOADER_PLIST="${TARGET_HOME}/Library/LaunchAgents/dev.anhpham.homeroost.loader.plist"

if [[ -d /private/var/db/dev.anhpham.homeroost.apns ]]; then
  sudo /bin/bash "$(dirname "${BASH_SOURCE[0]}")/keepalive.sh" stop ||
    echo "WARNING: could not stop APNs keepalive. Restart this Mac to clear it." >&2
fi

if [[ -f "${TARGET_HOME}/Library/LaunchAgents/dev.anhpham.homeroost.outlet.plist" ]]; then
  HOMEROOST_TARGET_UID="${TARGET_UID}" /bin/bash "$(dirname "${BASH_SOURCE[0]}")/outlet.sh" uninstall ||
    echo "WARNING: could not remove the outlet. Run outlet.sh uninstall." >&2
fi

if [[ "$CLEAN_PERSISTED" -eq 1 && -f "${INSTALL_PATH}" && -f "${OVERRIDE_PLIST}" ]]; then
  echo "[homeroost] Cleaning persisted MKFResident / MKFAppleMediaAccessory records across homes..."
  TMP_PLIST="$(mktemp /tmp/com.apple.homed.cleanup.XXXXXX.plist)"
  trap 'rm -f "$TMP_PLIST"' EXIT
  cp "${OVERRIDE_PLIST}" "${TMP_PLIST}"
  PB="/usr/libexec/PlistBuddy"
  "$PB" -c "Delete :EnvironmentVariables:HOMEROOST_PERSIST_RESIDENT_HOME_UUID" "${TMP_PLIST}" 2>/dev/null || true
  "$PB" -c "Delete :EnvironmentVariables:HOMEROOST_REMOVE_PERSISTED_HOME_UUID" "${TMP_PLIST}" 2>/dev/null || true
  "$PB" -c "Add :EnvironmentVariables:HOMEROOST_REMOVE_PERSISTED_HOME_UUID string ALL" "${TMP_PLIST}"
  plutil -lint "${TMP_PLIST}" >/dev/null
  sudo install -m 0644 -o root -g wheel "${TMP_PLIST}" "${OVERRIDE_PLIST}"

  launchctl bootout "gui/${UID_NUM}" "${OVERRIDE_PLIST}" 2>/dev/null || true
  launchctl bootout "gui/${UID_NUM}" "${STOCK_PLIST}" 2>/dev/null || true
  sleep 1
  launchctl bootstrap "gui/${UID_NUM}" "${OVERRIDE_PLIST}"
  launchctl kickstart -k "gui/${UID_NUM}/com.apple.homed"
  echo "[homeroost] Waiting 6s for CoreData/CloudKit deletion to commit..."
  sleep 6
fi

if [[ -f "${LOADER_PLIST}" ]]; then
  echo "[homeroost] Removing persistence loader..."
  launchctl bootout "gui/${UID_NUM}" "${LOADER_PLIST}" 2>/dev/null || true
  rm -f "${LOADER_PLIST}"
fi

echo "[homeroost] Restoring stock com.apple.homed..."
launchctl bootout "gui/${UID_NUM}" "${OVERRIDE_PLIST}" 2>/dev/null || true
launchctl bootout "gui/${UID_NUM}" "${STOCK_PLIST}" 2>/dev/null || true
sleep 1
launchctl bootstrap "gui/${UID_NUM}" "${STOCK_PLIST}"
launchctl kickstart -k "gui/${UID_NUM}/com.apple.homed"

echo "[homeroost] Removing installed files..."
sudo rm -f "${INSTALL_PATH}"
sudo rm -rf "${SUPPORT_DIR}"

echo "[homeroost] Stock com.apple.homed restored."
