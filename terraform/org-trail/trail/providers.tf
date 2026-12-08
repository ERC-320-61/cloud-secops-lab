############################################################
# Organization CloudTrail trail — Management account (D-025, Phase 2A.4)
#
# Persistent root. Applied with the Management AdministratorAccess profile,
# after terraform/org-trail/log-bucket/ in Security (D-018: one-directional
# inputs) and after CloudTrail trusted access is enabled in AWS Organizations.
#
# The account guard makes the provider refuse to operate in any account other
# than var.expected_account_id (Management), supplied from the Git-ignored
# .env.local as TF_VAR_expected_account_id. No account ID is committed.
#
# Versions follow D-026 and the HCSEC-2026-64 freeze: do not change them.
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
      Purpose   = "org-trail"
      Lifecycle = "persistent"
      ManagedBy = "terraform"
    }
  }
}
