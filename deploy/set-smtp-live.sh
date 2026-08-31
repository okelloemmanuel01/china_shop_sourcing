#!/usr/bin/env bash
# Write Brevo SMTP settings onto the VPS API and restart shoppia-api.
# Secrets are never printed.
#
# Option A — keys already in apps/api/.env:
#   bash deploy/set-smtp-live.sh
#
# Option B — pass keys in the shell (they will not be echoed):
#   SMTP_HOST='smtp-relay.brevo.com' \
#   SMTP_USER='...' \
#   SMTP_PASS='...' \
#   bash deploy/set-smtp-live.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KEY="${SSH_KEY:-$HOME/.ssh/id_ed25519_medisasa}"
VPS_HOST="${VPS_HOST:-ubuntu@208.113.213.164}"
REMOTE_DIR="${REMOTE_DIR:-/var/www/shoppia}"
SSH_OPTS=(-i "$KEY" -o IdentitiesOnly=yes -o ConnectTimeout=20 -o BatchMode=yes)
API_ENV_LOCAL="$ROOT/apps/api/.env"

read_env() {
  local file="$1" key="$2"
  local line
  line="$(grep -E "^${key}=" "$file" | tail -1 || true)"
  printf '%s' "${line#*=}" | tr -d '"' | tr -d "'"
}

if [[ ! -f "$KEY" ]]; then
  echo "Missing SSH key: $KEY"
  exit 1
fi

if [[ -z "${SMTP_HOST:-}" && -f "$API_ENV_LOCAL" ]]; then
  SMTP_HOST="$(read_env "$API_ENV_LOCAL" SMTP_HOST)"
  SMTP_PORT="$(read_env "$API_ENV_LOCAL" SMTP_PORT)"
  SMTP_USER="$(read_env "$API_ENV_LOCAL" SMTP_USER)"
  SMTP_PASS="$(read_env "$API_ENV_LOCAL" SMTP_PASS)"
  SMTP_FROM="$(read_env "$API_ENV_LOCAL" SMTP_FROM)"
fi

SMTP_HOST="${SMTP_HOST:-smtp-relay.brevo.com}"
SMTP_PORT="${SMTP_PORT:-587}"
SMTP_FROM="${SMTP_FROM:-China Shop Sourcing <noreply@chinashopsourcing.shop>}"

if [[ -z "${SMTP_USER:-}" || -z "${SMTP_PASS:-}" ]]; then
  echo "Missing Brevo SMTP credentials."
  echo "Put SMTP_USER and SMTP_PASS in apps/api/.env, then run this script again."
  exit 1
fi

echo "==> Writing SMTP settings on $VPS_HOST (not printed)"
B64_PASS="$(printf '%s' "$SMTP_PASS" | base64 -w0)"
B64_FROM="$(printf '%s' "$SMTP_FROM" | base64 -w0)"
ssh "${SSH_OPTS[@]}" "$VPS_HOST" \
  SMTP_HOST="$SMTP_HOST" \
  SMTP_PORT="$SMTP_PORT" \
  SMTP_USER="$SMTP_USER" \
  B64_PASS="$B64_PASS" \
  B64_FROM="$B64_FROM" \
  REMOTE_DIR="$REMOTE_DIR" \
  'python3 -' <<'PY'
import base64
import os
from pathlib import Path

env_path = Path(os.environ["REMOTE_DIR"]) / "apps/api/.env"
env_path.parent.mkdir(parents=True, exist_ok=True)
updates = {
    "SMTP_HOST": os.environ["SMTP_HOST"],
    "SMTP_PORT": os.environ["SMTP_PORT"],
    "SMTP_USER": os.environ["SMTP_USER"],
    "SMTP_PASS": base64.b64decode(os.environ["B64_PASS"]).decode(),
    "SMTP_FROM": base64.b64decode(os.environ["B64_FROM"]).decode(),
}
existing = env_path.read_text() if env_path.exists() else ""
keys_seen = set()
lines = []
for raw in existing.splitlines():
    if "=" not in raw or raw.lstrip().startswith("#"):
        lines.append(raw)
        continue
    key, _, _ = raw.partition("=")
    if key in updates:
        lines.append(f"{key}={updates[key]}")
        keys_seen.add(key)
    else:
        lines.append(raw)
for key, value in updates.items():
    if key not in keys_seen:
        lines.append(f"{key}={value}")
env_path.write_text("\n".join(lines) + "\n")
print("Updated", env_path)
PY

echo "==> Verifying SMTP from VPS (Brevo must allow this server IP)"
ssh "${SSH_OPTS[@]}" "$VPS_HOST" "cd '$REMOTE_DIR/apps/api' && node -" <<'NODE'
require("dotenv").config();
const nodemailer = require("nodemailer");

const host = process.env.SMTP_HOST;
const port = Number(process.env.SMTP_PORT || 587);
const user = process.env.SMTP_USER;
const pass = process.env.SMTP_PASS;

if (!host || !user || !pass) {
  console.error("SMTP vars missing after write");
  process.exit(1);
}

const transport = nodemailer.createTransport({
  host,
  port,
  secure: false,
  auth: { user, pass },
});

transport
  .verify()
  .then(() => {
    console.log("SMTP OK — Brevo accepted connection from VPS");
  })
  .catch((err) => {
    console.error("SMTP verify failed:", err.message || err);
    process.exit(1);
  });
NODE

echo "==> Restarting shoppia-api"
ssh "${SSH_OPTS[@]}" "$VPS_HOST" "pm2 restart shoppia-api"

echo ""
echo "Withdrawal OTP emails are enabled on the VPS."
echo "Test in the app: Seller → Wallet → request a withdrawal code."
