# Architecture

## Components

### 1. CLI (`supgraph.cli`)
Click-based entry point. Each subcommand is a thin wrapper around the `Engine`.

### 2. Engine (`supgraph.engine`)
- `plan()` — diff on-disk migrations against `:_SchemaHistory`; categorize each version as `applied`, `pending`, `missing`, or `checksum_mismatch`.
- `up()` — apply pending migrations inside a `MigrationLock`, record each outcome.
- `validate()` — surface only problematic entries (for CI).
- `down()` — remove a history entry (manual rollback surface; does **not** undo the schema change).

### 3. History (`supgraph.history`)
Stores each applied migration as a `:_SchemaHistory` node:

```cypher
CREATE CONSTRAINT unique_schema_history_version IF NOT EXISTS
FOR (h:_SchemaHistory) REQUIRE h.version IS UNIQUE;

MERGE (h:_SchemaHistory {version: $version})
  SET h.name = $name,
      h.checksum = $checksum,
      h.installedAt = datetime(),
      h.executionMs = $executionMs,
      h.success = $success
```

### 4. Lock (`supgraph.lock`)
A singleton `:_SchemaLock` node with UNIQUE constraint on `id`. `MERGE` + conditional `SET` gives us **atomic acquire**. Lock carries a `holder` (hostname:pid:uuid) and `expiresAt`; after TTL, another holder can steal it.

Why not APOC's `apoc.lock`? It works at the **procedure call** level — scoped to a single Cypher query. We need a lock that survives across multiple queries (the whole migration run), so we rolled our own using the uniqueness constraint.

### 5. Migration parsing (`supgraph.migration`)
- `V<version>__<name>.cypher` regex match.
- SHA-256 checksum, normalized for line endings.
- `split_statements()` — aware of `//` comments, `/* */` comments, and string literals (`'`, `"`, backticks).

### 6. Metrics (`supgraph.metrics`)
Prometheus counters + histogram. Started only if `NEO4J_METRICS_PORT` is set, so the CLI stays silent by default.

## Execution model

Inside `Engine.up()`:

1. **Bootstrap** — ensure history + lock constraints exist.
2. **Plan** — compute the diff.
3. **Abort** if any entry is `missing` or `checksum_mismatch`. (Safer than proceeding past drift.)
4. **Acquire lock** — blocks up to `NEO4J_LOCK_TIMEOUT_S`.
5. **For each pending** — `split_statements` → run each in its own session → record success, or record failure and raise.
6. **Release lock** — always, via context manager.

Each statement runs in an **implicit transaction** (`session.run`). That means:
- If a single statement fails, only that statement is rolled back — not the whole migration.
- The history entry records `success: false`, so `validate` can surface it.
- DDL (constraints, indexes) is never transactional in Neo4j, period — that's a Neo4j limitation.

## GitOps integration

### ArgoCD

```yaml
annotations:
  argocd.argoproj.io/hook: PreSync
  argocd.argoproj.io/sync-wave: "-1"
```

- `PreSync` tells Argo to run this Job **before** the regular Sync phase.
- `sync-wave: "-1"` gives us a negative wave number so we always run first.
- `syncPolicy.selfHeal: false` is critical — we never want Argo to auto-rerun a migration Job.

### Helm

```yaml
"helm.sh/hook": pre-install,pre-upgrade
"helm.sh/hook-weight": "-5"
```

For teams not on ArgoCD, the same chart works as a Helm hook.

## Failure modes

| Scenario | What happens |
|---|---|
| Cypher syntax error in migration | Job exits non-zero → Argo marks PreSync failed → Sync never starts. History records `success: false`. |
| Lock timeout | CLI exits with `LockError`. Argo retries according to its retry policy. |
| Checksum drift (someone edited an applied migration) | `validate` fails. CI blocks the PR. |
| Pod killed mid-migration | Lock TTL (`NEO4J_LOCK_TIMEOUT_S` + 300s by default) ensures another pod can take over. Already-applied statements are not re-run because each migration is recorded on completion. |
| Migration applied on one cluster but not another | `status` shows the drift explicitly: `applied` in one, `pending` in the other. |

## Why not just a bash script?

- **Idempotency** — checksum + schema history means reruns are safe.
- **Concurrency** — distributed lock prevents N-replicas-racing during blue/green.
- **Observability** — Prometheus metrics show migration duration trends over time.
- **Drift detection** — CI fails if someone tries to edit a migration that's already in production.
- **GitOps-native** — ArgoCD hooks compose naturally; rollback = `git revert`.
