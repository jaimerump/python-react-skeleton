#!/usr/bin/env bash
# One-time (per account) bootstrap of the remote-state backend, then `terraform init`
# for the given environment. Safe to re-run: the bucket + lock table creation is
# guarded, and init just re-points at the same backend.
#
# Usage: scripts/init.sh <env>     # env is a dir under environments/
set -euo pipefail

env="${1:?Usage: $0 <env>}"
infra_dir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$infra_dir"

backend="environments/$env/backend.hcl"
[ -f "$backend" ] || { echo "No backend config: $backend" >&2; exit 1; }

# Pull the backend values from the hcl (single source of truth).
val() { grep -E "^$1[[:space:]]*=" "$backend" | head -1 | sed -E 's/.*=[[:space:]]*"?([^"]*)"?[[:space:]]*$/\1/'; }
bucket="$(val bucket)"
region="$(val region)"
lock_table="$(val dynamodb_table)"

echo "Bootstrapping state backend: bucket=$bucket table=$lock_table region=$region"

if aws s3api head-bucket --bucket "$bucket" 2>/dev/null; then
  echo "State bucket already exists."
else
  echo "Creating state bucket..."
  if [ "$region" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "$bucket" --region "$region"
  else
    aws s3api create-bucket --bucket "$bucket" --region "$region" \
      --create-bucket-configuration "LocationConstraint=$region"
  fi
  aws s3api put-bucket-versioning --bucket "$bucket" \
    --versioning-configuration Status=Enabled
  aws s3api put-bucket-encryption --bucket "$bucket" \
    --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
  aws s3api put-public-access-block --bucket "$bucket" \
    --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
fi

if aws dynamodb describe-table --table-name "$lock_table" --region "$region" >/dev/null 2>&1; then
  echo "Lock table already exists."
else
  echo "Creating lock table..."
  aws dynamodb create-table --table-name "$lock_table" --region "$region" \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST
  aws dynamodb wait table-exists --table-name "$lock_table" --region "$region"
fi

echo "terraform init for env=$env"
terraform init -backend-config="$backend" -reconfigure
