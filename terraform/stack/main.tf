# ──────────────────────────────────────────────────────────────
# Root — thin composition file. All resources live in ./modules/*.
#
# Dependency order (top → bottom):
#   kms ← alerts, backup, audit_trail, networking, eks, observability
#   networking ← eks
#   eks ← irsa, observability
#   alerts ← observability
#   backup ← observability
# ──────────────────────────────────────────────────────────────

# ── Stack-wide encryption key ────────────────────────────────
module "kms" {
  source = "../modules/kms-stack"

  name        = local.name_prefix
  description = "Stack-wide CMK for ${local.name_prefix}"
  region      = var.region
  tags        = local.common_tags
}

# ── Networking (VPC + flow logs) ─────────────────────────────
module "networking" {
  source = "../modules/networking"

  name                     = local.name_prefix
  vpc_cidr                 = var.vpc_cidr
  availability_zone_count  = var.availability_zone_count
  single_nat_gateway       = var.single_nat_gateway
  cluster_tag_name         = local.name_prefix
  enable_flow_logs         = var.enable_vpc_flow_logs
  flow_logs_retention_days = var.log_retention_days
  flow_logs_kms_key_arn    = module.kms.key_arn
  tags                     = local.common_tags
}

# ── EKS cluster + node group ─────────────────────────────────
module "eks" {
  source = "../modules/eks-platform"

  cluster_name       = local.name_prefix
  cluster_version    = var.eks_version
  vpc_id             = module.networking.vpc_id
  subnet_ids         = module.networking.private_subnet_ids
  kms_key_arn        = module.kms.key_arn
  log_retention_days = var.log_retention_days

  node_group = {
    instance_types = var.node_instance_types
    min_size       = var.node_group_sizes.min
    max_size       = var.node_group_sizes.max
    desired_size   = var.node_group_sizes.desired
    disk_size_gb   = 50
    labels         = { role = "general" }
    tags           = { Backup = "daily" }
  }

  tags = local.common_tags
}

# ── ECR repo for the migrator image ──────────────────────────
module "ecr" {
  source = "../modules/ecr-repo"

  name        = local.name_prefix
  kms_key_arn = module.kms.key_arn
  tags        = local.common_tags
}

# ── Secrets Manager — Neo4j creds (seeded out-of-band) ───────
resource "aws_secretsmanager_secret" "neo4j_auth" {
  name                    = "${local.name_prefix}/neo4j-auth"
  description             = "Neo4j credentials for ${local.name_prefix}"
  kms_key_id              = module.kms.key_arn
  recovery_window_in_days = 7
  tags                    = local.common_tags
}

# ── IRSA for the migrator ServiceAccount ─────────────────────
data "aws_iam_policy_document" "migrator_secrets_read" {
  statement {
    sid       = "ReadNeo4jAuthSecret"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
    resources = [aws_secretsmanager_secret.neo4j_auth.arn]
  }
}

module "migrator_irsa" {
  source = "../modules/irsa"

  name              = "${local.name_prefix}-irsa"
  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_issuer_url   = module.eks.cluster_oidc_issuer_url
  namespace         = local.migrator_service_account.namespace
  service_account   = local.migrator_service_account.name

  inline_policies = {
    read-neo4j-secret = data.aws_iam_policy_document.migrator_secrets_read.json
  }

  tags = local.common_tags
}

# ── CloudTrail ───────────────────────────────────────────────
module "audit_trail" {
  count  = var.enable_cloudtrail ? 1 : 0
  source = "../modules/audit-trail"

  name        = local.name_prefix
  kms_key_arn = module.kms.key_arn
  tags        = local.common_tags
}

# ── GuardDuty (account-wide) ─────────────────────────────────
module "security" {
  count  = var.enable_guardduty ? 1 : 0
  source = "../modules/security-baseline"

  tags = local.common_tags
}

# ── AWS Backup ───────────────────────────────────────────────
module "backup" {
  source = "../modules/backup"

  name           = local.name_prefix
  kms_key_arn    = module.kms.key_arn
  retention_days = var.backup_retention_days
  schedule       = var.backup_schedule
  tags           = local.common_tags
}

# ── SNS topics for alerting ──────────────────────────────────
module "alerts" {
  source = "../modules/alerts"

  name       = local.name_prefix
  kms_key_id = module.kms.key_id

  critical_subscriptions = var.alert_subscriptions.critical
  warning_subscriptions  = var.alert_subscriptions.warning

  tags = local.common_tags
}

# ── Observability: log groups + CloudWatch alarms ────────────
module "observability" {
  source = "../modules/observability"

  name                           = local.name_prefix
  kms_key_arn                    = module.kms.key_arn
  application_log_retention_days = var.log_retention_days

  cluster_name        = module.eks.cluster_name
  backup_vault_name   = module.backup.vault_name
  node_group_min_size = var.node_group_sizes.min

  critical_topic_arn = module.alerts.critical_topic_arn
  warning_topic_arn  = module.alerts.warning_topic_arn

  cloudtrail_enabled = var.enable_cloudtrail
  guardduty_enabled  = var.enable_guardduty

  tags = local.common_tags
}
