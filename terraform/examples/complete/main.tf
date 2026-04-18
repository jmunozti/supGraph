# ──────────────────────────────────────────────────────────────
# Complete example — exercises every module in this stack.
# Serves as both documentation and a fixture for `terraform test`.
#
# Apply:
#   cd examples/complete
#   terraform init
#   terraform plan
#
# NOTE: `terraform apply` here will spin up a real EKS cluster and
# cost real money. For free validation use `terraform plan` or
# `terraform test` from the repo root.
# ──────────────────────────────────────────────────────────────

terraform {
  required_version = "~> 1.9"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.50"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "stack" {
  source = "../../stack"

  name        = "supgraph"
  environment = "dev"
  region      = "us-east-1"

  # Smaller footprint than prod defaults.
  vpc_cidr                = "10.99.0.0/16"
  availability_zone_count = 2
  single_nat_gateway      = true # dev only — cheaper
  node_instance_types     = ["t3.small"]
  node_group_sizes = {
    min     = 1
    max     = 2
    desired = 1
  }
  log_retention_days    = 30
  backup_retention_days = 7

  alert_subscriptions = {
    critical = []
    warning  = []
  }
}

output "cluster_name" {
  value = module.stack.cluster_name
}

output "kubeconfig_command" {
  value = module.stack.kubeconfig_command
}
