#!/usr/bin/env bash
# Shoppia API deploy — run ON the VPS after rsync (does not touch Medisasa PM2).
# Usage:
#   bash /var/www/shoppia/deploy/deploy-api.sh
set -euo pipefail

APP_ROOT="${APP_ROOT:-/var/www/shoppia}"
API_DIR="$APP_ROOT/apps/api"
PORT="${PORT:-3005}"
VPS_IP="${VPS_IP:-208.113.213.164}"

if [[ ! -d "$API_DIR" ]]; then
  echo "Missing $API_DIR — rsync the repo first (bash deploy/rsync-to-vps.sh)."
  exit 1
fi

if [[ ! -f "$API_DIR/.env" ]]; then
  echo "Missing $API_DIR/.env — run deploy/push.sh from your laptop so env is written."
  exit 1
fi

echo "==> Installing API dependencies"
cd "$API_DIR"
npm install

echo "==> Building Express API"
npm run build

echo "==> Ensuring data dir (JSON store)"
mkdir -p "$API_DIR/data"

echo "==> Starting with PM2"
pm2 delete shoppia-api 2>/dev/null || true
pm2 start dist/index.js --name shoppia-api --cwd "$API_DIR"
pm2 save
sudo env PATH="$PATH" pm2 startup systemd -u ubuntu --hp /home/ubuntu | tail -n 1 | bash || true

echo "==> Writing Nginx snippet (API under /shoppia-api/ on the existing :80 site)"
sudo tee /etc/nginx/snippets/shoppia-locations.conf >/dev/null <<NGINX
  location /shoppia-api/ {
    proxy_pass http://127.0.0.1:${PORT}/;
    proxy_http_version 1.1;
    proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto \$scheme;
    proxy_read_timeout 120;
  }
NGINX

sudo python3 - <<'PY'
from pathlib import Path
include_line = "  include /etc/nginx/snippets/shoppia-locations.conf;\n"
candidates = [
    Path("/etc/nginx/sites-available/medisasa"),
    Path("/etc/nginx/sites-enabled/medisasa"),
]
seen = set()
for path in candidates:
    try:
        real = path.resolve()
    except OSError:
        continue
    if real in seen or not path.is_file():
        continue
    seen.add(real)
    text = path.read_text()
    if "shoppia-locations.conf" in text:
        print(f"already wired: {path}")
        continue
    idx = text.rfind("}")
    if idx == -1:
        print(f"skip (no server close): {path}")
        continue
    path.write_text(text[:idx] + include_line + text[idx:])
    print(f"patched: {path}")
PY

echo "==> Writing dedicated Shoppia vhost (HTTPS + :3004, leaves Medisasa as :80 default)"
WEB_ROOT="${WEB_ROOT:-$APP_ROOT/apps/web/out}"
SHOPPIA_NGINX="$APP_ROOT/deploy/nginx-shoppia.conf"
if [[ -f "$SHOPPIA_NGINX" ]]; then
  sudo cp "$SHOPPIA_NGINX" /etc/nginx/sites-available/shoppia
else
  echo "Missing $SHOPPIA_NGINX"
  exit 1
fi

sudo ln -sf /etc/nginx/sites-available/shoppia /etc/nginx/sites-enabled/shoppia
sudo nginx -t
sudo systemctl reload nginx

sudo ufw allow 80/tcp || true
sudo ufw allow 443/tcp || true
sudo ufw allow 3004/tcp || true
sudo ufw allow 3005/tcp || true

echo ""
echo "API should respond at:"
echo "  http://${VPS_IP}/shoppia-api/health"
echo "  http://${VPS_IP}:3004/shoppia-api/health"
if [[ -n "${WEB_DOMAIN:-}" || -n "${API_SERVER_NAME:-}" ]]; then
  echo "  https://chinashopsourcing.shop/shoppia-api/health"
fi
echo ""
echo "PM2: pm2 status && pm2 logs shoppia-api"
echo "Medisasa is unchanged: http://${VPS_IP}/"
