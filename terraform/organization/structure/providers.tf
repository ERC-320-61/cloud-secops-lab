############################################################
# Organization structure — Management account (D-023, D-027, Phase 2A.5)
#
# Persistent root. Applied with the Management AdministratorAccess profile,
# after the D-025 organization trail is recording (2A.4).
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
      Purpose   = "org-structure"
      Lifecycle = "persistent"
      ManagedBy = "terraform"
    }
  }
}
