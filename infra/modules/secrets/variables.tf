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

variable "database_url" {
  description = "The one value Terraform knows (assembled from rds.connection_string)."
  type        = string
  sensitive   = true
}

variable "extra_keys" {
  description = "Additional secret keys, defaulted to \"\" and filled in by ops after apply."
  type        = list(string)
  default     = []
}
