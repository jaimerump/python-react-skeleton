#!/usr/bin/env bash
# Verify that customer-facing docs are safe to publish.
#
# Customers are served ONLY docs/customer/, so every doc there must be
# self-contained and free of internal implementation details. This catches the
# *mechanical* violations — escaping links and repo-internal tokens. It cannot
# judge prose: whether something is a public algorithm vs an implementation
# detail is still a human-review item (see
# docs/processes/customer-facing-documentation.md).
#
# Usage: scripts/check-customer-docs.sh
#   Exits 0 if clean, 1 if any violation is found.
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"

dir="docs/customer"
if [ ! -d "$dir" ]; then
  echo "No $dir/ directory — nothing to check."
  exit 0
fi

fail=0
report() { # <label> <grep-output>
  if [ -n "$2" ]; then
    echo "✗ $1:" >&2
    echo "$2" | sed 's/^/    /' >&2
    fail=1
  fi
}

# Links that escape the directory: parent traversal (](../) or an absolute local
# path (](/foo). Protocol-relative (](//) and external URLs (](http...) are fine.
escaping="$(grep -rInE --include='*.md' '\]\((\.\./|/[^/])' "$dir" || true)"
report "Links that escape docs/customer/ (self-containment)" "$escaping"

# Repo-internal tokens that leak implementation details.
internal="$(grep -rInE --include='*.md' \
  '(src/|ui/|scripts/|migrations/|docs/(architecture|decisions|processes|postmortems)|Tiltfile|docker-compose|pyproject\.toml|\.env|APP_|app\.(api|lib|worker))' \
  "$dir" || true)"
report "Internal implementation references (no internals in customer docs)" "$internal"

if [ "$fail" -ne 0 ]; then
  echo "" >&2
  echo "Customer docs must be self-contained and free of internal details." >&2
  echo "See docs/processes/customer-facing-documentation.md" >&2
  exit 1
fi

echo "✓ docs/customer/ is clean."
