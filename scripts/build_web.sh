#!/usr/bin/env bash
# Build PikUp web as a static export for DreamHost (or any Apache/static host).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WEB="$ROOT/apps/web"
HTACCESS_SRC="$WEB/public/.htaccess"
ALLOW_LOCALHOST_API="${ALLOW_LOCALHOST_API:-0}"

cd "$WEB"

env_file=""
for candidate in .env.production.local .env.local .env.production; do
  if [[ -f "$candidate" ]]; then
    env_file="$candidate"
    break
  fi
done

if [[ -z "$env_file" ]]; then
  echo "Missing env file. Copy apps/web/.env.example to apps/web/.env.local and fill in production values."
  exit 1
fi

read_env() {
  local key="$1"
  if [[ -n "${!key:-}" ]]; then
    printf '%s' "${!key}"
    return
  fi
  local line
  line="$(grep -E "^${key}=" "$env_file" | tail -1 || true)"
  printf '%s' "${line#*=}" | tr -d '"' | tr -d "'"
}

api_url="$(read_env NEXT_PUBLIC_API_URL)"
site_url="$(read_env NEXT_PUBLIC_SITE_URL)"
firebase_key="$(read_env NEXT_PUBLIC_FIREBASE_API_KEY)"
firebase_app="$(read_env NEXT_PUBLIC_FIREBASE_APP_ID)"

if [[ -z "$firebase_key" || -z "$firebase_app" ]]; then
  echo "Firebase web keys are missing in ${env_file}."
  echo "Set NEXT_PUBLIC_FIREBASE_API_KEY and NEXT_PUBLIC_FIREBASE_APP_ID, then rebuild."
  exit 1
fi

if [[ -z "$api_url" ]]; then
  echo "NEXT_PUBLIC_API_URL is empty in ${env_file}."
  exit 1
fi

if [[ "$api_url" == *"localhost"* || "$api_url" == *"127.0.0.1"* ]]; then
  echo "NEXT_PUBLIC_API_URL is ${api_url}"
  echo "DreamHost visitors cannot reach your laptop. Set this to the live HTTPS API URL."
  if [[ "$ALLOW_LOCALHOST_API" != "1" ]]; then
    echo "To skip this check: ALLOW_LOCALHOST_API=1 $0"
    exit 1
  fi
  echo "Continuing anyway because ALLOW_LOCALHOST_API=1."
fi

if [[ -n "$site_url" && "$site_url" != http://* && "$site_url" != https://* ]]; then
  echo "NEXT_PUBLIC_SITE_URL should be an http(s):// origin, e.g. https://shop.example.com"
  exit 1
fi

echo "==> Installing web dependencies"
npm install --legacy-peer-deps

echo "==> Building static export (env: ${env_file})"
NEXT_IGNORE_INCORRECT_LOCKFILE=1 npm run build

if [[ ! -d out ]]; then
  echo "Build finished but apps/web/out/ is missing."
  exit 1
fi

if [[ -f "$HTACCESS_SRC" ]]; then
  cp "$HTACCESS_SRC" out/.htaccess
fi
find out -name "*.txt" -type f -delete

# DreamHost ships placeholder files; a zip is easy to upload and extract in the panel.
mkdir -p "$ROOT/dist"
zip_path="$ROOT/dist/pikup-web-dreamhost.zip"
rm -f "$zip_path"
(
  cd out
  zip -qr "$zip_path" .
)

echo
echo "==> Static site ready"
echo "    Folder: apps/web/out/"
echo "    Zip:    dist/pikup-web-dreamhost.zip"
echo
echo "Upload the *contents* of apps/web/out/ into the DreamHost website directory"
echo "(e.g. /home/USER/yourdomain.com/), not the out folder itself."
echo "Then add this domain in Firebase Auth → Settings → Authorized domains."
echo "See docs/WEB_DEPLOY.md"
