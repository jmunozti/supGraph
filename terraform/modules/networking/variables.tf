variable "name" {
  description = "VPC + subnet name prefix."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR."
  }
}

variable "availability_zone_count" {
  description = "Number of AZs to spread subnets across. 3+ for production HA."
  type        = number
  default     = 3

  validation {
    condition     = var.availability_zone_count >= 2 && var.availability_zone_count <= 4
    error_message = "availability_zone_count must be 2, 3, or 4."
  }
}

variable "single_nat_gateway" {
  description = "Use a single NAT Gateway across AZs (cheaper, less resilient)."
  type        = bool
  default     = false
}

variable "cluster_tag_name" {
  description = "Value for kubernetes.io/cluster/<name> subnet tag. Leave empty to skip."
  type        = string
  default     = ""
}

variable "enable_flow_logs" {
  description = "Send VPC flow logs to CloudWatch."
  type        = bool
  default     = true
}

variable "flow_logs_retention_days" {
  description = "CloudWatch retention for flow logs."
  type        = number
  default     = 365
}

variable "flow_logs_kms_key_arn" {
  description = "KMS key for the flow-logs log group."
  type        = string
  default     = null
}

variable "tags" {
  type    = map(string)
  default = {}
}
