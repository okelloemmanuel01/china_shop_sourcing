#!/usr/bin/env bash
# Verify IoTec OAuth credentials from .env.sandbox (does not print secrets).
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="${ENV_FILE:-$ROOT_DIR/.env.sandbox}"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Missing $ENV_FILE"
  exit 1
fi

set -a
# shellcheck disable=SC1090
source <(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' "$ENV_FILE" | sed 's/\r$//')
set +a

CID="${IOTEC_CLIENT_ID:-}"
SEC="${IOTEC_CLIENT_SECRET:-}"
SCOPE="${IOTEC_AUTH_SCOPE:-payments}"

if [[ -z "$CID" || -z "$SEC" ]]; then
  echo "IOTEC_CLIENT_ID / IOTEC_CLIENT_SECRET missing in $ENV_FILE"
  exit 1
fi

echo "Client ID: ${CID:0:8}…${CID: -4} (len=${#CID})"
echo "Secret:    len=${#SEC} (value hidden)"
echo "Scope:     $SCOPE"
echo

post_token() {
  local extra="$1"
  curl -sS -w '\nHTTP:%{http_code}\n' -X POST 'https://id.iotec.io/connect/token' \
    -H 'Content-Type: application/x-www-form-urlencoded' \
    --data-urlencode "client_id=$CID" \
    --data-urlencode "client_secret=$SEC" \
    --data-urlencode 'grant_type=client_credentials' \
    $extra
}

echo "==> Without scope"
post_token '' | python3 -c 'import sys,re,json
t=sys.stdin.read().rsplit("\nHTTP:",1)
body,code=t[0],t[1].strip() if len(t)>1 else "?"
try:
 d=json.loads(body); d.pop("access_token",None); print("HTTP",code,json.dumps(d))
except Exception:
 print("HTTP",code,body[:200])
'

echo
echo "==> With scope=$SCOPE"
post_token "--data-urlencode scope=$SCOPE" | python3 -c 'import sys,json
t=sys.stdin.read().rsplit("\nHTTP:",1)
body,code=t[0],t[1].strip() if len(t)>1 else "?"
try:
 d=json.loads(body)
 ok="access_token" in d
 d.pop("access_token",None)
 print("HTTP",code,"OK" if ok else json.dumps(d))
except Exception:
 print("HTTP",code,body[:200])
'

echo
echo "If both fail with unauthorized_client: IoTec recognizes the client_id"
echo "but rejects the secret. Re-copy Client Secret from the ioTec welcome"
echo "email / dashboard (not Wallet ID), then rebuild the APK."
