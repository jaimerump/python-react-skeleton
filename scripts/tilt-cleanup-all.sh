#!/usr/bin/env bash
# Tear down every instance across both increment regimes (1..99 dense, 2..5 sparse).
# Safer than the single-instance script: it only kills leftover processes whose name
# matches an allowlist, so it won't kill an unrelated app that happens to share a port.
#
# Usage: scripts/tilt-cleanup-all.sh [--dry-run] [-v]
#   --dry-run  print every action without executing it
#   -v         also drop each project's named volumes
set -euo pipefail

cd "$(dirname "$0")/.."
# shellcheck source=scripts/_ports.sh
source scripts/_ports.sh

dry_run=0
volumes=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry_run=1; shift ;;
    -v) volumes="-v"; shift ;;
    *) echo "Usage: $0 [--dry-run] [-v]" >&2; exit 1 ;;
  esac
done

run() { if [ "$dry_run" -eq 1 ]; then echo "[dry-run] $*"; else "$@"; fi; }

ALLOW='tilt|docker|node|python|uvicorn|postgres|localstack|vite|npm'

# 1. Stop every app-N docker compose project.
projects="$(docker ps -a --format '{{.Label "com.docker.compose.project"}}' 2>/dev/null \
  | sort -u | grep -E '^app-[0-9]+$' || true)"
for project in $projects; do
  run docker compose -p "$project" -f docker-compose.yml -f docker-compose.localstack.yml \
    down $volumes --remove-orphans
done

# 2. Kill leftover host processes on any instance's ports (allowlist-filtered, deduped).
seen=" "
kill_port() {
  local p="$1"
  case "$seen" in *" $p "*) return ;; esac
  seen="$seen$p "
  local pids; pids="$(lsof -nP -tiTCP:"$p" -sTCP:LISTEN 2>/dev/null || true)"
  for pid in $pids; do
    local name; name="$(ps -p "$pid" -o comm= 2>/dev/null || true)"
    if printf '%s' "$name" | grep -qiE "$ALLOW"; then
      run kill "$pid"
    else
      echo "Skipping PID $pid ($name) on port $p — not in allowlist"
    fi
  done
}

for i in $(seq 1 99); do
  compute_ports "$i" 1
  for p in "$DB_PORT" "$API_PORT" "$UI_PORT" "$LOCALSTACK_PORT" "$TILT_PORT"; do kill_port "$p"; done
done
for i in $(seq 2 5); do
  compute_ports "$i" 100
  for p in "$DB_PORT" "$API_PORT" "$UI_PORT" "$LOCALSTACK_PORT" "$TILT_PORT"; do kill_port "$p"; done
done

echo "Done."
