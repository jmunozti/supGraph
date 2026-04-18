# Comparison with other Neo4j migration tools

| Feature | `supgraph` | liquibase-neo4j | Bash scripts | Flyway |
|---|---|---|---|---|
| Cypher-native | ✔ | ✔ | ✔ | ✖ (SQL only) |
| Kubernetes-first | ✔ (Helm, Argo hooks) | ✖ (JVM JAR) | ✖ | ✖ |
| Distributed lock | ✔ (own, no APOC needed) | ✖ | ✖ | ✔ (SQL lock table) |
| Checksum drift detection | ✔ | ✔ (XML-based) | ✖ | ✔ |
| GitOps-native | ✔ (`argocd.argoproj.io/sync-wave`) | ✖ | ✖ | ✖ |
| Prometheus metrics | ✔ | ✖ | ✖ | ✖ |
| Idempotent re-run | ✔ | ✔ | usually ✖ | ✔ |
| Dry-run | ✔ | ✔ | varies | ✔ |
| Target version | ✔ | ✔ | ✖ | ✔ |
| Supports DDL (constraints, indexes) | ✔ | ✔ | ✔ | N/A |
| Setup overhead | `pip install`, or one Helm install | JVM + `liquibase.properties` + XML changelogs | varies | Java + DB driver |
| Binary size | ~15 MB Python image | ~200 MB JVM image | 0 | ~150 MB |

## When to pick which

- **`supgraph`** — you run Neo4j on Kubernetes and manage it with ArgoCD or FluxCD. You want drift detection, distributed locking, and metrics without running a JVM.
- **liquibase-neo4j** — you already have a Liquibase-centric org and prefer XML changelogs. You're okay with JVM operational overhead.
- **Bash scripts** — only viable for very small deployments with no cluster rollouts. Fragile and not recommended.
- **Flyway** — you're on SQL, not Neo4j. This comparison is here for completeness.
