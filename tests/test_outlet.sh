#!/usr/bin/env bash
# Installs a stand-in helper under test labels and folders. The real outlet is not touched.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
DOMAIN="gui/$(id -u)"
LABEL="dev.anhpham.homeroost.outlet.test.$$"
SCENARIOS=(lifecycle crash clean_exit)

cleanup() {
  for scenario in "${SCENARIOS[@]}"; do
    launchctl bootout "${DOMAIN}/${LABEL}.${scenario}" 2>/dev/null || true
  done
  rm -rf "$WORK"
}
trap cleanup EXIT

outlet() { /bin/bash "${ROOT}/scripts/outlet.sh" "$@"; }
pass() { echo "ok - $1"; }
fail() { echo "FAILED - $1" >&2; exit 1; }
pid() { launchctl print "$JOB" 2>/dev/null | awk '$1 == "pid" {print $3}' || true; }

use_scenario() {
  export HOMEROOST_OUTLET_LABEL="${LABEL}.$1"
  export HOMEROOST_OUTLET_HOME="${WORK}/home of $1"
  JOB="${DOMAIN}/${HOMEROOST_OUTLET_LABEL}"
  FOLDER="${HOMEROOST_OUTLET_HOME}/Library/Application Support/homeroost"
  PLIST="${HOMEROOST_OUTLET_HOME}/Library/LaunchAgents/${HOMEROOST_OUTLET_LABEL}.plist"
}

lifecycle() {
  [[ "$(outlet status)" == "Outlet off" ]] || fail "status before install"
  outlet uninstall >/dev/null || fail "uninstall when never installed"
  pass "nothing installed"

  xattr -w com.apple.quarantine "0083;00000000;Safari;" "${WORK}/works"
  outlet install "${WORK}/works" >/dev/null || fail "install"
  [[ "$(xattr "${FOLDER}/homeroost-outlet")" != *quarantine* ]] || fail "installed helper is quarantined"
  [[ "$(outlet status)" == "Outlet running"* ]] || fail "status after install"
  [[ "$(stat -f %Lp "${FOLDER}/outlet")" == 700 ]] || fail "state folder is private"
  pass "install"

  local first
  first="$(pid)"
  outlet install "${WORK}/works" >/dev/null || fail "second install"
  [[ -n "$(pid)" && "$(pid)" != "$first" ]] || fail "second install restarts the helper"
  pass "install again"

  [[ "$(outlet status)" == *", ready to pair" ]] || fail "status before pairing"
  mkdir "${FOLDER}/outlet/matter"
  touch "${FOLDER}/outlet/matter/k_0100"
  [[ "$(outlet status)" == *", ready to pair" ]] || fail "other saved data is not a pairing"
  touch "${FOLDER}/outlet/matter/k_0001"
  [[ "$(outlet status)" == *", paired" ]] || fail "status after pairing"
  outlet reset >/dev/null || fail "reset"
  [[ "$(outlet status)" == *", ready to pair" ]] || fail "reset forgets the pairing"
  pass "pairing status and reset"

  outlet uninstall >/dev/null
  if outlet reset >/dev/null 2>&1; then fail "reset without an outlet"; fi
  [[ ! -e "$PLIST" && ! -e "${FOLDER}/homeroost-outlet" ]] || fail "uninstall leaves files"
  ! launchctl print "$JOB" >/dev/null 2>&1 || fail "uninstall leaves the job"
  [[ -f "${FOLDER}/outlet/identity" ]] || fail "uninstall keeps pairing"
  outlet uninstall >/dev/null || fail "second uninstall"
  pass "uninstall keeps pairing"

  if outlet install "${WORK}/broken" >/dev/null 2>&1; then fail "broken helper accepted"; fi
  [[ ! -e "$PLIST" && -f "${FOLDER}/outlet/identity" ]] || fail "failed install cleans up"
  pass "failed install cleans up"

  outlet uninstall --forget-pairing >/dev/null
  [[ ! -e "$FOLDER" ]] || fail "forget pairing"
  pass "forget pairing"
}

crash() {
  outlet install "${WORK}/works" >/dev/null || fail "install before a crash"
  local first
  first="$(pid)"
  kill -9 "$first"
  for ((i = 0; i < 450; i++)); do
    [[ -n "$(pid)" && "$(pid)" != "$first" ]] && { pass "restart after a crash"; return; }
    sleep 0.1
  done
  fail "restart after a crash"
}

clean_exit() {
  outlet install "${WORK}/works" >/dev/null || fail "install before a clean exit"
  kill -USR1 "$(pid)"
  sleep 35
  [[ -z "$(pid)" ]] || fail "stay off after a clean exit"
  [[ "$(outlet status)" == "Outlet installed but not running" ]] || fail "status after a clean exit"
  pass "stay off after a clean exit"
}

cat > "${WORK}/works" << 'SH'
#!/bin/bash
echo paired > "$1/identity"
trap 'exit 0' USR1
while :; do sleep 0.2; done
SH
printf '#!/bin/bash\necho "no sensor" >&2\nexit 1\n' > "${WORK}/broken"

jobs=()
for scenario in "${SCENARIOS[@]}"; do
  (trap - EXIT; use_scenario "$scenario"; "$scenario") &
  jobs+=("$!")
done
failed=0
for job in "${jobs[@]}"; do
  wait "$job" || failed=1
done
[[ "$failed" -eq 0 ]] || { echo "Outlet script test failed." >&2; exit 1; }
echo "Outlet script test passed."
