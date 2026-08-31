#!/usr/bin/env bash
# Build (optional) and install China Shop Sourcing on a connected Android phone.
#
# Usage:
#   ./scripts/install_mobile_apk.sh          # install latest built APK
#   ./scripts/install_mobile_apk.sh --build  # rebuild then install

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOBILE_DIR="$ROOT_DIR/apps/mobile"
APK_DIR="$MOBILE_DIR/build/app/outputs/flutter-apk"

if [[ "${1:-}" == "--build" ]]; then
  export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$HOME/.gradle}"
  "$ROOT_DIR/scripts/build_live_apk.sh"
fi

pick_apk() {
  local candidates=(
    "$APK_DIR/app-arm64-v8a-release.apk"
    "$APK_DIR/app-release.apk"
  )
  local newest=""
  local newest_mtime=0
  for apk in "${candidates[@]}"; do
    [[ -f "$apk" ]] || continue
    local mtime
    mtime=$(stat -c %Y "$apk")
    if (( mtime > newest_mtime )); then
      newest_mtime=$mtime
      newest=$apk
    fi
  done
  if [[ -z "$newest" ]]; then
    echo "No release APK found. Run: ./scripts/install_mobile_apk.sh --build" >&2
    exit 1
  fi
  echo "$newest"
}

APK="$(pick_apk)"
DEVICE="$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')"
if [[ -z "$DEVICE" ]]; then
  echo "No Android device connected. Plug in the phone and enable USB debugging." >&2
  exit 1
fi

echo "==> Installing $(basename "$APK") on $DEVICE"
echo "    $(stat -c '%y' "$APK")"
adb -s "$DEVICE" install -r "$APK"
adb -s "$DEVICE" shell am start -n com.campusshoppers.mobile/com.campusshoppers.mobile.MainActivity
echo
echo "Open the app icon: China Shop Sourcing"
echo "If you also have an old Shoppia app, uninstall it to avoid opening the wrong one."
