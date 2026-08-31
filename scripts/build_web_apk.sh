#!/usr/bin/env bash
# Build the Capacitor Android APK from the Next.js web app.
#
# Usage:
#   ./scripts/build_web_apk.sh
#   MODE=release ./scripts/build_web_apk.sh
#
# Requires apps/web/.env.local (or .env.production.local) with Firebase keys
# and NEXT_PUBLIC_API_URL pointing at the live HTTPS API.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WEB="$ROOT/apps/web"
MODE="${MODE:-release}"

ensure_node_22() {
  local major
  major="$(node -p 'parseInt(process.versions.node.split(".")[0], 10)' 2>/dev/null || echo 0)"
  if [[ "$major" -ge 22 ]]; then
    return 0
  fi

  export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
  if [[ -s "$NVM_DIR/nvm.sh" ]]; then
    # shellcheck disable=SC1090
    . "$NVM_DIR/nvm.sh"
    nvm use 22 >/dev/null 2>&1 || nvm install 22
    major="$(node -p 'parseInt(process.versions.node.split(".")[0], 10)' 2>/dev/null || echo 0)"
    if [[ "$major" -ge 22 ]]; then
      return 0
    fi
  fi

  echo "Capacitor 8 requires Node.js 22+. Current: $(node -v 2>/dev/null || echo unknown)"
  echo "Install Node 22 with nvm:"
  echo "  curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash"
  echo "  source ~/.nvm/nvm.sh && nvm install 22"
  exit 1
}

ensure_node_22

echo "==> Using Node $(node -v)"

echo "==> Building static web export"
"$ROOT/scripts/build_web.sh"

cd "$WEB"

echo "==> Syncing Capacitor Android project"
npx cap sync android

echo "==> Building Android APK ($MODE)"
cd android
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$HOME/.gradle}"
if [[ "$MODE" == "release" ]]; then
  ./gradlew assembleRelease
  if [[ -f app/build/outputs/apk/release/app-release.apk ]]; then
    OUT="$WEB/android/app/build/outputs/apk/release/app-release.apk"
  else
    OUT="$WEB/android/app/build/outputs/apk/release/app-release-unsigned.apk"
  fi
else
  ./gradlew assembleDebug
  OUT="$WEB/android/app/build/outputs/apk/debug/app-debug.apk"
fi

echo
echo "==> Done"
echo "    APK: $OUT"
echo
echo "Install on a connected phone:"
echo "  adb install -r \"$OUT\""
echo
echo "Package: com.campusshoppers.mobile — China Shop Sourcing web APK"
echo "Tip: if Google sign-in fails with DEVELOPER_ERROR, add your keystore SHA-1"
echo "     in Firebase Console → Project settings → Android app, then rebuild."
