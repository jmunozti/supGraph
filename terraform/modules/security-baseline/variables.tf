variable "enable_s3_logs" {
  description = "Enable S3 protection in GuardDuty."
  type        = bool
  default     = true
}

variable "enable_kubernetes_audit" {
  description = "Enable EKS audit log scanning in GuardDuty."
  type        = bool
  default     = true
}

variable "enable_malware_protection" {
  description = "Enable EC2 EBS malware scanning on findings."
  type        = bool
  default     = true
}

variable "finding_publishing_frequency" {
  description = "How often GuardDuty publishes findings."
  type        = string
  default     = "FIFTEEN_MINUTES"

  validation {
    condition     = contains(["FIFTEEN_MINUTES", "ONE_HOUR", "SIX_HOURS"], var.finding_publishing_frequency)
    error_message = "finding_publishing_frequency must be FIFTEEN_MINUTES, ONE_HOUR, or SIX_HOURS."
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}
