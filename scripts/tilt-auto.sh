#!/usr/bin/env bash
# Launch Tilt on the first fully-free instance (dense packing, increment=1), so several
# stacks/branches/agents can run side by side without picking ports by hand. Ensures .env
# exists, prints the URLs, then binds the Tilt UI to the instance's computed port.
#
# Usage: scripts/tilt-auto.sh
set -euo pipefail

cd "$(dirname "$0")/.."
# shellcheck source=scripts/_ports.sh
source scripts/_ports.sh

command -v tilt >/dev/null || {
  echo "tilt not found — install from https://docs.tilt.dev/install.html" >&2
  exit 1
}

[ -f .env ] || scripts/generate-env.sh

port_in_use() { lsof -nP -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1; }

instance=""
for i in $(seq 1 99); do
  compute_ports "$i" 1
  if port_in_use "$DB_PORT" || port_in_use "$API_PORT" || port_in_use "$UI_PORT" \
     || port_in_use "$LOCALSTACK_PORT" || port_in_use "$TILT_PORT"; then
    continue
  fi
  instance="$i"
  break
done

if [ -z "$instance" ]; then
  echo "No free instance found in 1..99 — run scripts/tilt-cleanup-all.sh" >&2
  exit 1
fi

echo "Instance $instance:"
echo "  Tilt UI:  http://localhost:${TILT_PORT}"
echo "  API:      http://localhost:${API_PORT}"
echo "  UI:       http://localhost:${UI_PORT}"

exec tilt up --port "$TILT_PORT" -- --instance="$instance" --port-increment=1
