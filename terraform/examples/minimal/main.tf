# Minimal example — smallest configuration that Terraform will accept.
# Uses all defaults from the root module.

terraform {
  required_version = "~> 1.9"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.50"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "stack" {
  source = "../../stack"
}
