variable "name_prefix" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "queue_arn" {
  type = string
}

variable "queue_url" {
  type = string
}
