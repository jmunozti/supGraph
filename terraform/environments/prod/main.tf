# ──────────────────────────────────────────────────────────────
# PRODUCTION — multi-AZ, HA, full retention, real alerting.
#
# Changes here require a human-approved PR + CI green.
# ──────────────────────────────────────────────────────────────

module "stack" {
  source = "../../stack"

  name        = "supgraph"
  environment = "prod"
  region      = "us-east-1"

  # 3 AZs, NAT per AZ for fault tolerance.
  vpc_cidr                = "10.30.0.0/16"
  availability_zone_count = 3
  single_nat_gateway      = false

  # Larger workloads — validated against prod HA rule (min >= 2).
  node_instance_types = ["m6i.large"]
  node_group_sizes = {
    min     = 3
    max     = 10
    desired = 3
  }

  # 7-year retention for audit logs (SOC2 A1.2).
  log_retention_days    = 2557
  backup_retention_days = 365

  # Paging target — required by cross-var validation.
  alert_subscriptions = {
    critical = [
      # Swap for real PagerDuty webhook in prod:
      { protocol = "email", endpoint = "oncall@example.com" },
    ]
    warning = [
      # { protocol = "https", endpoint = "https://hooks.slack.com/..." },
    ]
  }

  additional_tags = {
    CostCenter = "production"
    DataClass  = "restricted"
  }
}
