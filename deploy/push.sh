#!/usr/bin/env bash
# Full laptop → VPS deploy for Shoppia (API + static web), next to Medisasa.
# Usage:
#   bash deploy/push.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KEY="${SSH_KEY:-$HOME/.ssh/id_ed25519_medisasa}"
VPS_HOST="${VPS_HOST:-ubuntu@208.113.213.164}"
REMOTE_DIR="${REMOTE_DIR:-/var/www/shoppia}"
VPS_IP="${VPS_IP:-208.113.213.164}"
WEB_DOMAIN="${WEB_DOMAIN:-chinashopsourcing.shop}"
API_PUBLIC_URL="${API_PUBLIC_URL:-https://${WEB_DOMAIN}/shoppia-api}"
SSH_OPTS=(-i "$KEY" -o IdentitiesOnly=yes -o ConnectTimeout=20 -o BatchMode=yes)

WEB_ENV="$ROOT/apps/web/.env.local"
API_ENV_LOCAL="$ROOT/apps/api/.env"

if [[ ! -f "$KEY" ]]; then
  echo "Missing SSH key: $KEY"
  exit 1
fi
if [[ ! -f "$WEB_ENV" ]]; then
  echo "Missing $WEB_ENV"
  exit 1
fi

read_env() {
  local file="$1" key="$2"
  local line
  line="$(grep -E "^${key}=" "$file" | tail -1 || true)"
  printf '%s' "${line#*=}" | tr -d '"' | tr -d "'"
}

FIREBASE_API_KEY="$(read_env "$WEB_ENV" NEXT_PUBLIC_FIREBASE_API_KEY)"
FIREBASE_PROJECT_ID="$(read_env "$WEB_ENV" NEXT_PUBLIC_FIREBASE_PROJECT_ID)"
ADMIN_EMAILS="$(read_env "$WEB_ENV" NEXT_PUBLIC_ADMIN_EMAILS)"
IOTEC_CLIENT_ID=""
IOTEC_CLIENT_SECRET=""
IOTEC_WALLET_ID=""
IOTEC_TEST_PHONE=""
IOTEC_AUTH_SCOPE=""
SMTP_HOST=""
SMTP_PORT=""
SMTP_USER=""
SMTP_PASS=""
SMTP_FROM=""
if [[ -f "$API_ENV_LOCAL" ]]; then
  IOTEC_CLIENT_ID="$(read_env "$API_ENV_LOCAL" IOTEC_CLIENT_ID)"
  IOTEC_CLIENT_SECRET="$(read_env "$API_ENV_LOCAL" IOTEC_CLIENT_SECRET)"
  IOTEC_WALLET_ID="$(read_env "$API_ENV_LOCAL" IOTEC_WALLET_ID)"
  IOTEC_TEST_PHONE="$(read_env "$API_ENV_LOCAL" IOTEC_TEST_PHONE)"
  IOTEC_AUTH_SCOPE="$(read_env "$API_ENV_LOCAL" IOTEC_AUTH_SCOPE)"
  SMTP_HOST="$(read_env "$API_ENV_LOCAL" SMTP_HOST)"
  SMTP_PORT="$(read_env "$API_ENV_LOCAL" SMTP_PORT)"
  SMTP_USER="$(read_env "$API_ENV_LOCAL" SMTP_USER)"
  SMTP_PASS="$(read_env "$API_ENV_LOCAL" SMTP_PASS)"
  SMTP_FROM="$(read_env "$API_ENV_LOCAL" SMTP_FROM)"
fi

if [[ -z "$FIREBASE_API_KEY" || -z "$FIREBASE_PROJECT_ID" ]]; then
  echo "Firebase web keys missing in $WEB_ENV"
  exit 1
fi

B64_SMTP_PASS=""
B64_SMTP_FROM=""
if [[ -n "$SMTP_PASS" ]]; then
  B64_SMTP_PASS="$(printf '%s' "$SMTP_PASS" | base64 -w0)"
fi
if [[ -n "$SMTP_FROM" ]]; then
  B64_SMTP_FROM="$(printf '%s' "$SMTP_FROM" | base64 -w0)"
fi

export NEXT_PUBLIC_SITE_URL="${NEXT_PUBLIC_SITE_URL:-https://${WEB_DOMAIN}}"
export NEXT_PUBLIC_API_URL="$API_PUBLIC_URL"
export NEXT_PUBLIC_IOTEC_USE_SANDBOX=false
export NEXT_PUBLIC_IOTEC_TEST_PHONE=""

echo "==> Pointing web build at: $NEXT_PUBLIC_SITE_URL -> $API_PUBLIC_URL"

echo "==> Building static web"
ALLOW_LOCALHOST_API=0 "$ROOT/scripts/build_web.sh"

echo "==> Uploading source"
VPS_HOST="$VPS_HOST" REMOTE_DIR="$REMOTE_DIR" SSH_KEY="$KEY" bash "$ROOT/deploy/rsync-to-vps.sh"

echo "==> Uploading web export"
ssh "${SSH_OPTS[@]}" "$VPS_HOST" "mkdir -p '$REMOTE_DIR/apps/web/out'"
rsync -avz --delete \
  -e "ssh ${SSH_OPTS[*]}" \
  "$ROOT/apps/web/out/" "$VPS_HOST:$REMOTE_DIR/apps/web/out/"

