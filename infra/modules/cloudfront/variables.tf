variable "name_prefix" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "frontend_bucket_id" {
  type = string
}

variable "frontend_bucket_arn" {
  type = string
}

variable "frontend_bucket_regional_domain_name" {
  type = string
}

variable "media_bucket_id" {
  type = string
}

variable "media_bucket_arn" {
  type = string
}

variable "media_bucket_regional_domain_name" {
  type = string
}

variable "alb_dns_name" {
  type = string
}

variable "acm_certificate_arn" {
  description = "ACM cert (us-east-1) for a custom domain. Null => CloudFront default cert."
  type        = string
  default     = null
}

variable "aliases" {
  description = "Custom domain names served by the distribution."
  type        = list(string)
  default     = []
}
