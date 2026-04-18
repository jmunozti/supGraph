# Module: `security-baseline`

Enables GuardDuty with S3 logs, EKS audit, and EBS malware protection.
Use this module once per account.

## Example

```hcl
module "security" {
  source = "./modules/security-baseline"
  tags   = local.common_tags
}
```
