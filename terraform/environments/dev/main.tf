# ──────────────────────────────────────────────────────────────
# DEV environment — lowest cost, weakest guardrails.
# ──────────────────────────────────────────────────────────────

module "stack" {
  source = "../../stack"

  name        = "supgraph"
  environment = "dev"
  region      = "us-east-1"

  # Networking — cheaper single NAT, /16 VPC with 2 AZs.
  vpc_cidr                = "10.10.0.0/16"
  availability_zone_count = 2
  single_nat_gateway      = true

  # Compute — one small node.
  node_instance_types = ["t3.small"]
  node_group_sizes = {
    min     = 1
    max     = 2
    desired = 1
  }

  # Retention — short in dev to save cost.
  log_retention_days    = 30
  backup_retention_days = 7

  # No paging in dev.
  alert_subscriptions = {
    critical = []
    warning  = []
  }

  additional_tags = {
    CostCenter = "engineering"
  }
}
