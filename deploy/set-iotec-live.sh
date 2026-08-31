#!/usr/bin/env bash
# Write live IoTec keys onto the VPS API and restart shoppia-api.
# Secrets are never printed.
#
# Option A — keys already in apps/api/.env:
#   bash deploy/set-iotec-live.sh
#
# Option B — pass keys in the shell (they will not be echoed):
#   IOTEC_CLIENT_ID='...' \
#   IOTEC_CLIENT_SECRET='...' \
#   IOTEC_WALLET_ID='...' \
#   bash deploy/set-iotec-live.sh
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

if [[ -z "${IOTEC_CLIENT_ID:-}" && -f "$API_ENV_LOCAL" ]]; then
  IOTEC_CLIENT_ID="$(read_env "$API_ENV_LOCAL" IOTEC_CLIENT_ID)"
  IOTEC_CLIENT_SECRET="$(read_env "$API_ENV_LOCAL" IOTEC_CLIENT_SECRET)"
  IOTEC_WALLET_ID="$(read_env "$API_ENV_LOCAL" IOTEC_WALLET_ID)"
  IOTEC_AUTH_SCOPE="$(read_env "$API_ENV_LOCAL" IOTEC_AUTH_SCOPE)"
fi

if [[ -z "${IOTEC_CLIENT_ID:-}" || -z "${IOTEC_CLIENT_SECRET:-}" || -z "${IOTEC_WALLET_ID:-}" ]]; then
  echo "Missing live IoTec keys."
  echo "Put them in apps/api/.env (IOTEC_CLIENT_ID, IOTEC_CLIENT_SECRET, IOTEC_WALLET_ID)"
  echo "or export those three variables, then run this script again."
  exit 1
fi

echo "==> Writing live IoTec keys on $VPS_HOST (not printed)"
ssh "${SSH_OPTS[@]}" "$VPS_HOST" \
  IOTEC_CLIENT_ID="$IOTEC_CLIENT_ID" \
  IOTEC_CLIENT_SECRET="$IOTEC_CLIENT_SECRET" \
  IOTEC_WALLET_ID="$IOTEC_WALLET_ID" \
  IOTEC_AUTH_SCOPE="${IOTEC_AUTH_SCOPE:-}" \
  REMOTE_DIR="$REMOTE_DIR" \
  'python3 -' <<'PY'
import os
from pathlib import Path

env_path = Path(os.environ["REMOTE_DIR"]) / "apps/api/.env"
env_path.parent.mkdir(parents=True, exist_ok=True)
updates = {
    "IOTEC_MOCK": "0",
    "IOTEC_USE_SANDBOX": "false",
    "IOTEC_CLIENT_ID": os.environ["IOTEC_CLIENT_ID"],
    "IOTEC_CLIENT_SECRET": os.environ["IOTEC_CLIENT_SECRET"],
    "IOTEC_WALLET_ID": os.environ["IOTEC_WALLET_ID"],
    "IOTEC_AUTH_SCOPE": os.environ.get("IOTEC_AUTH_SCOPE", ""),
    "IOTEC_TEST_PHONE": "",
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

echo "==> Restarting shoppia-api"
ssh "${SSH_OPTS[@]}" "$VPS_HOST" "pm2 restart shoppia-api"

echo ""
echo "Live IoTec is enabled on the VPS."
echo "Checkout now sends a real Mobile Money PIN prompt to the customer's phone."
echo "Rebuild the web app (bash deploy/push.sh) so the site no longer shows sandbox copy."
