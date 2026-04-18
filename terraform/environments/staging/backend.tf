# Uncomment after running terraform/bootstrap once to create the state bucket.
#
# terraform {
#   backend "s3" {
#     bucket         = "supgraph-tfstate-123456789012"
#     key            = "supgraph/staging/terraform.tfstate"
#     region         = "us-east-1"
#     dynamodb_table = "terraform-locks"
#     encrypt        = true
#   }
# }
