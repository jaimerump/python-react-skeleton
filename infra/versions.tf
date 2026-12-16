terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

# Default regional provider. Region comes from the per-environment tfvars so the
# whole stack moves with one knob.
provider "aws" {
  region = var.aws_region
}

# ACM certificates for CloudFront must live in us-east-1 regardless of where the
# rest of the stack runs. This aliased provider is the home for those edge-scoped
# lookups; pass it to the cloudfront module via its `providers` block.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}
