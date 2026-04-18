# SOC2 Control Map

This project implements Trust Services Criteria **Common Criteria (CC)** and
**Availability (A)** controls end-to-end. Each control lists where it's
enforced and how to audit it.

> **Note**: this is an engineering-level map of technical controls. SOC2
> compliance also requires organizational policies, access reviews, vendor
> management, and a qualified auditor — out of scope for this repo.

## CC4 — Monitoring Activities

| Sub-control | Implementation | Where |
|---|---|---|
| CC4.1 Evaluate & communicate deficiencies | CloudTrail multi-region + CloudWatch alarms → SNS (critical + warning) | [terraform/cloudtrail.tf](../terraform/cloudtrail.tf), [terraform/cloudwatch.tf](../terraform/cloudwatch.tf), [terraform/sns.tf](../terraform/sns.tf) |

## CC6 — Logical & Physical Access

| Sub-control | Implementation | Where |
|---|---|---|
| CC6.1 Least privilege | IRSA with `sub` + `aud` conditions, scoped inline policies | [terraform/modules/irsa/](../terraform/modules/irsa/), [terraform/iam.tf](../terraform/iam.tf) |
| CC6.1 Network isolation | Private subnets, NetworkPolicy restricting egress to Neo4j + DNS | [terraform/vpc.tf](../terraform/vpc.tf), [charts/supgraph/templates/networkpolicy.yaml](../charts/supgraph/templates/networkpolicy.yaml) |
| CC6.1 Pod Security | `runAsNonRoot`, `readOnlyRootFilesystem`, drop-all caps, seccomp `RuntimeDefault`, `automountServiceAccountToken: false` | [charts/supgraph/templates/job.yaml](../charts/supgraph/templates/job.yaml) |
| CC6.6 Protect external communications | `bolt+s://` (TLS) to Neo4j; ALB/NLB in public subnets only | [charts/supgraph/values.yaml](../charts/supgraph/values.yaml) |
| CC6.7 Restrict data transmission | TLS-only S3 bucket policies; KMS-encrypted transit via IAM conditions | [terraform/modules/audit-trail/main.tf](../terraform/modules/audit-trail/main.tf), [terraform/bootstrap/main.tf](../terraform/bootstrap/main.tf) |

## CC7 — System Operations

| Sub-control | Implementation | Where |
|---|---|---|
| CC7.1 Vulnerability management | Trivy scan (CRITICAL/HIGH = fail), Dependabot, uv.lock pinning, Checkov, tfsec | [.github/workflows/ci.yml](../.github/workflows/ci.yml) |
| CC7.2 Detection & monitoring | CloudTrail (multi-region, log-file validation), VPC Flow Logs, GuardDuty (EKS audit + malware), CloudWatch Logs retention = 7y for audit | [terraform/cloudtrail.tf](../terraform/cloudtrail.tf), [terraform/cloudwatch.tf](../terraform/cloudwatch.tf), [terraform/guardduty.tf](../terraform/guardduty.tf) |
| CC7.2 Structured audit trail | JSON-per-line application logs with `actor`, `event`, `outcome`, `checksum`, `duration_ms` | [src/supgraph/logging_setup.py](../src/supgraph/logging_setup.py) |
| CC7.3 Evaluate security events | Composite alarms (reduce noise), SNS critical vs warning topics | [terraform/cloudwatch.tf](../terraform/cloudwatch.tf), [terraform/sns.tf](../terraform/sns.tf) |

## CC8 — Change Management

| Sub-control | Implementation | Where |
|---|---|---|
| CC8.1 Authorize & document changes | PR reviews mandated, `uv lock --check` ensures no silent dep drift, CI runs on every push | [.github/workflows/ci.yml](../.github/workflows/ci.yml) |
| CC8.1 Supply-chain integrity | Multi-stage Docker with non-root user, SBOM (SPDX-JSON) via Syft, keyless Cosign signing | [Dockerfile](../Dockerfile), [.github/workflows/ci.yml](../.github/workflows/ci.yml) |
| CC8.1 Migration change auditing | `supgraph` records every schema change in `:_SchemaHistory` + emits an audit log event + Prometheus metric | [src/supgraph/engine.py](../src/supgraph/engine.py) |

## CC9 — Risk Mitigation

| Sub-control | Implementation | Where |
|---|---|---|
| CC9.1 Encryption at rest | KMS-CMK on S3 (state, CloudTrail), EBS, EKS secrets, Secrets Manager, Backup vault, DynamoDB | [terraform/kms.tf](../terraform/kms.tf) |
| CC9.1 Key rotation | `enable_key_rotation = true` | [terraform/kms.tf](../terraform/kms.tf) |
| CC9.2 Secret handling | Secrets Manager with data-event logging in CloudTrail; `NEO4J_PASSWORD` required at startup (no default); gitleaks in CI | [terraform/secrets.tf](../terraform/secrets.tf), [src/supgraph/config.py](../src/supgraph/config.py), [.gitleaks.toml](../.gitleaks.toml) |

## A1 — Availability

| Sub-control | Implementation | Where |
|---|---|---|
| A1.2 Redundancy | Multi-AZ (3 AZs default), NAT Gateway per AZ in prod, EKS node groups span all private subnets | [terraform/variables.tf](../terraform/variables.tf), [terraform/eks.tf](../terraform/eks.tf) |
| A1.2 Backups | AWS Backup vault with lock (immutable), daily schedule, 90-day retention, cross-vault copy | [terraform/backup.tf](../terraform/backup.tf) |
| A1.3 DR testing | `supgraph validate` in CI verifies state can be reconstructed from stored `specContents` + lockfile | [.github/workflows/ci.yml](../.github/workflows/ci.yml) |
| A1.2 Migration idempotency | Checksum + lock → safe retries, no partial apply on rerun | [src/supgraph/engine.py](../src/supgraph/engine.py) |

## Guardrails (preventive controls)

- **OPA policies** ([policies/kubernetes/](../policies/kubernetes/)) enforced in CI via `conftest` — reject manifests that miss `runAsNonRoot`, `readOnlyRootFilesystem`, resource limits, or use `:latest`.
- **Checkov** runs against `terraform/` — CIS AWS Benchmark + SOC2 framework.
- **tfsec** scans Terraform for misconfigurations.
- **Gitleaks** blocks commits containing secrets.
- **Trivy** fails the build on HIGH/CRITICAL CVEs.
- **Cosign** — only signed images should be pulled (Admission controller configured separately).

## Auditor quick-start

Queries a SOC2 auditor typically asks:

| Question | Where to look |
|---|---|
| "Show me the list of last 30 production changes" | `aws cloudtrail lookup-events --max-results 30` or CloudWatch log group `/aws/cloudtrail/*` |
| "Show me who applied this migration" | CloudWatch log group `/aws/eks/*/audit`, filter `event = "migration.apply"`. Each record has `actor`, `version`, `checksum`, `outcome`. |
| "Prove the encryption claim" | `aws kms describe-key --key-id <stack-key>` + `enable_key_rotation = true` |
| "Prove access is least-privilege" | `aws iam get-role --role-name supgraph-*-irsa` — sub + aud conditions scope it to one ServiceAccount |
| "Prove backups exist and are tested" | `aws backup list-recovery-points-by-backup-vault`; Backup vault lock is immutable |
| "Show me the alerting config" | `aws cloudwatch describe-alarms` → 7 alarms across 2 SNS topics |
