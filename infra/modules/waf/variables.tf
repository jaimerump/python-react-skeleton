variable "name_prefix" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "resource_arn" {
  description = "ARN of the ALB to associate the web ACL with."
  type        = string
}

variable "rate_limit" {
  description = "Requests per 5 minutes per IP before the rate rule blocks."
  type        = number
  default     = 2000
}
