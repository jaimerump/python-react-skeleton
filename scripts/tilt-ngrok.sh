#!/usr/bin/env bash
# Run the Tilt stack AND expose the frontend over an ngrok tunnel — for testing OAuth
# redirect flows against real provider apps from your local machine.
#
# ngrok wraps the UI (instance 1 → http://localhost:5173 by default). Set NGROK_DOMAIN to a
# reserved ngrok domain so your OAuth redirect URI stays stable across runs; without it ngrok
# assigns a random URL. NGROK_DOMAIN is read from the shell environment first, then from .env
# (a shell/inline value wins).
#
# Usage:
#   NGROK_DOMAIN=your-name.ngrok-free.dev scripts/tilt-ngrok.sh
#   scripts/tilt-ngrok.sh                                  # random ngrok URL
#   INSTANCE=2 NGROK_DOMAIN=... scripts/tilt-ngrok.sh      # a second stack (UI :5273)
#
# Ctrl-C detaches Tilt and stops ngrok; run scripts/tilt-cleanup.sh to tear down containers.
set -euo pipefail

cd "$(dirname "$0")/.."
# shellcheck source=scripts/_ports.sh
source scripts/_ports.sh

command -v tilt >/dev/null || {
  echo "tilt not found — install from https://docs.tilt.dev/install.html" >&2
  exit 1
}
command -v ngrok >/dev/null || {
  echo "ngrok not found — install from https://ngrok.com/download" >&2
  exit 1
}

[ -f .env ] || scripts/generate-env.sh

INSTANCE="${INSTANCE:-1}"
INCREMENT="${TILT_PORT_INCREMENT:-1}"
compute_ports "$INSTANCE" "$INCREMENT"
export INSTANCE
export TILT_PORT_INCREMENT="$INCREMENT"

# Fall back to NGROK_DOMAIN from .env when it isn't already set in the shell (inline/exported
# wins). .env is KEY=VALUE, so extract just this one line rather than sourcing the whole file.
if [[ -z "${NGROK_DOMAIN:-}" && -f .env ]]; then
  NGROK_DOMAIN="$(sed -n 's/^[[:space:]]*NGROK_DOMAIN[[:space:]]*=[[:space:]]*//p' .env | tail -n1 | tr -d "\"'")"
fi

ngrok_args=(http "$UI_PORT" --log=stdout)
if [[ -n "${NGROK_DOMAIN:-}" ]]; then
  ngrok_args+=(--domain="$NGROK_DOMAIN")
  echo "Tunneling https://${NGROK_DOMAIN}  →  http://localhost:${UI_PORT} (UI)"
else
  echo "NGROK_DOMAIN unset → ngrok will assign a random URL (your OAuth redirect URI won't be stable)." >&2
fi

# Start ngrok in the background and make sure it's stopped when this script exits.
ngrok "${ngrok_args[@]}" >/tmp/ngrok-app.log 2>&1 &
NGROK_PID=$!
cleanup() { kill "$NGROK_PID" 2>/dev/null || true; }
trap cleanup EXIT INT TERM

echo "ngrok inspector:  http://localhost:4040   (logs: /tmp/ngrok-app.log)"
echo "Tilt UI:          http://localhost:${TILT_PORT}"
echo "App (local):      http://localhost:${UI_PORT}"

# Foreground the stack; on exit the trap stops ngrok.
tilt up --port "$TILT_PORT"
