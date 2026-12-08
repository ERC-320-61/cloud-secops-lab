############################################################
# Organization trail log bucket — Security account (D-025, Phase 2A.4)
#
# Persistent root. Applied with the Security AdministratorAccess profile, before
# terraform/org-trail/trail/ in Management (D-018: one-directional inputs).
#
# The account guard makes the provider refuse to operate in any account other
# than var.expected_account_id (Security), supplied from the Git-ignored
# .env.local as TF_VAR_expected_account_id. No account ID or organization ID
# is committed to source.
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
