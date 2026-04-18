# Module: `kms-stack`

Stack-wide KMS key with rotation and an opinionated policy that grants the
usual AWS service principals (CloudWatch Logs, AWS Backup) the permissions
they need — without opening the key to the whole account.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | string | — | Alias (no `alias/` prefix) |
| `region` | string | — | Used in the CloudWatch Logs ArnEquals condition |
| `description` | string | "Stack-wide encryption key" | |
| `allow_cloudwatch_logs` | bool | true | |
| `allow_aws_backup` | bool | true | |
| `deletion_window_in_days` | number | 30 | |
| `tags` | map(string) | {} | |

## Outputs

- `key_id`, `key_arn`, `alias_name`
