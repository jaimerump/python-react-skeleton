# Partial backend config for prod. The state key is the only per-env axis.
bucket         = "app-terraform-state"
key            = "prod/terraform.tfstate"
region         = "us-east-1"
dynamodb_table = "app-terraform-locks"
encrypt        = true
