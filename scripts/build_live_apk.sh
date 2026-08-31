#!/usr/bin/env bash
# Build a production APK against the live China Shop Sourcing API.
#
# Live IoTec keys stay on the server. The app only needs the public API URL.
#
# Usage:
#   ./scripts/build_live_apk.sh
#   MODE=release ABI=all ./scripts/build_live_apk.sh
#
# Optional: copy apps/mobile/.env.live.example to .env.live to override the API URL.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOBILE_DIR="$ROOT_DIR/apps/mobile"
cd "$MOBILE_DIR"

ENV_FILE="${ENV_FILE:-.env.live}"
MODE="${MODE:-release}"
ABI="${ABI:-arm64}"

if [[ -f "$ENV_FILE" ]]; then
  set -a
  # shellcheck disable=SC1090
  source <(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' "$ENV_FILE" | sed 's/\r$//')
  set +a
fi

PIKUP_API_URL="${PIKUP_API_URL:-https://chinashopsourcing.shop/shoppia-api}"
IOTEC_USE_SANDBOX="${IOTEC_USE_SANDBOX:-false}"

if [[ "$PIKUP_API_URL" != https://* ]]; then
  echo "PIKUP_API_URL must be an https:// production URL."
  echo "Got: $PIKUP_API_URL"
  exit 1
fi

case "$MODE" in
  profile|debug|release) ;;
  *)
    echo "MODE must be profile, debug, or release (got: $MODE)"
    exit 1
    ;;
esac

PLATFORM_ARGS=()
SPLIT_ARGS=()
if [[ "$ABI" == "arm64" ]]; then
  PLATFORM_ARGS=(--target-platform=android-arm64)
elif [[ "$ABI" == "all" ]]; then
  SPLIT_ARGS=(--split-per-abi)
else
  echo "ABI must be arm64 or all (got: $ABI)"
  exit 1
fi

DEFINES=(
  --dart-define=PIKUP_API_URL="$PIKUP_API_URL"
  --dart-define=IOTEC_USE_SANDBOX="$IOTEC_USE_SANDBOX"
)

# Optional Cloudinary overrides from .env.live
if [[ -n "${CLOUDINARY_CLOUD_NAME:-}" ]]; then
  DEFINES+=(--dart-define=CLOUDINARY_CLOUD_NAME="$CLOUDINARY_CLOUD_NAME")
fi
if [[ -n "${CLOUDINARY_API_KEY:-}" ]]; then
  DEFINES+=(--dart-define=CLOUDINARY_API_KEY="$CLOUDINARY_API_KEY")
fi
if [[ -n "${CLOUDINARY_API_SECRET:-}" ]]; then
  DEFINES+=(--dart-define=CLOUDINARY_API_SECRET="$CLOUDINARY_API_SECRET")
fi

echo "==> Building $MODE APK (ABI=$ABI)"
echo "    API $PIKUP_API_URL"
echo "    IoTec sandbox=$IOTEC_USE_SANDBOX (payments go through the API)"
flutter pub get
flutter build apk --"$MODE" "${PLATFORM_ARGS[@]}" "${SPLIT_ARGS[@]}" "${DEFINES[@]}"

OUT_DIR="build/app/outputs/flutter-apk"
echo
echo "==> Done. APK(s):"
ls -lh "$OUT_DIR"/*"${MODE}".apk 2>/dev/null || ls -lh "$OUT_DIR"/*.apk

INSTALL_APK=""
if [[ "$MODE" == "release" && "$ABI" == "arm64" ]]; then
  if [[ -f "$OUT_DIR/app-arm64-v8a-release.apk" ]]; then
    INSTALL_APK="$OUT_DIR/app-arm64-v8a-release.apk"
  elif [[ -f "$OUT_DIR/app-release.apk" ]]; then
    INSTALL_APK="$OUT_DIR/app-release.apk"
  fi
elif [[ -f "$OUT_DIR/app-${MODE}.apk" ]]; then
  INSTALL_APK="$OUT_DIR/app-${MODE}.apk"
fi

echo
echo "Install on a connected phone:"
if [[ -n "$INSTALL_APK" ]]; then
  echo "  adb install -r $INSTALL_APK"
  echo
  echo "Tip: open the app named \"China Shop Sourcing\" (com.campusshoppers.mobile)."
  echo "     Uninstall old \"Shoppia\" if you still have com.shoppia.shoppia installed."
else
  echo "  adb install -r $OUT_DIR/app-*-${MODE}.apk"
fi
