#!/usr/bin/env bash
# Run FROM your laptop — rsync Shoppia next to Medisasa on the DreamHost VPS.
# Usage:
#   bash deploy/rsync-to-vps.sh
#   VPS_HOST=ubuntu@208.113.213.164 bash deploy/rsync-to-vps.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KEY="${SSH_KEY:-$HOME/.ssh/id_ed25519_medisasa}"
VPS_HOST="${VPS_HOST:-ubuntu@208.113.213.164}"
REMOTE_DIR="${REMOTE_DIR:-/var/www/shoppia}"
SSH_OPTS=(-i "$KEY" -o IdentitiesOnly=yes -o ConnectTimeout=20 -o BatchMode=yes)

echo "==> Ensuring $VPS_HOST:$REMOTE_DIR exists"
ssh "${SSH_OPTS[@]}" "$VPS_HOST" "sudo mkdir -p '$REMOTE_DIR' && sudo chown -R ubuntu:ubuntu '$REMOTE_DIR'"

echo "==> Syncing $ROOT -> $VPS_HOST:$REMOTE_DIR"
rsync -avz --delete \
  -e "ssh ${SSH_OPTS[*]}" \
  --exclude node_modules \
  --exclude .git \
  --exclude build \
  --exclude '**/build' \
  --exclude 'apps/api/dist' \
  --exclude 'apps/api/data' \
  --exclude 'apps/web/.next' \
  --exclude 'apps/web/out' \
  --exclude 'apps/mobile' \
  --exclude 'dist' \
  --exclude 'functions' \
  --exclude '**/.env' \
  --exclude '**/.env.local' \
  --exclude '**/.env.sandbox' \
  "$ROOT/" "$VPS_HOST:$REMOTE_DIR/"

echo "Done. Next: bash deploy/push.sh   (or SSH in and run deploy-api.sh + deploy-web.sh)"
