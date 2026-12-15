data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

# Auto-generate an RDS master password when none is supplied, so a fresh env needs
# no manual secret before the first apply. The result is folded into the connection
# string stored in Secrets Manager -- it is never a standalone secret.
resource "random_password" "db" {
  count   = var.database_password == null ? 1 : 0
  length  = 32
  special = false
}

locals {
  # Deterministic naming: every resource name computes from this prefix, which is
  # what lets CI hardcode resource ids instead of syncing them as secrets.
  name_prefix = "${var.project}-${var.environment}"

  # One switch hardens prod: multi-AZ, deletion protection, retention, per-AZ NAT,
  # flow logs, and alarms all hang off this single boolean.
  is_production = var.environment == "prod"

  # Load-bearing tags: the CI deploy role's IAM conditions key on Project/Environment.
  tags = {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "terraform"
  }

  azs = slice(data.aws_availability_zones.available.names, 0, var.az_count)

  # /20 public + /20 private subnet per AZ, carved from the VPC CIDR. Public subnets
  # take the low indices, private subnets start at index 8 to leave head-room.
  public_subnet_cidrs  = [for i in range(var.az_count) : cidrsubnet(var.vpc_cidr, 4, i)]
  private_subnet_cidrs = [for i in range(var.az_count) : cidrsubnet(var.vpc_cidr, 4, i + 8)]

  database_password = coalesce(var.database_password, try(random_password.db[0].result, null))
}
