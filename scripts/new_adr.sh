#!/usr/bin/env bash
# Create a new Architecture Decision Record from the template with the next
# zero-padded number. Reads the highest existing number in docs/decisions/ and
# increments it.
#
# Usage: scripts/new_adr.sh "<short title or slug>"
#   e.g. scripts/new_adr.sh "worker autoscaling"
#        -> docs/decisions/0001-worker-autoscaling.md
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 \"<short title or slug>\"" >&2
  exit 1
fi

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"

dir="docs/decisions"
template="$dir/_template.md"

# Slugify: lowercase, non-alphanumerics -> hyphens, trim leading/trailing hyphens.
slug="$(printf '%s' "$*" | tr '[:upper:]' '[:lower:]' \
  | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//')"
if [ -z "$slug" ]; then
  echo "Error: could not derive a slug from: $*" >&2
  exit 1
fi

# Highest existing NNNN prefix (0 if none); only files that start with a digit.
highest="$(find "$dir" -maxdepth 1 -name '[0-9]*.md' -exec basename {} \; \
  | grep -oE '^[0-9]+' | sort -n | tail -1 || true)"
next="$(printf '%04d' "$(( 10#${highest:-0} + 1 ))")"

target="$dir/$next-$slug.md"
if [ -e "$target" ]; then
  echo "Error: $target already exists" >&2
  exit 1
fi

cp "$template" "$target"
echo "Created $target"
