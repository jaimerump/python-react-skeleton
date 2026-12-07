#!/usr/bin/env bash
# Create a new Alembic migration with the next zero-padded sequential revision id
# (0001, 0002, ...). Reads the highest-numbered existing migration and increments it,
# so no database connection is needed (unlike --autogenerate).
#
# Usage: scripts/new_migration.sh "short message" [extra alembic args...]
#   e.g. scripts/new_migration.sh "add users table"
#        scripts/new_migration.sh "sync models" --autogenerate   # needs the DB up
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 \"migration message\" [extra alembic args...]" >&2
  exit 1
fi

message="$1"
shift

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"

# Highest existing NNNN prefix among numbered migrations (0 if none).
highest="$(find migrations/versions -maxdepth 1 -name '*.py' -exec basename {} \; \
  | grep -oE '^[0-9]+' | sort -n | tail -1 || true)"
next="$(printf '%04d' "$(( 10#${highest:-0} + 1 ))")"

exec uv run alembic revision --rev-id="$next" -m "$message" "$@"
