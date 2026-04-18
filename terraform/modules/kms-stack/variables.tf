variable "name" {
  description = "Alias name (no 'alias/' prefix) and resource tag."
  type        = string
}

variable "description" {
  description = "Human-readable KMS key description."
  type        = string
  default     = "Stack-wide encryption key"
}

variable "deletion_window_in_days" {
  description = "Pending-deletion window in days (7-30)."
  type        = number
  default     = 30

  validation {
    condition     = var.deletion_window_in_days >= 7 && var.deletion_window_in_days <= 30
    error_message = "deletion_window_in_days must be between 7 and 30."
  }
}

variable "allow_cloudwatch_logs" {
  description = "Add key policy allowing CloudWatch Logs to use the key."
  type        = bool
  default     = true
}

variable "allow_aws_backup" {
  description = "Add key policy allowing AWS Backup to use the key."
  type        = bool
  default     = true
}

variable "region" {
  description = "Region used in the CloudWatch Logs ArnEquals condition."
  type        = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
