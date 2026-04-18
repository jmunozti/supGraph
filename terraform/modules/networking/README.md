# Module: `networking`

Opinionated VPC with multi-AZ private + public subnets and optional VPC
Flow Logs streamed to CloudWatch. Subnets are tagged for EKS load-balancer
discovery when `cluster_tag_name` is set.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | string | — | Resource name prefix |
| `vpc_cidr` | string | — | VPC CIDR (`10.x.0.0/16` recommended) |
| `availability_zone_count` | number | 3 | 2-4 |
| `single_nat_gateway` | bool | false | Cost vs. HA |
| `cluster_tag_name` | string | "" | When set, tags subnets for EKS |
| `enable_flow_logs` | bool | true | |
| `flow_logs_retention_days` | number | 365 | |
| `flow_logs_kms_key_arn` | string | null | Encrypt log group with this key |
| `tags` | map(string) | {} | |

## Outputs

`vpc_id`, `vpc_cidr`, `private_subnet_ids`, `public_subnet_ids`, `azs`, `flow_log_group_arn`
