#!/usr/bin/env bash
# terraform destroy for an environment. Destroying prod requires typing a
# confirmation phrase.
#
# Usage: scripts/destroy.sh <env> [extra terraform args...]
set -euo pipefail

env="${1:?Usage: $0 <env> [args...]}"
shift || true
infra_dir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$infra_dir"

tfvars="environments/$env/terraform.tfvars"
[ -f "$tfvars" ] || { echo "No tfvars: $tfvars" >&2; exit 1; }

if [ "$env" = "prod" ]; then
  phrase="destroy prod"
  echo "You are about to DESTROY PRODUCTION."
  read -r -p "Type '$phrase' to continue: " answer
  [ "$answer" = "$phrase" ] || { echo "Aborted." >&2; exit 1; }
fi

terraform destroy -var-file="$tfvars" "$@"
