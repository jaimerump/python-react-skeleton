# ---------------------------------------------------------------------------
# Identity + region
# ---------------------------------------------------------------------------

variable "project" {
  description = "Project name; the stem of every resource name (project-env-role)."
  type        = string
  default     = "app"
}

variable "environment" {
  description = "Deployment environment. Drives is_production hardening + the state key."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be one of: dev, prod."
  }
}

variable "aws_region" {
  description = "AWS region for the regional stack. Matches the app's APP_AWS_REGION default."
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC. Subnets are carved from this."
  type        = string
  default     = "10.0.0.0/16"
}

# ---------------------------------------------------------------------------
# GitHub OIDC (CI deploy role)
# ---------------------------------------------------------------------------

variable "github_org" {
  description = "GitHub org/owner that hosts the repo (OIDC trust subject)."
  type        = string
  default     = "your-org"
}

variable "github_repo" {
  description = "GitHub repository name (OIDC trust subject: repo:<org>/<repo>:*)."
  type        = string
  default     = "app"
}

# ---------------------------------------------------------------------------
# Feature flags (count-gated modules) — one tfvars line turns a capability on/off
# ---------------------------------------------------------------------------

variable "enable_waf" {
  description = "Attach a WAFv2 REGIONAL web ACL to the ALB."
  type        = bool
  default     = false
}

variable "enable_cloudfront" {
  description = "Stand up the CloudFront edge distribution."
  type        = bool
  default     = true
}

variable "enable_worker" {
  description = "Run the SQS-consumer worker service."
  type        = bool
  default     = true
}

variable "enable_worker_autoscaling" {
  description = "Scale the worker on SQS backlog (requires enable_worker)."
  type        = bool
  default     = false
}

variable "enable_github_oidc" {
  description = "Create the GitHub OIDC CI deploy role for this environment."
  type        = bool
  default     = true
}

variable "create_github_oidc_provider" {
  description = "Create the account-wide OIDC provider (true for the FIRST env only; later envs look it up)."
  type        = bool
  default     = false
}

variable "enable_alarm_sns_topic" {
  description = "Create an SNS topic + CloudWatch alarms (defaults on in prod via is_production)."
  type        = bool
  default     = false
}

# ---------------------------------------------------------------------------
# Sizing / HA knobs (cost in dev, resilience in prod)
# ---------------------------------------------------------------------------

variable "az_count" {
  description = "Number of availability zones to span (2 in dev, 3 in prod)."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count must be 2 or 3."
  }
}

variable "rds_instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t3.small"
}

variable "rds_allocated_storage" {
  description = "RDS allocated storage, in GB."
  type        = number
  default     = 20
}

variable "api_cpu" {
  description = "Fargate CPU units for the API task (256 = 0.25 vCPU)."
  type        = number
  default     = 256
}

variable "api_memory" {
  description = "Fargate memory (MiB) for the API task."
  type        = number
  default     = 512
}

variable "api_desired_count" {
  description = "Desired API task count at deploy time (autoscaling takes over after)."
  type        = number
  default     = 1
}

variable "api_min_count" {
  description = "Autoscaling floor for the API service."
  type        = number
  default     = 1
}

variable "api_max_count" {
  description = "Autoscaling ceiling for the API service."
  type        = number
  default     = 2
}

variable "worker_cpu" {
  description = "Fargate CPU units for the worker task."
  type        = number
  default     = 256
}

variable "worker_memory" {
  description = "Fargate memory (MiB) for the worker task."
  type        = number
  default     = 512
}

variable "worker_desired_count" {
  description = "Desired worker task count at deploy time."
  type        = number
  default     = 1
}

variable "worker_min_count" {
  description = "Autoscaling floor for the worker service."
  type        = number
  default     = 1
}

variable "worker_max_count" {
  description = "Autoscaling ceiling for the worker service."
  type        = number
  default     = 2
}

# ---------------------------------------------------------------------------
# Optional inputs
# ---------------------------------------------------------------------------

variable "database_password" {
  description = "RDS master password. Leave null to auto-generate (random_password, len 32)."
  type        = string
  default     = null
  sensitive   = true
}

variable "acm_certificate_arn" {
  description = "ACM certificate ARN for the ALB HTTPS listener. Null => HTTP-only (skeleton default; not stood up)."
  type        = string
  default     = null
}

variable "container_image_tag" {
  description = "Image tag the ECS task definitions pull from the backend ECR repo."
  type        = string
  default     = "latest"
}
