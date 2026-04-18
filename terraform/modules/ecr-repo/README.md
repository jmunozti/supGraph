# Module: `ecr-repo`

ECR repository with image scanning, KMS encryption (optional), and an
opinionated lifecycle policy.

## Inputs

| Name | Default |
|---|---|
| `name` | — |
| `image_tag_mutability` | IMMUTABLE |
| `scan_on_push` | true |
| `kms_key_arn` | null (AES256) |
| `untagged_expire_days` | 7 |
| `max_image_count` | 30 |

## Outputs

`repository_url`, `repository_arn`, `repository_name`
