# Terraform modules

Opinionated, single-responsibility modules used by the root stack.

## Module catalog

| Module | Purpose | Depends on |
|---|---|---|
| [`kms-stack`](./kms-stack/) | Stack-wide CMK with rotation + service policies | — |
| [`networking`](./networking/) | VPC + multi-AZ subnets + flow logs | `kms-stack` (optional) |
| [`ecr-repo`](./ecr-repo/) | ECR repository with lifecycle + scanning | `kms-stack` (optional) |
| [`eks-platform`](./eks-platform/) | EKS cluster + managed node group + add-ons | `networking`, `kms-stack` |
| [`irsa`](./irsa/) | IAM role bound to a K8s ServiceAccount (IRSA) | `eks-platform` (outputs) |
| [`alerts`](./alerts/) | Two-tier SNS topics (critical + warning) | `kms-stack` |
| [`backup`](./backup/) | AWS Backup vault + plan + selection + lock | `kms-stack` |
| [`security-baseline`](./security-baseline/) | GuardDuty (S3 + EKS audit + malware) | — |
| [`audit-trail`](./audit-trail/) | CloudTrail multi-region + log-file validation | `kms-stack` |
| [`observability`](./observability/) | CloudWatch log groups + low-noise alarms | `kms-stack`, `alerts` |

## Design principles

1. **Single responsibility** — one module = one concern. Don't wrap the whole stack in a mega-module.
2. **Explicit provider composition** — modules never declare providers; the root passes them in.
3. **Typed inputs with validation** — regex, bounds, enums where it adds signal.
4. **Every output has a `description`** — auditor-friendly.
5. **Opinionated defaults** — SOC2-friendly out of the box (KMS, retention, non-root, etc).
6. **No hardcoded names** — every resource name is derived from a `name` input.
7. **Versioned** — `required_version = "~> 1.9"` and provider versions pinned with `~>`.
8. **Readable** — each module has a README with example usage.

## Adding a new module

```
modules/my-module/
├── README.md        # inputs/outputs table, example
├── versions.tf      # required_version + required_providers
├── variables.tf     # typed + validated
├── main.tf          # resources
└── outputs.tf       # with descriptions
```

## Testing a module

From the module directory:
```bash
terraform init -backend=false
terraform validate
tflint
tfsec .
```

End-to-end tests live in the root `terraform/` via `terraform plan` against
a dedicated test AWS account (wire via Terratest or `terraform test`).
