variable "name" {
  description = "Topic name prefix. Topics become `<name>-critical` and `<name>-warning`."
  type        = string
}

variable "kms_key_id" {
  description = "KMS key id for SNS server-side encryption."
  type        = string
}

variable "critical_subscriptions" {
  description = "List of critical-tier subscriptions. Each is { protocol, endpoint }."
  type = list(object({
    protocol = string
    endpoint = string
  }))
  default = []
}

variable "warning_subscriptions" {
  description = "List of warning-tier subscriptions."
  type = list(object({
    protocol = string
    endpoint = string
  }))
  default = []
}

variable "tags" {
  type    = map(string)
  default = {}
}
