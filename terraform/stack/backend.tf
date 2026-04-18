# Remote state — populated after running `terraform/bootstrap`.
# Leave the `terraform { backend ... }` block commented until the bucket
# and lock table exist; then uncomment, fill in, and run
# `terraform init -migrate-state`.
#
# Example:
#
# terraform {
#   backend "s3" {
#     bucket         = "supgraph-tfstate-123456789012"
#     key            = "supgraph/dev/terraform.tfstate"
#     region         = "us-east-1"
#     dynamodb_table = "terraform-locks"
#     encrypt        = true
#     kms_key_id     = "arn:aws:kms:us-east-1:123456789012:key/abc-..."
#   }
# }
