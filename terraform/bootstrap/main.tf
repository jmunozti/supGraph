# ──────────────────────────────────────────────────────────────
# Bootstrap — creates the S3 bucket + DynamoDB table used as the
# remote backend for the main Terraform stack.
#
# State of THIS workspace lives locally (by design — chicken/egg).
# Run once per account:
#   cd terraform/bootstrap
#   terraform init
#   terraform apply
#
# Then uncomment the backend block in ../backend.tf and run
#   cd ..
#   terraform init -migrate-state
# ──────────────────────────────────────────────────────────────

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
  region = var.region
}

variable "state_bucket_name" {
  description = "Globally unique S3 bucket name for Terraform state."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.state_bucket_name))
    error_message = "state_bucket_name must be a valid S3 bucket name."
  }
}

variable "lock_table_name" {
  description = "DynamoDB table name for Terraform state locking."
  type        = string
  default     = "terraform-locks"
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
}

# ── KMS key for state encryption ─────────────────────────────

resource "aws_kms_key" "state" {
  description             = "Terraform remote state encryption"
  deletion_window_in_days = 30
  enable_key_rotation     = true
}

resource "aws_kms_alias" "state" {
  name          = "alias/terraform-state"
  target_key_id = aws_kms_key.state.id
}

# ── State bucket ─────────────────────────────────────────────

resource "aws_s3_bucket" "state" {
  bucket = var.state_bucket_name

  # Never `force_destroy = true` here — losing Terraform state is catastrophic.
  force_destroy = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.state.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    id     = "expire-noncurrent-versions"
    status = "Enabled"
    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }
}

# Block all plaintext HTTP requests.
data "aws_iam_policy_document" "state_tls_only" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.state.arn,
      "${aws_s3_bucket.state.arn}/*",
    ]
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = data.aws_iam_policy_document.state_tls_only.json
}

# ── DynamoDB lock table ──────────────────────────────────────

resource "aws_dynamodb_table" "locks" {
  name         = var.lock_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.state.arn
  }

  lifecycle {
    prevent_destroy = true
  }
}

# ── Outputs ──────────────────────────────────────────────────

output "state_bucket" {
  description = "Bucket name — paste into ../backend.tf"
  value       = aws_s3_bucket.state.id
}

output "lock_table" {
  description = "DynamoDB table — paste into ../backend.tf"
  value       = aws_dynamodb_table.locks.name
}

output "kms_key_arn" {
  description = "KMS key — paste into ../backend.tf"
  value       = aws_kms_key.state.arn
}
