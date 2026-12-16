variable "name_prefix" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "visibility_timeout_seconds" {
  description = "Should match the worker's APP_WORKER_VISIBILITY_TIMEOUT_SECONDS (300)."
  type        = number
  default     = 300
}

variable "max_receive_count" {
  description = "Deliveries before a message is redriven to the DLQ."
  type        = number
  default     = 5
}
