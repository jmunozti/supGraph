locals {
  name_prefix = "${var.name}-${var.environment}"

  common_tags = merge(
    {
      Project     = var.name
      Environment = var.environment
      ManagedBy   = "terraform"
      Stack       = "supgraph"
    },
    var.additional_tags,
  )

  migrator_service_account = {
    namespace = "neo4j"
    name      = "supgraph"
  }
}
