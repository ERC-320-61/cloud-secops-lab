############################################################
# Provider requirements for the persistent Packer build network
#
# Separate Terraform root from terraform/wazuh-project/ on purpose: this
# infrastructure has a persistent lifecycle and is NOT part of the Wazuh
# runtime deploy -> test -> validate -> destroy cycle. See docs/DECISIONS.md
# D-012.
#
# Account placement (docs/DECISIONS.md D-014): this root is applied in the
# SECURITY account. Bootstrap apply uses the `security-admin` permission set
# (AdministratorAccess in Security); routine `packer build` runs assume the
# execution role from the `security` permission set (CloudGuardOperator in
# Security). The account ID is discovered at apply time
# (data.aws_caller_identity) — nothing here hard-codes an account, so the same
# code applied with `security-admin` credentials lands in Security. The legacy
# copy of this infrastructure in the Management account is retired by the
# migration sequence in docs/RUNBOOK.md, not by this code.
#
# State (D-026): the Security account's S3 state bucket, key
# packer-build/terraform.tfstate, in the default workspace (backend.tf,
# README.md). Workspaces no longer select the account: before the migration
# the Security state was the local `security` workspace and `default` held the
# retired Management state. Terraform >= 1.10 is required for S3 native state
# locking; CI and the operator use 1.17.2 (/.terraform-version).
#
# The account guard makes the provider refuse to operate in any account other
# than var.expected_account_id (Security), supplied from the Git-ignored
# .env.local as TF_VAR_expected_account_id. No account ID is committed.
#
# prevent_destroy guards the build VPC and subnet (network.tf) and the Packer
# execution role (packer-execution-role.tf): Packer launches into the network
# and assumes the role. README.md gives the reason per resource.
#
# No default_tags: they would change the live resources' tags, and the state
# migration requires a plan with no changes.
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
}
