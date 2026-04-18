output "bucket_id" {
  description = "S3 bucket receiving the trail."
  value       = aws_s3_bucket.trail.id
}

output "bucket_arn" {
  value = aws_s3_bucket.trail.arn
}

output "trail_arn" {
  value = aws_cloudtrail.this.arn
}

output "log_group_arn" {
  value = aws_cloudwatch_log_group.trail.arn
}
