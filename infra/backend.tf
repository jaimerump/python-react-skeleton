# Partial S3 backend: every value is supplied at init time from
# environments/<env>/backend.hcl, so one root config serves every environment and
# the only per-env axis is the state key.
#
#   terraform init -backend-config=environments/dev/backend.hcl
#
# scripts/init.sh does this for you (and bootstraps the state bucket + lock table).
terraform {
  backend "s3" {}
}
