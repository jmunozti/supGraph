variable "name" {
  description = "Resource name prefix."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key for log-group encryption."
  type        = string
}

variable "application_log_retention_days" {
  description = "Retention for application logs."
  type        = number
  default     = 365
}

variable "audit_log_retention_days" {
  description = "Retention for audit logs (SOC2 typical = 2557 ~ 7y)."
  type        = number
  default     = 2557
}

# Alarm wiring
variable "cluster_name" {
  description = "EKS cluster name (dimension on K8s alarms)."
  type        = string
}

variable "backup_vault_name" {
  description = "Backup vault name (dimension on backup alarm)."
  type        = string
}

variable "node_group_min_size" {
  description = "Threshold for the node-count alarm."
  type        = number
}

variable "critical_topic_arn" {
  description = "SNS topic ARN for CRITICAL alarms (paging)."
  type        = string
}

variable "warning_topic_arn" {
  description = "SNS topic ARN for WARNING alarms (Slack/ticket)."
  type        = string
}

variable "cloudtrail_enabled" {
  description = "Whether CloudTrail is enabled — gates the cloudtrail-stopped alarm."
  type        = bool
  default     = true
}

variable "guardduty_enabled" {
  description = "Whether GuardDuty is enabled — gates the guardduty-high alarm."
  type        = bool
  default     = true
}

variable "tags" {
  type    = map(string)
  default = {}
}
