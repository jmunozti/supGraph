output "application_log_group_name" {
  value = aws_cloudwatch_log_group.application.name
}

output "application_log_group_arn" {
  value = aws_cloudwatch_log_group.application.arn
}

output "audit_log_group_name" {
  value = aws_cloudwatch_log_group.audit.name
}

output "audit_log_group_arn" {
  value = aws_cloudwatch_log_group.audit.arn
}

output "critical_alarm_names" {
  value = concat(
    [
      aws_cloudwatch_metric_alarm.migration_failure.alarm_name,
      aws_cloudwatch_metric_alarm.eks_api_down.alarm_name,
    ],
    [for a in aws_cloudwatch_metric_alarm.cloudtrail_stopped : a.alarm_name],
    [for a in aws_cloudwatch_metric_alarm.guardduty_high : a.alarm_name],
    [aws_cloudwatch_composite_alarm.cluster_degraded.alarm_name],
  )
}
