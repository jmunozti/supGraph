# Module: `alerts`

Two-tier SNS topics (`critical` + `warning`) with KMS encryption, CloudWatch
publish permissions, and typed subscription lists.

## Example

```hcl
module "alerts" {
  source = "./modules/alerts"
  name   = "supgraph-dev"
  kms_key_id = module.kms.key_id

  critical_subscriptions = [
    { protocol = "https", endpoint = "https://events.pagerduty.com/..." },
  ]
  warning_subscriptions = [
    { protocol = "https", endpoint = "https://hooks.slack.com/..." },
  ]
}
```
