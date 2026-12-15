#!/usr/bin/env bash
# terraform plan for an environment. Run scripts/init.sh <env> first.
#
# Usage: scripts/plan.sh <env> [extra terraform args...]
set -euo pipefail

env="${1:?Usage: $0 <env> [args...]}"
shift || true
infra_dir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$infra_dir"

tfvars="environments/$env/terraform.tfvars"
[ -f "$tfvars" ] || { echo "No tfvars: $tfvars" >&2; exit 1; }

terraform plan -var-file="$tfvars" "$@"
