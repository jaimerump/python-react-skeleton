#!/usr/bin/env bash
# Rename the skeleton's generic project name "app" to your real project name, everywhere
# it denotes identity: the Python package, the APP_ env prefix, Docker images, the Compose
# project, the Postgres DB + SQS queue names, shared paths, and display titles. It does NOT
# touch look-alikes (the ASGI `app` variable, the /app container workdir, the appuser OS
# user, the React App component, or the frontend's own ui/src/app/ folder).
#
# Run this once, right after cloning the skeleton. See
# docs/processes/customizing-the-skeleton.md for the full inventory and post-rename steps.
#
# Usage: scripts/rename-project.sh <new_name> [--dry-run]
#   <new_name>   lowercase; must match ^[a-z][a-z0-9_]*$ (a valid Python identifier)
#   --dry-run    show every change without applying it
#   e.g. scripts/rename-project.sh acme
#        scripts/rename-project.sh acme --dry-run
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"

name=""
dry=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry=1 ;;
    -*) echo "Unknown option: $arg" >&2; exit 1 ;;
    *) if [ -z "$name" ]; then name="$arg"; else echo "Unexpected arg: $arg" >&2; exit 1; fi ;;
  esac
done

if [ -z "$name" ]; then
  echo "Usage: $0 <new_name> [--dry-run]" >&2
  exit 1
fi
if ! printf '%s' "$name" | grep -qE '^[a-z][a-z0-9_]*$'; then
  echo "Error: '$name' must match ^[a-z][a-z0-9_]*\$ (lowercase, start with a letter)." >&2
  exit 1
fi

NAME="$(printf '%s' "$name" | tr 'a-z' 'A-Z')"
Name="$(printf '%s' "$name" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')"

# Preconditions (skipped for --dry-run so you can preview any time).
if [ "$dry" -eq 0 ]; then
  if [ ! -d src/app ]; then
    echo "Error: src/app not found — already renamed?" >&2
    exit 1
  fi
  if [ -n "$(git status --porcelain)" ]; then
    echo "Error: working tree is dirty. Commit or stash first so the rename is reviewable." >&2
    exit 1
  fi
fi

# Move the package directory first, so the content rewrites below run over the new paths.
if [ "$dry" -eq 1 ]; then
  echo "git mv src/app src/$name"
else
  git mv src/app "src/$name"
fi

# Build the set of tracked text files to rewrite (skip the lockfiles, this script, binaries).
FILES=()
while IFS= read -r f; do
  case "$f" in
    uv.lock|ui/package-lock.json|scripts/rename-project.sh) continue ;;
  esac
  if grep -Iq . "$f" 2>/dev/null; then
    FILES+=("$f")
  fi
done < <(git ls-files)

# Apply one literal search -> replace across all files (or preview it under --dry-run).
replace() {
  local s="$1" r="$2"
  if [ "$dry" -eq 1 ]; then
    local hits
    hits="$(grep -rnIF -- "$s" "${FILES[@]}" 2>/dev/null || true)"
    if [ -n "$hits" ]; then
      echo "### '$s' -> '$r'"
      echo "$hits"
    fi
  else
    S="$s" R="$r" perl -i -pe 'BEGIN{$s=$ENV{S};$r=$ENV{R}} s/\Q$s\E/$r/g' "${FILES[@]}"
  fi
}

# --- Python package: app.<sub> is unambiguous (the ASGI `app` var has no .api/.lib/.worker) ---
replace "app.api"    "$name.api"
replace "app.lib"    "$name.lib"
replace "app.worker" "$name.worker"
replace "src/app"    "src/$name"
replace "app/api"    "$name/api"     # UI doc comments reference app/api/middleware/...
replace 'name = "app"' "name = \"$name\""
replace '["app"]'    "[\"$name\"]"   # mypy packages + import-linter root_packages

# --- Env-var prefix (distinctive; no false positives) ---
replace "APP_" "${NAME}_"

# --- Docker images / Compose project / queues (project-prefix patterns enumerated so
#     prose like "app-state" is never touched) ---
replace "app_api" "${name}_api"
replace "app_ui"  "${name}_ui"
replace "app-jobs"       "${name}-jobs"          # also covers app-jobs-dlq
replace "app-%d"         "${name}-%d"            # Tiltfile project_name
replace 'app-$instance'  "${name}-\$instance"    # tilt-cleanup.sh
replace "app-[0-9]"      "${name}-[0-9]"          # tilt-cleanup-all.sh grep
replace "app-<instance>" "${name}-<instance>"    # Tiltfile comment + ADR
replace "app-N"          "${name}-N"             # tilt-cleanup-all.sh comment

# --- Shared paths ---
replace "/.app"     "/.$name"        # ~/.app/.env and $HOME/.app/.env
replace "ngrok-app" "ngrok-$name"    # /tmp/ngrok-app.log

# --- Datastore / resources ---
replace "5432/app"       "5432/$name"       # database_url tail (not the /app workdir)
replace "POSTGRES_DB: app" "POSTGRES_DB: $name"

# --- Terraform (infra/): project identity in defaults, env configs, and state backend.
#     NOT the look-alikes: the `aws_secretsmanager_secret.app` resource label and the
#     lowercase "app"/"-app" descriptors in modules/kms + modules/vpc are left alone
#     (same reasoning as the ASGI `app` variable). ---
replace 'default     = "app"' "default     = \"$name\""  # project + github_repo defaults, infra/variables.tf
replace 'github_repo = "app"' "github_repo = \"$name\""  # infra/environments/*/terraform.tfvars
replace 'project = "app"'     "project = \"$name\""       # infra/README.md prose
replace "app-terraform-state" "$name-terraform-state"    # infra/environments/*/backend.hcl
replace "app-terraform-locks" "$name-terraform-locks"    # infra/environments/*/backend.hcl

# --- Display / branding ---
replace 'title="app API"'    "title=\"$Name API\""
replace "<title>app</title>" "<title>$Name</title>"
replace "app:theme"          "$name:theme"       # UI localStorage keys
replace "app:auth-token"     "$name:auth-token"

# README H1 (only the first line; leaves "# app-state" comments elsewhere alone).
if [ "$dry" -eq 1 ]; then
  grep -nF -- "# app" README.md | head -1 || true
else
  perl -i -pe 'if ($. == 1) { s/^\# app$/\# '"$name"'/ }' README.md
fi

echo
if [ "$dry" -eq 1 ]; then
  echo "Dry run complete — no changes written. Re-run without --dry-run to apply."
  exit 0
fi
echo "Done — renamed 'app' to '$name'."
echo "Next steps:"
echo "  1. Review the diff: git diff"
echo "  2. uv sync                      # regenerate uv.lock with the new package name"
echo "  3. mv ~/.app ~/.$name           # if you use the shared secrets dir"
echo "  4. scripts/tilt-cleanup.sh -v   # drop old-named volumes so the new DB name applies"
echo "  5. scripts/generate-env.sh && tilt up"
echo "Leftover generic tokens (should only be KEEP items — ASGI var, /app, appuser, ui/src/app):"
echo "  grep -rnI 'app' --exclude-dir=.git ."
