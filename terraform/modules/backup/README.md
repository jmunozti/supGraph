# Module: `backup`

AWS Backup vault + plan + tag-driven selection. Vault lock is configured
for immutability (SOC2 A1.2).

Resources tagged `Backup = "daily"` (configurable) are captured by the
daily schedule.

## Example

```hcl
module "backup" {
  source         = "./modules/backup"
  name           = "supgraph-dev"
  kms_key_arn    = module.kms.key_arn
  retention_days = 90
  tags           = local.common_tags
}
```
