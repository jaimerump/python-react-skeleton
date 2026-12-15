# Partial backend config for dev. The state key is the only per-env axis.
bucket         = "app-terraform-state"
key            = "dev/terraform.tfstate"
region         = "us-east-1"
dynamodb_table = "app-terraform-locks"
encrypt        = true
