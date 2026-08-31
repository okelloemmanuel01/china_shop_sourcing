#!/usr/bin/env bash
# Build a lightweight test APK with IoTec sandbox keys.
#
# Usage:
#   1) cp .env.sandbox.example .env.sandbox
#   2) Fill in your sandbox keys in .env.sandbox
#   3) ./scripts/build_sandbox_apk.sh
#
# Options:
#   MODE=profile|debug|release   (default: profile — much smaller than debug)
#   ABI=arm64|all                (default: arm64 — one APK for most phones)
#
# Examples:
#   ./scripts/build_sandbox_apk.sh
#   MODE=debug ./scripts/build_sandbox_apk.sh
#   ABI=all MODE=profile ./scripts/build_sandbox_apk.sh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOBILE_DIR="$ROOT_DIR/apps/mobile"
cd "$MOBILE_DIR"

ENV_FILE="${ENV_FILE:-.env.sandbox}"
MODE="${MODE:-profile}"
ABI="${ABI:-arm64}"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Missing $ENV_FILE"
  echo "Copy the example and fill sandbox keys:"
  echo "  cp .env.sandbox.example .env.sandbox"
  exit 1
fi

# Load KEY=VALUE lines (ignore comments / blanks)
set -a
# shellcheck disable=SC1090
source <(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' "$ENV_FILE" | sed 's/\r$//')
set +a

IOTEC_CLIENT_ID="${IOTEC_CLIENT_ID:-}"
IOTEC_CLIENT_SECRET="${IOTEC_CLIENT_SECRET:-}"
IOTEC_WALLET_ID="${IOTEC_WALLET_ID:-}"
IOTEC_USE_SANDBOX="${IOTEC_USE_SANDBOX:-true}"
UI_ONLY="${UI_ONLY:-0}"

missing=()
[[ -z "$IOTEC_WALLET_ID" ]] && missing+=("IOTEC_WALLET_ID")
if [[ "$UI_ONLY" != "1" ]]; then
  [[ -z "$IOTEC_CLIENT_ID" ]] && missing+=("IOTEC_CLIENT_ID")
  [[ -z "$IOTEC_CLIENT_SECRET" ]] && missing+=("IOTEC_CLIENT_SECRET")
fi

if ((${#missing[@]} > 0)); then
  echo "Missing values in $ENV_FILE:"
  for key in "${missing[@]}"; do
    echo "  - $key"
  done
  echo
  echo "The wallet email only gives WALLET_ID + test phone."
  echo "CLIENT_ID and CLIENT_SECRET come from the ioTec dashboard"
  echo "(API / OAuth credentials) or your ioTec account manager."
  echo
  echo "Edit $ENV_FILE, then re-run:"
  echo "  nano $ENV_FILE"
  echo "  ./scripts/build_sandbox_apk.sh"
  echo
  echo "Or build a UI-only APK without MoMo keys:"
  echo "  UI_ONLY=1 ./scripts/build_sandbox_apk.sh"
  exit 1
fi

if [[ "$UI_ONLY" == "1" ]]; then
  echo "==> UI_ONLY=1 — MoMo payments will not work in this build"
fi

DEFINES=(
  --dart-define=IOTEC_CLIENT_ID="$IOTEC_CLIENT_ID"
  --dart-define=IOTEC_CLIENT_SECRET="$IOTEC_CLIENT_SECRET"
  --dart-define=IOTEC_WALLET_ID="$IOTEC_WALLET_ID"
  --dart-define=IOTEC_USE_SANDBOX="$IOTEC_USE_SANDBOX"
  --dart-define=IOTEC_AUTH_SCOPE="${IOTEC_AUTH_SCOPE:-}"
)

if [[ -n "${IOTEC_TEST_PHONE:-}" ]]; then
  DEFINES+=(--dart-define=IOTEC_TEST_PHONE="$IOTEC_TEST_PHONE")
fi

# Optional Cloudinary overrides
if [[ -n "${CLOUDINARY_CLOUD_NAME:-}" ]]; then
  DEFINES+=(--dart-define=CLOUDINARY_CLOUD_NAME="$CLOUDINARY_CLOUD_NAME")
fi
if [[ -n "${CLOUDINARY_API_KEY:-}" ]]; then
  DEFINES+=(--dart-define=CLOUDINARY_API_KEY="$CLOUDINARY_API_KEY")
fi
if [[ -n "${CLOUDINARY_API_SECRET:-}" ]]; then
  DEFINES+=(--dart-define=CLOUDINARY_API_SECRET="$CLOUDINARY_API_SECRET")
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

echo "==> Building $MODE APK (ABI=$ABI) with sandbox IoTec keys"
flutter pub get
flutter build apk --"$MODE" "${PLATFORM_ARGS[@]}" "${SPLIT_ARGS[@]}" "${DEFINES[@]}"

OUT_DIR="build/app/outputs/flutter-apk"
echo
echo "==> Done. APK(s):"
ls -lh "$OUT_DIR"/*"${MODE}".apk 2>/dev/null || ls -lh "$OUT_DIR"/*.apk

echo
echo "Install on a connected phone (arm64):"
if [[ "$MODE" == "profile" && "$ABI" == "arm64" ]]; then
  echo "  adb install -r $OUT_DIR/app-arm64-v8a-profile.apk"
elif [[ "$MODE" == "debug" && "$ABI" == "arm64" ]]; then
  echo "  adb install -r $OUT_DIR/app-arm64-v8a-debug.apk"
elif [[ "$MODE" == "release" && "$ABI" == "arm64" ]]; then
  echo "  adb install -r $OUT_DIR/app-arm64-v8a-release.apk"
else
  echo "  adb install -r $OUT_DIR/app-*-${MODE}.apk"
fi
