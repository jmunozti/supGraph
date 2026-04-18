# Blue-green deployment

This stack uses **Argo Rollouts** for blue-green at the application layer, not
Terraform. Rationale: Kubernetes is where the app runs, where traffic is
shifted, and where Prometheus observes. Doing it at the Terraform layer would
mean destroying + recreating EKS clusters per release, which is wasteful.

## How it works

```
               ┌─────────────────┐
               │   ArgoCD watch  │
               └────────┬────────┘
                        │
     Developer          │   1. git push bumps
     pushes image ─────►│      rollout image tag
     tag in git         │
                        ▼
               ┌─────────────────┐
               │  Argo Rollouts  │
               │    Controller   │
               └────┬────────┬───┘
                    │        │
           2. new   │        │
           ReplicaSet        │
           (preview)         │
                    │        │
                    ▼        ▼
            ┌──────────┐  ┌──────────┐
            │ demo-app │  │ demo-app │
            │  -v1.0   │  │  -v1.1   │
            │ (active) │  │(preview) │
            └────┬─────┘  └────┬─────┘
                 │             │
           ┌─────┴─────┐  ┌────┴────┐
           │ demo-app  │  │demo-app │
           │  Service  │  │ preview │
           │ (traffic) │  │Service  │
           └───────────┘  └─────────┘

  3. Engineer smoke-tests preview
  4. prePromotionAnalysis queries Prometheus — p99 ≤ 250ms, 5xx ≤ 1%
  5. Pass → `kubectl argo rollouts promote demo-app` (human gate)
  6. Active Service flips to v1.1 atomically
  7. postPromotionAnalysis confirms real-traffic metrics stay clean
  8. v1.0 held warm for 10 min → `rollouts undo` reverts in seconds
```

## Files

| File | Purpose |
|---|---|
| [gitops/apps/argo-rollouts.yaml](../gitops/apps/argo-rollouts.yaml) | Install the Argo Rollouts controller (HA: 2 replicas, metrics on, dashboard on) |
| [gitops/apps/demo-app.yaml](../gitops/apps/demo-app.yaml) | ArgoCD Application syncing the demo app's Kustomize dir |
| [gitops/apps/demo-app/rollout.yaml](../gitops/apps/demo-app/rollout.yaml) | The `Rollout` CRD — strategy = `blueGreen`, autoPromotion = false |
| [gitops/apps/demo-app/services.yaml](../gitops/apps/demo-app/services.yaml) | `demo-app` (active) + `demo-app-preview` (smoke) Services |
| [gitops/apps/demo-app/analysis-template.yaml](../gitops/apps/demo-app/analysis-template.yaml) | Prometheus-backed gate: error rate ≤ 1% + p99 < 250ms |

## Operator workflow

```bash
# 1. Trigger a rollout by bumping the image tag in git.
#    ArgoCD picks up the change; Argo Rollouts creates the preview ReplicaSet.

# 2. Port-forward the preview Service to smoke-test.
kubectl -n demo port-forward svc/demo-app-preview 8081:80

# 3. Watch the rollout.
kubectl argo rollouts get rollout demo-app --watch

# 4. Promote when ready.
kubectl argo rollouts promote demo-app

# 5. If anything regresses after promotion, undo within 10 minutes.
kubectl argo rollouts undo demo-app
```

## Why blue-green over canary (for this app)

| Canary | Blue-green | For us |
|---|---|---|
| Gradual % traffic shift | All-or-nothing | We **need** deterministic DB query behaviour — split traffic = split schema assumptions |
| Requires traffic-splitting mesh (Istio / NGINX + weights) | Two Services, one selector swap | Simpler infra |
| Longer tail of shared-state risk | Preview fully isolated via separate Service | Cleaner rollback |
| Good for stateless read-mostly APIs | Good for anything consuming a single-writer DB | Neo4j = single writer |

## Why not blue-green at the Terraform level?

You could create `environments/prod-blue/` and `environments/prod-green/`
(entire parallel EKS clusters) and cut traffic at the Route53 / ALB level.
Anton Babenko writes this up as the "immutable infra" pattern.

**When to do it:**
- Major version bumps of EKS / Kubernetes
- Breaking changes in the VPC/networking layer
- Compliance cutover (e.g. moving prod into a new AWS account)

**When not to do it (= most of the time):**
- Day-to-day app releases — use Argo Rollouts
- Minor infra changes — `terraform apply` with `moved` blocks handles them

For this project: Argo Rollouts for apps, one prod stack in Terraform, one
prod Neo4j. Blue-green at the infra tier only if we're changing something
load-bearing that can't be done in-place.

## SOC2 mapping

| Control | How this helps |
|---|---|
| **CC8.1** (change management) | Every promotion is a deliberate human step; `autoPromotionEnabled: false` |
| **CC7.3** (security event evaluation) | `prePromotionAnalysis` queries Prometheus for error rate + latency — promotes only on green |
| **A1.2** (availability) | Fast rollback via `rollouts undo`; old ReplicaSet stays warm 10 min |
| **CC4.1** (audit) | Argo Rollouts events are captured in the cluster audit log and GitOps commits |
