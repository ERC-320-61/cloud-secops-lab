############################################################
# Per-account Terraform state backend — bootstrap root (D-026)
#
# Applied ONCE per AWS account with an administrator session for that account.
# It creates that account's S3 state bucket, then moves its own state into the
# bucket it created. See README.md in this directory for the exact procedure.
#
# The account guard below makes the provider refuse to operate in any account
# other than var.expected_account_id, which the operator supplies from the
# Git-ignored .env.local as TF_VAR_expected_account_id. No account ID is
# committed to source.
#
# Terraform >= 1.10 is required for S3 native state locking (use_lockfile).
# CI and the operator use 1.17.2 (see /.terraform-version).
############################################################

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.57.0"
    }
  }
}

provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.expected_account_id]

  default_tags {
    tags = {
      Project   = "cloudguard"
      Purpose   = "terraform-state"
      Lifecycle = "persistent"
      ManagedBy = "terraform"
    }
  }
}
