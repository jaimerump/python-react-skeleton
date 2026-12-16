variable "name_prefix" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "log_group_name" {
  type = string
}

variable "log_retention_days" {
  type = number
}

variable "enable_alarms" {
  type = bool
}

variable "enable_sns" {
  type = bool
}

variable "alb_arn_suffix" {
  type = string
}

variable "target_group_arn_suffix" {
  type = string
}
