# Module: `observability`

Log groups (application + audit) and low-noise CloudWatch alarms wired to
SNS topics from the `alerts` module.

Design principles:
- alert on **symptoms** (service down) not **resources** (CPU > 80%)
- `treat_missing_data = "notBreaching"` unless absence IS the signal
- composite alarm collapses multi-signal checks
- two tiers: `critical` pages, `warning` routes to Slack

## Example

```hcl
module "observability" {
  source = "./modules/observability"

  name              = "supgraph-dev"
  kms_key_arn       = module.kms.key_arn
  cluster_name      = module.eks.cluster_name
  backup_vault_name = module.backup.vault_name
  node_group_min_size = 1

  critical_topic_arn = module.alerts.critical_topic_arn
  warning_topic_arn  = module.alerts.warning_topic_arn

  tags = local.common_tags
}
```
