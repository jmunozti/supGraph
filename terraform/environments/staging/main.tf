# ──────────────────────────────────────────────────────────────
# STAGING — prod-shaped but smaller, for integration testing.
# ──────────────────────────────────────────────────────────────

module "stack" {
  source = "../../stack"

  name        = "supgraph"
  environment = "stg"
  region      = "us-east-1"

  vpc_cidr                = "10.20.0.0/16"
  availability_zone_count = 3
  single_nat_gateway      = false

  node_instance_types = ["t3.medium"]
  node_group_sizes = {
    min     = 2
    max     = 4
    desired = 2
  }

  log_retention_days    = 90
  backup_retention_days = 30

  alert_subscriptions = {
    critical = []
    warning = [
      # e.g. Slack webhook for release captain; no pager.
      # { protocol = "https", endpoint = "https://hooks.slack.com/..." },
    ]
  }

  additional_tags = {
    CostCenter = "engineering"
  }
}
