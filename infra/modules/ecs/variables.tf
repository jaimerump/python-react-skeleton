variable "name_prefix" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "aws_region" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "security_group_id" {
  type = string
}

variable "repository_url" {
  type = string
}

variable "image_tag" {
  type = string
}

variable "container_port" {
  type = number
}

variable "cpu" {
  type = number
}

variable "memory" {
  type = number
}

variable "desired_count" {
  type = number
}

variable "min_count" {
  type = number
}

variable "max_count" {
  type = number
}

variable "target_group_arn" {
  type = string
}

variable "log_group_name" {
  type = string
}

variable "app_environment" {
  description = "Value for the container's APP_ENVIRONMENT (development|production)."
  type        = string
}

variable "extra_environment" {
  description = "Additional non-secret APP_* env vars."
  type        = map(string)
  default     = {}
}

variable "secret_arn" {
  type = string
}

variable "secret_json_keys" {
  description = "container_env_name => secret JSON key, injected via execution-role valueFrom."
  type        = map(string)
  default     = {}
}

variable "execution_extra_policy_arns" {
  description = "Policy ARNs attached to the execution role (e.g. secrets read)."
  type        = list(string)
  default     = []
}

variable "additional_task_policy_arns" {
  description = "Module-emitted scoped policy ARNs aggregated onto the task role."
  type        = list(string)
  default     = []
}
