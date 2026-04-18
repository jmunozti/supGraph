variable "name" {
  description = "Repository name."
  type        = string
}

variable "image_tag_mutability" {
  description = "MUTABLE or IMMUTABLE."
  type        = string
  default     = "IMMUTABLE"

  validation {
    condition     = contains(["MUTABLE", "IMMUTABLE"], var.image_tag_mutability)
    error_message = "image_tag_mutability must be MUTABLE or IMMUTABLE."
  }
}

variable "scan_on_push" {
  description = "Enable image scanning on push."
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "Customer-managed KMS key for the repo (null = AES256)."
  type        = string
  default     = null
}

variable "untagged_expire_days" {
  description = "Days before untagged images expire."
  type        = number
  default     = 7
}

variable "max_image_count" {
  description = "Keep only the N most recent tagged images."
  type        = number
  default     = 30
}

variable "tags" {
  type    = map(string)
  default = {}
}
