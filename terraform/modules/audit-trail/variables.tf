variable "name" {
  description = "Base name for CloudTrail resources."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key ARN for encrypting the trail + log group."
  type        = string
}

variable "log_retention_days" {
  description = "CloudWatch retention for the trail log group. SOC2 typical = 2557 (~7 years)."
  type        = number
  default     = 2557
}

variable "s3_transition_ia_days" {
  description = "Days before S3 objects move to Standard-IA."
  type        = number
  default     = 30
}

variable "s3_transition_glacier_days" {
  description = "Days before S3 objects move to Glacier."
  type        = number
  default     = 90
}

variable "s3_expiration_days" {
  description = "Days after which S3 objects expire."
  type        = number
  default     = 2557
}

variable "data_event_buckets" {
  description = "S3 bucket ARNs whose data-plane events should be captured."
  type        = list(string)
  default     = []
}

variable "data_event_secrets" {
  description = "Whether to log Secrets Manager access events (recommended for SOC2)."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
