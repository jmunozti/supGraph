# Module: `audit-trail`

Opinionated CloudTrail setup for SOC2:
- Multi-region, global events, log-file validation
- Encrypted S3 bucket (KMS) with lifecycle (IA → Glacier → expiry)
- TLS-only bucket policy
- CloudWatch Logs streaming with retention
- Secrets Manager data events captured

## Usage
```hcl
module "audit_trail" {
  source = "./modules/audit-trail"

  name        = "supgraph-dev"
  kms_key_arn = module.kms.key_arn
  tags        = local.common_tags
}
```
