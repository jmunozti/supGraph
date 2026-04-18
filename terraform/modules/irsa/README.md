# Module: `irsa`

Creates an IAM role scoped to a single Kubernetes ServiceAccount via IRSA
(IAM Roles for Service Accounts). Enforces both `sub` and `aud` conditions
so only the intended pod can assume it.

## Usage

```hcl
module "migrator_irsa" {
  source = "./modules/irsa"

  name              = "supgraph-irsa"
  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_issuer_url   = module.eks.cluster_oidc_issuer_url
  namespace         = "neo4j"
  service_account   = "supgraph"

  inline_policies = {
    read-neo4j-secret = data.aws_iam_policy_document.read_secret.json
  }

  tags = local.common_tags
}
```

## Inputs

| Name | Type | Required | Description |
|---|---|---|---|
| `name` | string | ✔ | IAM role name |
| `oidc_provider_arn` | string | ✔ | From `module.eks.oidc_provider_arn` |
| `oidc_issuer_url` | string | ✔ | From `module.eks.cluster_oidc_issuer_url` |
| `namespace` | string | ✔ | K8s namespace |
| `service_account` | string | ✔ | K8s ServiceAccount name |
| `policy_arns` | list(string) | | Managed policies to attach |
| `inline_policies` | map(string) | | name → policy JSON |
| `tags` | map(string) | | |

## Outputs

- `role_arn` — annotate on the ServiceAccount
- `role_name`
