output "cluster_name" {
  value = module.stack.cluster_name
}

output "cluster_endpoint" {
  value = module.stack.cluster_endpoint
}

output "kubeconfig_command" {
  value = module.stack.kubeconfig_command
}

output "ecr_repository_url" {
  value = module.stack.ecr_repository_url
}

output "sns_critical_topic_arn" {
  value = module.stack.sns_critical_topic_arn
}
