# supGraph

> Production-ready toolkit for running **Neo4j on AWS EKS** — 10 Terraform modules, GitOps Cypher migrations with drift detection, blue-green app rollouts, SOC 2 controls, and a zero-install demo.

**Status: Work in progress** — the full stack is built and validated locally; it has **not yet been deployed or end-to-end tested on a live AWS account**.

What's done:
- 10 Terraform modules written and validated (`terraform validate` + `terraform test` with `mock_provider`)
- Three environments (`dev`, `staging`, `prod`) with isolated state backends
- Cross-variable validation enforcing prod HA (min 2 nodes, ≥7-day backups, no single NAT, at least one critical subscription)
- Python migration CLI (`supgraph`) with distributed lock, checksum drift detection, structured audit log (32 unit + 6 integration tests)
- Helm chart with NetworkPolicy, `runAsNonRoot`, `readOnlyRootFilesystem`, IRSA-ready ServiceAccount
- Argo Rollouts blue-green with Prometheus analysis gate (5xx ≤ 1%, p99 < 250ms)
- SOC 2 controls wired (KMS CMK + rotation, CloudTrail multi-region, VPC Flow Logs, GuardDuty on EKS, AWS Backup with vault lock)
- CI/CD with 10 parallel jobs (Trivy, Syft SBOM, Cosign keyless signing, SonarQube, OPA conftest)
- Multi-stage Docker image (~130 MB) with `uv`, non-root user, pinned via `uv.lock`
- Zero-install demo: `./demo.sh` runs the full flow on a host with only Docker

What's next:
- AWS account setup and live `terraform apply` into dev
- End-to-end testing on a real EKS cluster with multi-replica migrator races
- Screenshots of Grafana dashboards, Argo Rollouts UI, and CloudWatch alarms
- Cost breakdown per environment

supGraph is the **graph-database ops toolkit** in the `sup*` family — complementing **supDB** (relational), **supK8s** (platform), and **supSec** (DevSecOps). The migrator is the core; the repo also ships the infrastructure, deployment, observability, and compliance wiring to run it in production.

## Architecture

![Architecture](docs/architecture.png)

## Why This Project

Neo4j has no transactional DDL. A migration that fails halfway — create a constraint, then an index, then a data backfill — leaves you in an inconsistent state with no rollback. Flyway and Liquibase don't speak Cypher natively; `liquibase-neo4j` exists but struggles on Kubernetes; most teams end up with brittle bash scripts.

supGraph closes that gap **end-to-end**:

- **10 Terraform modules** — KMS, VPC, EKS, ECR, IRSA, Alerts, Backup, Security-baseline, Audit-trail, Observability
- **SOC 2 ready** — 7-year audit retention, immutable backup vault lock, KMS rotation, GuardDuty on EKS audit logs, NetworkPolicy, Pod Security Standards (restricted)
- **Three environments** — `dev` (single NAT, 1 node, 7d backup), `staging` (3 AZ, 2 nodes), `prod` (3 AZ, 3+ nodes, PagerDuty, 7y retention)
- **Remote state** — S3 + KMS + DynamoDB locking, separate state per environment
- **High availability (prod)** — NAT per AZ, EBS encrypted with customer CMK, EKS cluster secrets encrypted, managed node group spread across AZs
- **Security** — IRSA with `sub` + `aud` OIDC conditions, TLS-only S3 bucket policies, Secrets Manager data-event logging, signed container images via Cosign
- **Observability** — low-noise CloudWatch alarms (symptoms not resources), two-tier SNS (critical → PagerDuty, warning → Slack), composite alarms gate multi-signal checks
- **Supply chain** — Trivy + Checkov + tfsec scans fail the build on HIGH/CRITICAL, SBOM (SPDX-JSON) via Syft, Cosign keyless signing on every image
- **Blue-green** — Argo Rollouts with preview ReplicaSet, Prometheus-gated promotion, 10-minute undo window

## The CLI

**supGraph** — apply Cypher migrations to Neo4j idempotently, with drift detection and a distributed lock so multi-replica K8s rollouts don't race.

| Layer | Technology |
|---|---|
| CLI | Python 3.12 + Click + `uv` |
| Driver | Neo4j Python driver 5.x |
| Lock | `:_SchemaLock` node with UNIQUE constraint + TTL + jitter |
| History | `:_SchemaHistory` nodes with checksum (Flyway-style) |
| Observability | Prometheus metrics + structured JSON audit log |
| K8s integration | Helm chart with ArgoCD `PreSync` / sync-wave `-1` |

