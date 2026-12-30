#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${ROOT}/build"
APP_DIR="${BUILD_DIR}/HomeRoost.app"
DMG_PATH="${BUILD_DIR}/HomeRoost.dmg"
STAGE_DIR="${BUILD_DIR}/dmg-stage"
SDK="$(xcrun --show-sdk-path)"

if [[ ! -f "${BUILD_DIR}/libhomeroost.dylib" ]]; then
  echo "ERROR: ${BUILD_DIR}/libhomeroost.dylib not found. Run 'make universal' first." >&2
  exit 1
fi

if [[ ! -f "${BUILD_DIR}/homeroost-outlet" || ! -s "${BUILD_DIR}/OUTLET-LICENSES.txt" ]]; then
  echo "ERROR: the outlet helper or its licenses are missing in ${BUILD_DIR}. Run 'make outlet' first." >&2
  exit 1
fi

rm -rf "${APP_DIR}" "${DMG_PATH}" "${STAGE_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS" "${APP_DIR}/Contents/Resources/scripts" "${APP_DIR}/Contents/Resources/IconsPNG"

echo "[mac-app] Compiling arm64..."
xcrun swiftc -O -parse-as-library -target arm64-apple-macosx14.0 -sdk "${SDK}" \
  -o "${BUILD_DIR}/HomeRoost_arm64" \
  "${ROOT}/mac-app/"*.swift

echo "[mac-app] Compiling x86_64..."
xcrun swiftc -O -parse-as-library -target x86_64-apple-macosx14.0 -sdk "${SDK}" \
  -o "${BUILD_DIR}/HomeRoost_x86_64" \
  "${ROOT}/mac-app/"*.swift

echo "[mac-app] Creating universal binary..."
lipo -create -output "${APP_DIR}/Contents/MacOS/HomeRoost" \
  "${BUILD_DIR}/HomeRoost_arm64" "${BUILD_DIR}/HomeRoost_x86_64"
rm -f "${BUILD_DIR}/HomeRoost_arm64" "${BUILD_DIR}/HomeRoost_x86_64"

cp "${ROOT}/mac-app/Info.plist" "${APP_DIR}/Contents/Info.plist"
cp "${BUILD_DIR}/libhomeroost.dylib" "${APP_DIR}/Contents/Resources/libhomeroost.dylib"
install -m 0755 "${BUILD_DIR}/homeroost-outlet" "${APP_DIR}/Contents/Resources/homeroost-outlet"
cp "${BUILD_DIR}/OUTLET-LICENSES.txt" "${APP_DIR}/Contents/Resources/"
cp "${ROOT}/scripts/"*.sh "${APP_DIR}/Contents/Resources/scripts/"
cp "${ROOT}/scripts/apns-relay.pl" "${APP_DIR}/Contents/Resources/scripts/"
chmod +x "${APP_DIR}/Contents/Resources/scripts/"*.sh

if [[ -f "${ROOT}/mac-app/Assets/HomeRoost.icns" ]]; then
  cp "${ROOT}/mac-app/Assets/HomeRoost.icns" "${APP_DIR}/Contents/Resources/HomeRoost.icns"
fi
if [[ -d "${ROOT}/mac-app/Assets/IconsPNG" ]]; then
  cp "${ROOT}/mac-app/Assets/IconsPNG/"*.png "${APP_DIR}/Contents/Resources/IconsPNG/"
fi

echo "[mac-app] Ad-hoc signing ${APP_DIR}..."
codesign --force --deep --sign - --timestamp=none "${APP_DIR}"

echo "[mac-app] Packaging ${DMG_PATH}..."
if command -v dmgbuild >/dev/null 2>&1; then
  dmgbuild -s "${ROOT}/mac-app/dmg/dmg-settings.py" \
    -D "app=${APP_DIR}" \
    -D "icon=${ROOT}/mac-app/Assets/HomeRoost.icns" \
    -D "background=${ROOT}/mac-app/dmg/background.png" \
    "HomeRoost" "${DMG_PATH}"
elif command -v uvx >/dev/null 2>&1; then
  uvx dmgbuild -s "${ROOT}/mac-app/dmg/dmg-settings.py" \
    -D "app=${APP_DIR}" \
    -D "icon=${ROOT}/mac-app/Assets/HomeRoost.icns" \
    -D "background=${ROOT}/mac-app/dmg/background.png" \
    "HomeRoost" "${DMG_PATH}"
else
  echo "[mac-app] dmgbuild not found; falling back to plain hdiutil create"
  mkdir -p "${STAGE_DIR}"
  cp -R "${APP_DIR}" "${STAGE_DIR}/HomeRoost.app"
  ln -s /Applications "${STAGE_DIR}/Applications"
  hdiutil create -volname "HomeRoost" -srcfolder "${STAGE_DIR}" -ov -format UDZO "${DMG_PATH}" >/dev/null
  rm -rf "${STAGE_DIR}"
fi

echo "[mac-app] Built ${DMG_PATH}"
ls -lh "${DMG_PATH}"
