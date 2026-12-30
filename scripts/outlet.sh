#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 install /path/to/homeroost-outlet | status | reset | uninstall [--forget-pairing]"
}

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/target-user.sh"

LABEL="${HOMEROOST_OUTLET_LABEL:-dev.anhpham.homeroost.outlet}"
APP_ID="dev.anhpham.homeroost.app"
KILL_SWITCH="/tmp/homeroost.disable"

use_target_user() {
  resolve_target_user
  local home="${HOMEROOST_OUTLET_HOME:-$TARGET_HOME}"
  JOB="gui/${TARGET_UID}/${LABEL}"
  FOLDER="${home}/Library/Application Support/homeroost"
  BINARY="${FOLDER}/homeroost-outlet"
  STATE="${FOLDER}/outlet"
  PLIST="${home}/Library/LaunchAgents/${LABEL}.plist"
}

is_loaded() {
  launchctl print "$JOB" >/dev/null 2>&1
}

running_pid() {
  launchctl print "$JOB" 2>/dev/null | awk '$1 == "pid" {print $3}' || true
}

unload() {
  is_loaded || return 0
  launchctl bootout "$JOB" 2>/dev/null || true
  for ((i = 0; i < 100; i++)); do
    is_loaded || return 0
    sleep 0.1
  done
  echo "ERROR: could not stop the outlet. Try again." >&2
  return 1
}

write_plist() {
  local staged="${PLIST}.new"
  as_target_user tee "$staged" >/dev/null << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict/></plist>
EOF
  as_target_user plutil -insert Label -string "$LABEL" "$staged"
  as_target_user plutil -insert AssociatedBundleIdentifiers -string "$APP_ID" "$staged"
  as_target_user plutil -insert ProgramArguments -array "$staged"
  as_target_user plutil -insert ProgramArguments.0 -string "$BINARY" "$staged"
  as_target_user plutil -insert ProgramArguments.1 -string "$STATE" "$staged"
  as_target_user plutil -insert RunAtLoad -bool true "$staged"
  # The helper exits cleanly only for the kill switch, and must then stay off.
  as_target_user plutil -insert KeepAlive -dictionary "$staged"
  as_target_user plutil -insert KeepAlive.SuccessfulExit -bool false "$staged"
  as_target_user plutil -insert ThrottleInterval -integer 30 "$staged"
  as_target_user plutil -insert StandardErrorPath -string "${STATE}/error.log" "$staged"
  as_target_user plutil -lint "$staged" >/dev/null
  as_target_user mv -f "$staged" "$PLIST"
}

stays_running() {
  local first="" pid
  for ((i = 0; i < 50; i++)); do
    first="$(running_pid)"
    [[ -n "$first" ]] && break
    sleep 0.1
  done
  [[ -n "$first" ]] || return 1
  sleep 5
  pid="$(running_pid)"
  [[ "$pid" == "$first" ]]
}

is_paired() {
  compgen -G "${STATE}/matter/k_00[0-9a-f][0-9a-f]" >/dev/null
}

start_or_remove() {
  launchctl enable "$JOB"
  launchctl bootstrap "gui/${TARGET_UID}" "$PLIST"
  if ! stays_running; then
    echo "ERROR: the outlet did not stay running. It was removed; pairing data was kept." >&2
    as_target_user tail -n 5 "${STATE}/error.log" >&2 2>/dev/null || true
    remove_program
    exit 1
  fi
}

remove_program() {
  unload
  as_target_user rm -f "$PLIST" "${PLIST}.new" "$BINARY" "${BINARY}.new"
}

install_outlet() {
  local source="$1"
  if [[ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" != 1 ]]; then
    echo "ERROR: the outlet needs a Mac with Apple Silicon." >&2
    exit 1
  fi
  if [[ ! -f "$source" ]]; then
    echo "ERROR: outlet helper not found at ${source}" >&2
    exit 1
  fi
  if [[ -e "$KILL_SWITCH" ]]; then
    echo "ERROR: HomeRoost is turned off by ${KILL_SWITCH}. Remove that file first." >&2
    exit 1
  fi
  use_target_user

  as_target_user mkdir -p "$FOLDER" "$(dirname "$PLIST")"
  as_target_user mkdir -p -m 700 "$STATE"
  # cp and install would also copy the download quarantine, and macOS could block the helper.
  as_target_user tee "${BINARY}.new" < "$source" >/dev/null
  as_target_user chmod 0755 "${BINARY}.new"
  unload
  as_target_user mv -f "${BINARY}.new" "$BINARY"
  as_target_user rm -f "${STATE}/error.log"
  write_plist

  start_or_remove
  echo "[homeroost] Outlet running. It starts again when ${TARGET_USER} signs in."
  echo "[homeroost] If macOS asks about devices on your local network, choose Allow."
}

reset_outlet() {
  use_target_user
  if [[ ! -f "$PLIST" || ! -f "$BINARY" ]]; then
    echo "ERROR: the outlet is not installed." >&2
    exit 1
  fi
  if [[ -e "$KILL_SWITCH" ]]; then
    echo "ERROR: HomeRoost is turned off by ${KILL_SWITCH}. Remove that file first." >&2
    exit 1
  fi
  unload
  as_target_user rm -rf "$STATE"
  as_target_user mkdir -p -m 700 "$STATE"
  start_or_remove
  echo "[homeroost] Outlet has a new pairing code. Remove the old outlet from Apple Home."
}

uninstall_outlet() {
  use_target_user
  remove_program
  if [[ "$1" -eq 1 ]]; then
    as_target_user rm -rf "$STATE"
    echo "[homeroost] Outlet and its pairing removed. Remove it from Apple Home too."
  elif [[ -d "$STATE" ]]; then
    echo "[homeroost] Outlet removed. Pairing kept, so installing again brings it back."
  else
    echo "[homeroost] Outlet is not installed."
  fi
  as_target_user rmdir "$FOLDER" 2>/dev/null || true
}

outlet_status() {
  use_target_user >/dev/null
  local pid
  pid="$(running_pid)"
  if [[ -n "$pid" ]]; then
    if is_paired; then
      echo "Outlet running (pid ${pid}), paired"
    else
      echo "Outlet running (pid ${pid}), ready to pair"
    fi
  elif [[ -e "$KILL_SWITCH" && -f "$PLIST" ]]; then
    echo "Outlet stopped by ${KILL_SWITCH}"
  elif [[ -f "$PLIST" ]]; then
    echo "Outlet installed but not running"
  else
    echo "Outlet off"
  fi
}

case "${1:-}:$#" in
  install:2) install_outlet "$2" ;;
  uninstall:1) uninstall_outlet 0 ;;
  uninstall:2)
    [[ "$2" == --forget-pairing ]] || { usage >&2; exit 2; }
    uninstall_outlet 1 ;;
  status:1) outlet_status ;;
  reset:1) reset_outlet ;;
  -h:1 | --help:1) usage ;;
  *) usage >&2; exit 2 ;;
esac
