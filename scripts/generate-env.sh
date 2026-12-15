#!/usr/bin/env bash
# Create (or refresh) .env for local dev. If ~/.app/.env exists (one real secrets file
# shared across worktrees/instances), copy it; otherwise seed .env from .env.example.
# Idempotent: a cmp guard makes it a no-op when nothing changed, and it won't clobber a
# hand-edited .env with the example template.
#
# Usage: scripts/generate-env.sh
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"

shared="$HOME/.app/.env"

if [ -f "$shared" ]; then
  if [ -f .env ] && cmp -s "$shared" .env; then
    echo ".env already matches $shared"
  else
    cp "$shared" .env
    echo "Wrote .env from $shared"
  fi
elif [ -f .env ]; then
  echo ".env already exists (left as-is; no $shared to sync from)"
else
  cp .env.example .env
  echo "Wrote .env from .env.example — edit it to add any secrets"
fi
