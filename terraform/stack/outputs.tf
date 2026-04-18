output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "EKS API server endpoint."
  value       = module.eks.cluster_endpoint
}

output "cluster_oidc_issuer_url" {
  description = "OIDC issuer URL — use when creating additional IRSA roles."
  value       = module.eks.cluster_oidc_issuer_url
}

output "vpc_id" {
  description = "VPC ID."
  value       = module.networking.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs."
  value       = module.networking.private_subnet_ids
}

output "ecr_repository_url" {
  description = "ECR URL for the migrator image."
  value       = module.ecr.repository_url
}

output "migrator_irsa_role_arn" {
  description = "ARN to annotate on the supgraph ServiceAccount."
  value       = module.migrator_irsa.role_arn
}

output "neo4j_secret_arn" {
  description = "ARN of the Secrets Manager secret holding Neo4j creds."
  value       = aws_secretsmanager_secret.neo4j_auth.arn
  sensitive   = true
}

output "cloudtrail_bucket" {
  description = "S3 bucket where CloudTrail delivers events."
  value       = try(module.audit_trail[0].bucket_id, null)
}

output "backup_vault_arn" {
  description = "AWS Backup vault ARN."
  value       = module.backup.vault_arn
}

output "kms_key_arn" {
  description = "Stack-wide KMS key used for all encryption at rest."
  value       = module.kms.key_arn
}

output "sns_critical_topic_arn" {
  description = "SNS topic for CRITICAL alerts."
  value       = module.alerts.critical_topic_arn
}

output "sns_warning_topic_arn" {
  description = "SNS topic for WARNING alerts."
  value       = module.alerts.warning_topic_arn
}

output "kubeconfig_command" {
  description = "Command to merge this cluster into ~/.kube/config."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}
