variable "name" {
  description = "Base name for all AWS resources in this stack (kebab-case, 3-31 chars)."
  type        = string
  default     = "supgraph"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,30}$", var.name))
    error_message = "name must start with a lowercase letter, be kebab-case, and be 3-31 chars."
  }

  nullable = false
}

variable "environment" {
  description = "Deployment environment. Used in tags and resource names."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "stg", "prod"], var.environment)
    error_message = "environment must be one of: dev, stg, prod."
  }

  nullable = false
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]+$", var.region))
    error_message = "region must look like us-east-1, eu-west-2, etc."
  }

  nullable = false
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC (/16 recommended)."
  type        = string
  default     = "10.42.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR."
  }

  nullable = false
}

variable "availability_zone_count" {
  description = "Number of AZs to spread subnets across. 3+ recommended for production HA."
  type        = number
  default     = 3

  validation {
    condition     = var.availability_zone_count >= 2 && var.availability_zone_count <= 4
    error_message = "availability_zone_count must be 2, 3, or 4."
  }

  nullable = false
}

variable "log_retention_days" {
  description = "CloudWatch Log retention in days."
  type        = number
  default     = 365

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.log_retention_days)
    error_message = "log_retention_days must be a valid CloudWatch retention value."
  }

  nullable = false
}

variable "backup_retention_days" {
  description = "Days to retain AWS Backup snapshots. Production requires >= 7."
  type        = number
  default     = 90

  # Cross-variable validation — prod can't skimp on retention.
  # (Requires Terraform 1.9+ for var.*.*.* references.)
  validation {
    condition     = var.environment != "prod" || var.backup_retention_days >= 7
    error_message = "backup_retention_days must be >= 7 when environment = prod."
  }

  nullable = false
}

variable "backup_schedule" {
  description = "Cron expression for AWS Backup plan (default: daily 05:00 UTC)."
  type        = string
  default     = "cron(0 5 * * ? *)"

  nullable = false
}

variable "enable_guardduty" {
  description = "Enable GuardDuty threat detection (SOC2 CC7.2)."
  type        = bool
  default     = true

  nullable = false
}

variable "enable_cloudtrail" {
  description = "Enable CloudTrail multi-region trail (SOC2 CC4.1, CC7.2)."
  type        = bool
  default     = true

  nullable = false
}

variable "enable_vpc_flow_logs" {
  description = "Enable VPC flow logs to CloudWatch (SOC2 CC7.2)."
  type        = bool
  default     = true

  nullable = false
}

variable "eks_version" {
  description = "Kubernetes version for the EKS control plane."
  type        = string
  default     = "1.30"

  validation {
    condition     = can(regex("^1\\.(2[8-9]|3[0-9])$", var.eks_version))
    error_message = "eks_version must be a supported EKS version (1.28 or newer)."
  }

  nullable = false
}

variable "node_instance_types" {
  description = "Worker node instance types (the first value is preferred)."
  type        = list(string)
  default     = ["t3.medium"]

  validation {
    condition     = length(var.node_instance_types) > 0
    error_message = "node_instance_types must have at least one entry."
  }

  nullable = false
}

variable "node_group_sizes" {
  description = "Managed node group autoscaling bounds."
  type = object({
    min     = number
    max     = number
    desired = number
  })
  default = {
    min     = 1
    max     = 3
    desired = 2
  }

  validation {
    condition     = var.node_group_sizes.min <= var.node_group_sizes.desired && var.node_group_sizes.desired <= var.node_group_sizes.max
    error_message = "node_group_sizes must satisfy: min <= desired <= max."
  }

  # Prod should not allow a single-node cluster.
  validation {
    condition     = var.environment != "prod" || var.node_group_sizes.min >= 2
    error_message = "node_group_sizes.min must be >= 2 in prod for HA."
  }

  nullable = false
}

variable "single_nat_gateway" {
  description = "Use a single NAT Gateway across all AZs (cheaper, single point of failure). Prod should be false."
  type        = bool
  default     = false

  validation {
    condition     = var.environment != "prod" || !var.single_nat_gateway
    error_message = "single_nat_gateway must be false in prod (NAT per AZ for HA)."
  }

  nullable = false
}

variable "additional_tags" {
  description = "Extra tags to merge into every resource."
  type        = map(string)
  default     = {}

  nullable = false
}

variable "alert_subscriptions" {
  description = <<-EOT
    Per-severity alert targets.
      critical = [{ protocol = "email", endpoint = "oncall@acme.com" }]
      warning  = [{ protocol = "https", endpoint = "https://hooks.slack.com/..." }]
    Supported protocols: email, sms, https, lambda.
  EOT
  type = object({
    critical = list(object({
      protocol = string
      endpoint = string
    }))
    warning = list(object({
      protocol = string
      endpoint = string
    }))
  })
  default = {
    critical = []
    warning  = []
  }

  # Prod requires at least one critical subscription — no silent page loss.
  validation {
    condition     = var.environment != "prod" || length(var.alert_subscriptions.critical) > 0
    error_message = "alert_subscriptions.critical must have at least one entry in prod."
  }

  nullable = false
}
