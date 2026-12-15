#!/usr/bin/env bash
# terraform apply for an environment. Applying to prod requires typing a confirmation
# phrase (a human-in-the-loop guard on top of Terraform's own approval).
#
# Usage: scripts/apply.sh <env> [extra terraform args...]
set -euo pipefail

env="${1:?Usage: $0 <env> [args...]}"
shift || true
infra_dir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$infra_dir"

tfvars="environments/$env/terraform.tfvars"
[ -f "$tfvars" ] || { echo "No tfvars: $tfvars" >&2; exit 1; }

if [ "$env" = "prod" ]; then
  phrase="apply to prod"
  echo "You are about to APPLY to PRODUCTION."
  read -r -p "Type '$phrase' to continue: " answer
  [ "$answer" = "$phrase" ] || { echo "Aborted." >&2; exit 1; }
fi

terraform apply -var-file="$tfvars" "$@"
