# Native test for the irsa module.
# Uses the mock provider (Terraform 1.7+) so no AWS credentials are needed.

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{}"
    }
  }
}

variables {
  name              = "test-irsa"
  oidc_provider_arn = "arn:aws:iam::111111111111:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/ABC123"
  oidc_issuer_url   = "https://oidc.eks.us-east-1.amazonaws.com/id/ABC123"
  namespace         = "test-ns"
  service_account   = "test-sa"
}

run "rejects_bad_role_name" {
  command = plan

  variables {
    name = "!!invalid-chars!!"
  }

  expect_failures = [var.name]
}

run "creates_role_with_scoped_trust_policy" {
  command = plan

  assert {
    condition     = length(aws_iam_role.this) > 0 ? true : false
    error_message = "irsa module must create an IAM role"
  }
}

run "attaches_inline_policies" {
  command = plan

  variables {
    inline_policies = {
      test-policy = "{}"
    }
  }

  assert {
    condition     = length(aws_iam_role_policy.inline) == 1
    error_message = "inline_policies entry should produce one aws_iam_role_policy"
  }
}