echo "==> Writing API env on VPS (secrets not printed)"
ssh "${SSH_OPTS[@]}" "$VPS_HOST" \
  FIREBASE_API_KEY="$FIREBASE_API_KEY" \
  FIREBASE_PROJECT_ID="$FIREBASE_PROJECT_ID" \
  ADMIN_EMAILS="${ADMIN_EMAILS:-admin@pikup.com}" \
  IOTEC_CLIENT_ID="$IOTEC_CLIENT_ID" \
  IOTEC_CLIENT_SECRET="$IOTEC_CLIENT_SECRET" \
  IOTEC_WALLET_ID="$IOTEC_WALLET_ID" \
  IOTEC_TEST_PHONE="$IOTEC_TEST_PHONE" \
  IOTEC_AUTH_SCOPE="$IOTEC_AUTH_SCOPE" \
  SMTP_HOST="$SMTP_HOST" \
  SMTP_PORT="${SMTP_PORT:-587}" \
  SMTP_USER="$SMTP_USER" \
  B64_SMTP_PASS="$B64_SMTP_PASS" \
  B64_SMTP_FROM="$B64_SMTP_FROM" \
  REMOTE_DIR="$REMOTE_DIR" \
  'bash -s' <<'REMOTE'
set -euo pipefail
API_DIR="$REMOTE_DIR/apps/api"
mkdir -p "$API_DIR/data"
EXISTING="$API_DIR/.env"
keep() {
  local key="$1"
  if [[ -f "$EXISTING" ]]; then
    grep -E "^${key}=" "$EXISTING" | tail -1 | sed "s/^${key}=//" | tr -d '"' | tr -d "'" || true
  fi
  return 0
}
decode_b64() {
  local value="$1"
  if [[ -z "$value" ]]; then
    return
  fi
  printf '%s' "$value" | base64 -d
}
CID="${IOTEC_CLIENT_ID:-$(keep IOTEC_CLIENT_ID)}"
CSEC="${IOTEC_CLIENT_SECRET:-$(keep IOTEC_CLIENT_SECRET)}"
WID="${IOTEC_WALLET_ID:-$(keep IOTEC_WALLET_ID)}"
SCOPE="${IOTEC_AUTH_SCOPE:-$(keep IOTEC_AUTH_SCOPE)}"
TPHONE="${IOTEC_TEST_PHONE:-$(keep IOTEC_TEST_PHONE)}"
SHOST="${SMTP_HOST:-$(keep SMTP_HOST)}"
SPORT="${SMTP_PORT:-$(keep SMTP_PORT)}"
SUSER="${SMTP_USER:-$(keep SMTP_USER)}"
SPASS="$(decode_b64 "${B64_SMTP_PASS:-}")"
if [[ -z "$SPASS" ]]; then
  SPASS="$(keep SMTP_PASS)"
fi
SFROM="$(decode_b64 "${B64_SMTP_FROM:-}")"
if [[ -z "$SFROM" ]]; then
  SFROM="$(keep SMTP_FROM)"
fi
if [[ -z "$SFROM" ]]; then
  SFROM="China Shop Sourcing <noreply@chinashopsourcing.shop>"
fi
if [[ -n "$CID" && -n "$CSEC" && -n "$WID" ]]; then
  MOCK=0
else
  MOCK=1
fi
cat > "$API_DIR/.env" <<EOF
DATABASE_URL=sqlite:./data/pikup
FIREBASE_PROJECT_ID=${FIREBASE_PROJECT_ID}
FIREBASE_WEB_API_KEY=${FIREBASE_API_KEY}
ADMIN_EMAILS=${ADMIN_EMAILS}
IOTEC_MOCK=${MOCK}
IOTEC_USE_SANDBOX=false
IOTEC_CLIENT_ID=${CID}
IOTEC_CLIENT_SECRET=${CSEC}
IOTEC_WALLET_ID=${WID}
IOTEC_TEST_PHONE=${TPHONE}
IOTEC_AUTH_SCOPE=${SCOPE}
SMTP_HOST=${SHOST}
SMTP_PORT=${SPORT:-587}
SMTP_USER=${SUSER}
SMTP_PASS=${SPASS}
SMTP_FROM=${SFROM}
PORT=3005
HOST=127.0.0.1
EOF
REMOTE

echo "==> Deploying API + nginx on VPS"
ssh "${SSH_OPTS[@]}" "$VPS_HOST" \
  WEB_DOMAIN="$WEB_DOMAIN" VPS_IP="$VPS_IP" \
  "bash $REMOTE_DIR/deploy/deploy-api.sh"

echo "==> Reloading web files"
ssh "${SSH_OPTS[@]}" "$VPS_HOST" "bash $REMOTE_DIR/deploy/deploy-web.sh"

echo ""
echo "Shoppia is on the VPS next to Medisasa:"
echo "  Web:  https://${WEB_DOMAIN}/"
echo "  API:  https://${WEB_DOMAIN}/shoppia-api/health"
echo "  Medisasa stays at http://${VPS_IP}/"
echo ""
echo "To serve https://${WEB_DOMAIN} from this VPS, point its A record at ${VPS_IP}, then:"
echo "  ssh -i $KEY $VPS_HOST 'sudo certbot --nginx -d ${WEB_DOMAIN}'"
