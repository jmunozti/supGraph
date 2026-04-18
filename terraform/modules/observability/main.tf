resource "aws_cloudwatch_log_group" "application" {
  name              = "/aws/eks/${var.name}/application"
  retention_in_days = var.application_log_retention_days
  kms_key_id        = var.kms_key_arn
  tags              = var.tags
}

resource "aws_cloudwatch_log_group" "audit" {
  name              = "/aws/eks/${var.name}/audit"
  retention_in_days = var.audit_log_retention_days
  kms_key_id        = var.kms_key_arn
  tags              = var.tags
}

# ── CRITICAL alarms (page oncall) ──────────────────────────

resource "aws_cloudwatch_metric_alarm" "migration_failure" {
  alarm_name          = "${var.name}-migration-failure"
  alarm_description   = "A supgraph run reported a failure"
  namespace           = "supgraph"
  metric_name         = "supgraph_migration_failures_total"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.critical_topic_arn]
  ok_actions          = [var.critical_topic_arn]
  tags                = merge(var.tags, { Severity = "critical" })
}

resource "aws_cloudwatch_metric_alarm" "eks_api_down" {
  alarm_name          = "${var.name}-eks-api-server-down"
  alarm_description   = "EKS API server not responding"
  namespace           = "AWS/EKS"
  metric_name         = "apiserver_request_total"
  dimensions          = { ClusterName = var.cluster_name }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 5
  datapoints_to_alarm = 5
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = [var.critical_topic_arn]
  ok_actions          = [var.critical_topic_arn]
  tags                = merge(var.tags, { Severity = "critical" })
}

resource "aws_cloudwatch_metric_alarm" "cloudtrail_stopped" {
  count = var.cloudtrail_enabled ? 1 : 0

  alarm_name          = "${var.name}-cloudtrail-stopped"
  alarm_description   = "CloudTrail is no longer delivering events (audit integrity)"
  namespace           = "AWS/CloudTrail"
  metric_name         = "DeliveryErrors"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.critical_topic_arn]
  ok_actions          = [var.critical_topic_arn]
  tags                = merge(var.tags, { Severity = "critical" })
}

resource "aws_cloudwatch_metric_alarm" "guardduty_high" {
  count = var.guardduty_enabled ? 1 : 0

  alarm_name          = "${var.name}-guardduty-high"
  alarm_description   = "GuardDuty detected a HIGH-severity finding"
  namespace           = "AWS/GuardDuty"
  metric_name         = "FindingsCount"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.critical_topic_arn]
  tags                = merge(var.tags, { Severity = "critical", Source = "guardduty" })
}

# ── WARNING alarms (Slack/ticket, no pager) ────────────────

resource "aws_cloudwatch_metric_alarm" "node_count_below_min" {
  alarm_name          = "${var.name}-node-count-below-min"
  alarm_description   = "EKS node group below configured minimum"
  namespace           = "ContainerInsights"
  metric_name         = "cluster_node_count"
  dimensions          = { ClusterName = var.cluster_name }
  statistic           = "Minimum"
  period              = 600
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  threshold           = var.node_group_min_size
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.warning_topic_arn]
  ok_actions          = [var.warning_topic_arn]
  tags                = merge(var.tags, { Severity = "warning" })
}

resource "aws_cloudwatch_metric_alarm" "secrets_rotation_failed" {
  alarm_name          = "${var.name}-secrets-rotation-failed"
  alarm_description   = "Secrets Manager rotation lambda failed"
  namespace           = "AWS/SecretsManager"
  metric_name         = "RotationFailed"
  statistic           = "Sum"
  period              = 3600
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.warning_topic_arn]
  tags                = merge(var.tags, { Severity = "warning" })
}

resource "aws_cloudwatch_metric_alarm" "backup_failed" {
  alarm_name          = "${var.name}-backup-failed"
  alarm_description   = "AWS Backup job failed"
  namespace           = "AWS/Backup"
  metric_name         = "NumberOfBackupJobsFailed"
  dimensions          = { BackupVaultName = var.backup_vault_name }
  statistic           = "Sum"
  period              = 3600
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.warning_topic_arn]
  tags                = merge(var.tags, { Severity = "warning" })
}

# Composite: only fires if BOTH signals trip (reduces flap noise).
resource "aws_cloudwatch_composite_alarm" "cluster_degraded" {
  alarm_name        = "${var.name}-cluster-degraded"
  alarm_description = "EKS cluster is BOTH missing nodes AND API flaky"

  alarm_rule = join(" AND ", [
    "ALARM(${aws_cloudwatch_metric_alarm.node_count_below_min.alarm_name})",
    "ALARM(${aws_cloudwatch_metric_alarm.eks_api_down.alarm_name})",
  ])

  alarm_actions = [var.critical_topic_arn]
  ok_actions    = [var.critical_topic_arn]
  tags          = merge(var.tags, { Severity = "critical" })
}
