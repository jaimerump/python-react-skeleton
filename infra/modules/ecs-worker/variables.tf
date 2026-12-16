variable "name_prefix" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "aws_region" {
  type = string
}

variable "cluster_arn" {
  type = string
}

variable "cluster_name" {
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

variable "task_role_arn" {
  type = string
}

variable "execution_role_arn" {
  type = string
}

variable "log_group_name" {
  type = string
}

variable "app_environment" {
  type = string
}

variable "extra_environment" {
  type    = map(string)
  default = {}
}

variable "secret_arn" {
  type = string
}

variable "secret_json_keys" {
  type    = map(string)
  default = {}
}

variable "enable_autoscaling" {
  type    = bool
  default = false
}

variable "queue_name" {
  description = "Primary SQS queue name, for the backlog autoscaling metric."
  type        = string
}

variable "backlog_target_per_task" {
  type    = number
  default = 5
}
