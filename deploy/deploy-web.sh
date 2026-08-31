#!/usr/bin/env bash
# Deploy Shoppia static web on the VPS (nginx serves apps/web/out).
# Run ON the VPS after rsync of apps/web/out OR after a local build + rsync.
# Usage:
#   bash /var/www/shoppia/deploy/deploy-web.sh
set -euo pipefail

APP_ROOT="${APP_ROOT:-/var/www/shoppia}"
WEB_DIR="$APP_ROOT/apps/web"
OUT_DIR="$WEB_DIR/out"

if [[ ! -d "$WEB_DIR" ]]; then
  echo "Missing $WEB_DIR — rsync the repo first."
  exit 1
fi

if [[ ! -d "$OUT_DIR" ]]; then
  if [[ ! -f "$WEB_DIR/.env.local" && ! -f "$WEB_DIR/.env.production" ]]; then
    echo "Missing $OUT_DIR and no web env to build with."
    echo "Build on your laptop (deploy/push.sh) or write apps/web/.env.local first."
    exit 1
  fi
  echo "==> Building static export on the VPS"
  cd "$WEB_DIR"
  npm install
  NEXT_IGNORE_INCORRECT_LOCKFILE=1 npm run build
fi

if [[ ! -f "$OUT_DIR/index.html" ]]; then
  echo "Missing $OUT_DIR/index.html — web build failed."
  exit 1
fi

# Nginx vhost is written by deploy-api.sh; reload in case out/ just arrived.
if [[ -f /etc/nginx/sites-enabled/shoppia ]]; then
  sudo nginx -t
  sudo systemctl reload nginx
fi

echo ""
echo "Static site is at $OUT_DIR"
echo "  http://208.113.213.164:3004/"
echo "  http://shoppiaug.dreamhosters.com/   (after DNS A record → 208.113.213.164)"
