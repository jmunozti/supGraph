variable "name" {
  description = "IAM role name (will be created as-is)."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9+=,.@_-]{1,64}$", var.name))
    error_message = "name must match AWS IAM role naming rules."
  }
}

variable "oidc_provider_arn" {
  description = "ARN of the EKS cluster's OIDC provider."
  type        = string
}

variable "oidc_issuer_url" {
  description = "OIDC issuer URL of the EKS cluster (https://oidc.eks...)."
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace of the ServiceAccount."
  type        = string
}

variable "service_account" {
  description = "Kubernetes ServiceAccount name."
  type        = string
}

variable "policy_arns" {
  description = "Managed policy ARNs to attach to the role."
  type        = list(string)
  default     = []
}

variable "inline_policies" {
  description = "Inline policies as a map of name → JSON policy document."
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Tags applied to the role."
  type        = map(string)
  default     = {}
}
