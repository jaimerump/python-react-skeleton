variable "name_prefix" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "keep_last_n" {
  description = "Number of most-recent images to retain (older untagged ones expire)."
  type        = number
  default     = 20
}
