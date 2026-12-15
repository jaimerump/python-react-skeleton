#!/usr/bin/env bash
# Tear down one instance. Stops Docker first (by project name, while it's responsive),
# then kills any host process still holding that instance's ports. -v also drops the
# instance's named volumes (postgres data + ui node_modules).
#
# Usage: scripts/tilt-cleanup.sh [-v] [instance]
#   e.g. scripts/tilt-cleanup.sh          # tear down instance 1
#        scripts/tilt-cleanup.sh -v 2     # tear down instance 2 and delete its volumes
set -euo pipefail

cd "$(dirname "$0")/.."
# shellcheck source=scripts/_ports.sh
source scripts/_ports.sh

volumes=""
instance=""
while [ $# -gt 0 ]; do
  case "$1" in
    -v) volumes="-v"; shift ;;
    *) instance="$1"; shift ;;
  esac
done
instance="${instance:-1}"

project="app-$instance"
echo "Stopping Docker project $project ..."
docker compose -p "$project" -f docker-compose.yml -f docker-compose.localstack.yml \
  down $volumes --remove-orphans || true

# Kill any leftover host process still listening on this instance's ports. Compute for
# both increment regimes (identical for instance 1); the second pass is a no-op then.
for inc in 100 1; do
  compute_ports "$instance" "$inc"
  for p in "$DB_PORT" "$API_PORT" "$UI_PORT" "$LOCALSTACK_PORT" "$TILT_PORT"; do
    pids="$(lsof -nP -tiTCP:"$p" -sTCP:LISTEN 2>/dev/null || true)"
    if [ -n "$pids" ]; then
      echo "Killing leftover PIDs on port $p: $pids"
      kill $pids 2>/dev/null || true
    fi
  done
done

echo "Instance $instance cleaned up."