```bash
supgraph up          # apply pending migrations (takes distributed lock)
supgraph status      # show applied / pending / drift
supgraph validate    # exit non-zero on checksum drift (CI gate)
supgraph new <name>  # scaffold a V000N__<name>.cypher
supgraph down <ver>  # remove a version from history (manual rollback surface)
```

## AWS Services

| Service | Module | Purpose |
|---|---|---|
| **EKS** | `modules/eks-platform` | Kubernetes 1.30, managed node groups, OIDC, KMS secrets encryption, control-plane audit logs |
| **VPC** | `modules/networking` | Public / private subnets per AZ, NAT per AZ (prod), VPC Flow Logs |
| **ECR** | `modules/ecr-repo` | Immutable tags, scan-on-push, lifecycle (expire untagged >7d, keep last 30) |
| **KMS** | `modules/kms-stack` | Stack-wide CMK with rotation + policies for Logs / Backup |
| **IRSA** | `modules/irsa` | IAM role bound to a K8s ServiceAccount via `sub` + `aud` OIDC conditions |
| **SNS + CloudWatch** | `modules/alerts` + `modules/observability` | Critical + warning topics (KMS-encrypted), low-noise alarms, composite gates |
| **AWS Backup** | `modules/backup` | Daily schedule, vault lock (immutable), 90-day retention, cold storage lifecycle |
| **GuardDuty** | `modules/security-baseline` | S3 logs + EKS audit + EBS malware scanning |
| **CloudTrail** | `modules/audit-trail` | Multi-region, log-file validation, data-plane events for Secrets Manager |
| **Secrets Manager** | (root) | Neo4j credentials, KMS-encrypted, 7-day recovery window |
| **DynamoDB** | `bootstrap/` | Terraform state locking |
| **S3** | `bootstrap/` + CloudTrail | Remote state + audit archive, versioning, TLS-only, lifecycle to Glacier |

## Dev vs Staging vs Prod

| | Dev | Staging | Prod |
|--|-----|---------|------|
| AZs | 2 | 3 | 3 |
| Nodes | 1 × t3.small | 2 × t3.medium | 3+ × m6i.large |
| NAT Gateway | 1 shared | per AZ | per AZ |
| Backup retention | 7 days | 30 days | 365 days |
| Log retention | 30 days | 90 days | 2557 days (7y audit) |
| Alerts | none | Slack warning | PagerDuty critical + Slack warning |
| VPC CIDR | 10.10.0.0/16 | 10.20.0.0/16 | 10.30.0.0/16 |

Prod enforces these via **cross-variable validation** in `stack/variables.tf` — `terraform plan` fails if you try to apply a prod config with a single NAT, backup < 7 days, or min nodes < 2.

## Prerequisites

- **Docker** — that's it for the demo. Everything else runs inside the dev container.
- An AWS account with IAM credentials (only for the *live* deployment — the demo is local).

## Usage

### 30-second demo (zero install)

```bash
git clone https://github.com/jmunozti/supGraph && cd supGraph
./demo.sh
```

Spins up Neo4j in Docker, builds the migrator, applies the 3 example migrations, validates drift detection, and exits. Browse the graph at http://localhost:7474 (user `neo4j`, password `testpassword123`).

Other `demo.sh` subcommands:

```bash
./demo.sh shell    # dev shell with terraform/helm/uv/kubectl/conftest/tflint/tfsec preinstalled
./demo.sh clean    # teardown
./demo.sh help
```

### Deploy to AWS (not yet tested end-to-end)

```bash
# 1. Create the Terraform state bucket (one-time per account).
cd terraform/bootstrap
terraform init && terraform apply

# 2. Pick an environment and deploy.
cd ../environments/dev
terraform init && terraform apply

# 3. Point kubectl at the new cluster.
aws eks update-kubeconfig --region us-east-1 --name neo4j-migrator-dev

# 4. Install the migrator Helm chart.
helm install supgraph charts/supgraph --namespace neo4j --create-namespace
```

### All make targets

