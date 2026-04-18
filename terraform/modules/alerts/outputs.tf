output "critical_topic_arn" {
  value = aws_sns_topic.critical.arn
}

output "warning_topic_arn" {
  value = aws_sns_topic.warning.arn
}

output "critical_topic_name" {
  value = aws_sns_topic.critical.name
}

output "warning_topic_name" {
  value = aws_sns_topic.warning.name
}
