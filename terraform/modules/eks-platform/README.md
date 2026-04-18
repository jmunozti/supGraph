# Module: `eks-platform`

Thin wrapper over `terraform-aws-modules/eks/aws` with opinionated
defaults for SOC2:
- IRSA enabled
- Control-plane logging to CloudWatch (api, audit, authenticator, controllerManager, scheduler)
- KMS-encrypted EBS volumes on nodes
- KMS-encrypted cluster secrets
- AWS-managed add-ons (CoreDNS, kube-proxy, VPC CNI, EBS CSI)

## Example

```hcl
module "eks" {
  source = "./modules/eks-platform"

  cluster_name = "supgraph-dev"
  vpc_id       = module.networking.vpc_id
  subnet_ids   = module.networking.private_subnet_ids
  kms_key_arn  = module.kms.key_arn

  node_group = {
    instance_types = ["t3.medium"]
    min_size       = 1
    max_size       = 3
    desired_size   = 2
    labels         = { role = "general" }
    tags           = { Backup = "daily" }
  }
}
```
