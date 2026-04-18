# Native terraform test — validates variable constraints without provisioning.
# Run with: terraform test
#
# Uses mock_provider (Terraform 1.7+) — no AWS credentials needed, no cost.

mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d"]
    }
  }
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
      arn        = "arn:aws:iam::123456789012:user/test"
      user_id    = "AKIATESTTESTTEST"
    }
  }
  mock_data "aws_region" {
    defaults = {
      name = "us-east-1"
    }
  }
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }
}

# Shared defaults — each test varies one dimension at a time so that only
# the validation under test fails.
variables {
  environment = "dev"

  alert_subscriptions = {
    critical = [
      { protocol = "email", endpoint = "oncall@example.com" },
    ]
    warning = []
  }

  node_group_sizes = {
    min     = 2
    max     = 4
    desired = 2
  }

  single_nat_gateway    = false
  backup_retention_days = 30
}

# ─── name validation ────────────────────────────────────────

run "name_must_be_kebab_case" {
  command = plan

  variables {
    name = "INVALID_Name"
  }

  expect_failures = [var.name]
}

run "name_valid_passes" {
  command = plan

  variables {
    name = "valid-name-01"
  }
}

# ─── environment validation ─────────────────────────────────

run "environment_must_be_known" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

# ─── CIDR validation ────────────────────────────────────────

run "vpc_cidr_must_be_valid" {
  command = plan

  variables {
    vpc_cidr = "not-a-cidr"
  }

  expect_failures = [var.vpc_cidr]
}

# ─── node_group_sizes invariants ────────────────────────────

run "node_group_min_must_be_le_max" {
  command = plan

  variables {
    node_group_sizes = {
      min     = 5
      max     = 3
      desired = 4
    }
  }

  expect_failures = [var.node_group_sizes]
}

# ─── cross-var: prod requires HA ────────────────────────────

run "prod_forbids_single_nat" {
  command = plan

  variables {
    environment        = "prod"
    single_nat_gateway = true
  }

  expect_failures = [var.single_nat_gateway]
}

run "prod_requires_backup_retention_over_7" {
  command = plan

  variables {
    environment           = "prod"
    backup_retention_days = 3
  }

  expect_failures = [var.backup_retention_days]
}

run "prod_requires_min_nodes_2" {
  command = plan

  variables {
    environment = "prod"
    node_group_sizes = {
      min     = 1
      max     = 3
      desired = 2
    }
  }

  expect_failures = [var.node_group_sizes]
}

run "prod_requires_a_critical_subscription" {
  command = plan

  variables {
    environment = "prod"
    alert_subscriptions = {
      critical = []
      warning  = []
    }
  }

  expect_failures = [var.alert_subscriptions]
}
