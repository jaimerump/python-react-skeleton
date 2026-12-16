variable "name_prefix" {
  type = string
}

variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "github_org" {
  type = string
}

variable "github_repo" {
  type = string
}

variable "create_oidc_provider" {
  description = "Create the account-wide OIDC provider (true for the FIRST env only)."
  type        = bool
}

variable "aws_account_id" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "ecr_repository_arn" {
  type = string
}

variable "frontend_bucket_arn" {
  type = string
}

variable "state_bucket" {
  type = string
}

variable "state_lock_table" {
  type = string
}