```bash
make help              # discovery — all targets with descriptions
make install           # uv sync + install the CLI
make test              # unit + integration tests (requires Neo4j)
make lint              # ruff + mypy
make tf-validate       # validate stack + 3 envs + 2 examples
make tf-test           # terraform test (native + mock_provider)
make tf-plan ENV=dev   # plan a specific environment
make docker-build      # build the migrator image
make helm-lint         # lint + template the Helm chart
make ci                # everything CI runs (locally, no Neo4j)
```

## CI/CD

Every push runs **10 parallel jobs** with quality gates:

| Job | What it does |
|---|---|
| `lint` | ruff check + mypy via uv |
| `lockfile-up-to-date` | `uv lock --check` — fails on dep drift |
| `gitleaks` | Secret scanning with custom allowlist |
| `test-migrations` | Full pytest against real Neo4j 5.22 service |
| `checksum-drift-check` | End-to-end: apply → mutate → expect `validate` to fail |
| `helm-lint` | `helm lint` + `helm template` renders clean |
| `k8s-policy` | OPA `conftest` against rendered manifests (reject missing `runAsNonRoot`, limits, `:latest`, etc.) |
| `docker` | Build + Trivy scan + Syft SBOM + Cosign keyless sign |
| `terraform-validate` | fmt + init + validate for every stack/env/example (matrix) |
| `terraform-test` | Native `terraform test` with `mock_provider` |
| `terraform-security` | tfsec + Checkov (CIS + SOC 2 framework) |
| `sonar` | SonarQube code quality gate |

Failing any one blocks the `all-green` aggregator and the merge.

## Project Structure

```
supGraph/
├── src/supgraph/                 # Python migration CLI
│   ├── cli.py                    # Click entrypoint
│   ├── commands/                 # one file per subcommand (Command pattern)
│   ├── engine.py                 # orchestrator — Protocol-based DI
│   ├── history.py                # :_SchemaHistory repository
│   ├── lock.py                   # :_SchemaLock with TTL + jitter
│   ├── migration.py              # parse + checksum + statement splitter
│   ├── protocols.py              # HistoryRepository, LockProvider, StatementExecutor
│   ├── logging_setup.py          # structured JSON audit events
│   └── metrics.py                # Prometheus counters + histogram
├── terraform/
│   ├── modules/                  # 10 reusable modules
│   ├── stack/                    # composition + variables + terraform test
│   ├── environments/
│   │   ├── dev/                  # 2 AZ, single NAT, 1 node, 7d backup
│   │   ├── staging/              # 3 AZ, 2 nodes, 30d backup
│   │   └── prod/                 # 3 AZ, 3+ nodes, PagerDuty, 7y retention
│   ├── examples/                 # minimal + complete usage examples
│   └── bootstrap/                # S3 state bucket + DynamoDB lock (run once)
├── charts/supgraph/              # Helm chart — Job, ConfigMap, NetworkPolicy, SA
├── gitops/                       # ArgoCD Applications
│   ├── apps/argo-rollouts.yaml   # blue/green controller
│   ├── apps/demo-app.yaml        # demo app with blueGreen rollout
│   ├── apps/supgraph.yaml        # the migrator (PreSync hook)
│   ├── apps/monitoring.yaml      # kube-prometheus-stack
│   └── apps/neo4j.yaml           # Neo4j via Helm
├── policies/kubernetes/          # OPA policies (enforced by conftest in CI)
├── docker/dev/                   # devcontainer (uv + TF + Helm + kubectl + conftest + tflint + tfsec)
├── docs/
│   ├── architecture.png          # this diagram
│   ├── ARCHITECTURE.md           # internal design
│   ├── BLUE_GREEN.md             # Argo Rollouts walkthrough
│   ├── COMPARISON.md             # vs Flyway / Liquibase / bash
│   └── SOC2.md                   # control-to-file map (CC4, CC6, CC7, CC8, CC9, A1)
├── examples/migrations/          # V0001, V0002, V0003 — sample Cypher files
├── scripts/                      # dev-neo4j.sh, smoke-test.sh
├── tests/                        # 32 unit + 6 integration tests
├── .github/workflows/ci.yml      # 10 parallel CI jobs
├── Dockerfile                    # multi-stage prod image (~130 MB)
├── docker-compose.demo.yml       # Neo4j + migrator + dev shell
├── demo.sh                       # zero-install entry point
└── Makefile                      # 26 targets
```

## License

MIT
