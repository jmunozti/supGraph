variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version."
  type        = string
  default     = "1.30"
}

variable "vpc_id" {
  description = "VPC ID."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet IDs for the control plane + node groups."
  type        = list(string)
}

variable "kms_key_arn" {
  description = "KMS CMK for secrets encryption + EBS + log groups."
  type        = string
}

variable "log_retention_days" {
  description = "Retention for control-plane log group."
  type        = number
  default     = 365
}

variable "cluster_endpoint_public_access" {
  description = "Expose the API server endpoint publicly."
  type        = bool
  default     = true
}

variable "enabled_log_types" {
  description = "Control-plane log types pushed to CloudWatch."
  type        = list(string)
  default = [
    "api",
    "audit",
    "authenticator",
    "controllerManager",
    "scheduler",
  ]
}

variable "node_group" {
  description = "Managed node-group spec."
  type = object({
    instance_types = list(string)
    min_size       = number
    max_size       = number
    desired_size   = number
    disk_size_gb   = optional(number, 50)
    labels         = optional(map(string), {})
    tags           = optional(map(string), {})
  })
}

variable "cluster_addons" {
  description = "EKS add-ons to enable."
  type        = map(object({ most_recent = bool }))
  default = {
    coredns            = { most_recent = true }
    kube-proxy         = { most_recent = true }
    vpc-cni            = { most_recent = true }
    aws-ebs-csi-driver = { most_recent = true }
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}
