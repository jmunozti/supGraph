variable "name" {
  description = "Vault + plan name prefix."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key for the backup vault."
  type        = string
}

variable "schedule" {
  description = "Cron expression for the backup plan."
  type        = string
  default     = "cron(0 5 * * ? *)"
}

variable "retention_days" {
  description = "Days to retain recovery points."
  type        = number
  default     = 90

  validation {
    condition     = var.retention_days >= 7 && var.retention_days <= 36500
    error_message = "retention_days must be between 7 and 36500."
  }
}

variable "cold_storage_after_days" {
  description = "Days before transition to cold storage."
  type        = number
  default     = 30
}

variable "lock_min_retention_days" {
  description = "Vault lock minimum retention."
  type        = number
  default     = 7
}

variable "lock_changeable_for_days" {
  description = "Grace window before vault lock becomes immutable."
  type        = number
  default     = 3
}

variable "selection_tag_key" {
  description = "Tag key used to select resources (e.g. 'Backup')."
  type        = string
  default     = "Backup"
}

variable "selection_tag_value" {
  description = "Tag value that selects resources for backup."
  type        = string
  default     = "daily"
}

variable "tags" {
  type    = map(string)
  default = {}
}
