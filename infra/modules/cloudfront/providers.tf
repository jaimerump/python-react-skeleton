terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      # CloudFront is global, but ACM certs for it must resolve in us-east-1. The
      # root passes its us_east_1-aliased provider in here.
      configuration_aliases = [aws.us_east_1]
    }
  }
}
