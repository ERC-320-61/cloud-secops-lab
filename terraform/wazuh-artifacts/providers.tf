############################################################
# Provider requirements for the persistent Wazuh artifact layer
#
# One of four Terraform roots (docs/DECISIONS.md D-016 / D-018), separate from:
#   - terraform/wazuh-runtime-identity/ — persistent Lab runtime IAM identity (Lab account)
#   - terraform/wazuh-project/          — disposable Wazuh runtime (Lab account)
#   - terraform/packer-build/           — persistent Packer build network (Security account)
#
# Lifecycle: PERSISTENT. This root owns the private container registry and the
# artifact/config bucket that survive between Wazuh runtime deploy -> test ->
# validate -> destroy cycles. It is NOT destroyed as part of that cycle.
#
# Account placement (D-014): applied in the SECURITY account with the
# `security-admin` permission set. The account ID is discovered at apply time
# (data.aws_caller_identity) — nothing here hard-codes an account.
#
# Dependency order (D-018 — one-directional, no circular apply): this root is
# applied AFTER terraform/wazuh-runtime-identity/ (which must already have
# created the Lab role this root grants access to) and BEFORE
# terraform/wazuh-project/ (which consumes this root's outputs). This root has
# no Terraform dependency on terraform/wazuh-project/ at all.
#
# Scope of THIS root: the persistent ECR repositories, the S3 bucket, and the
# narrow cross-account resource policies (aws_ecr_repository_policy,
# aws_s3_bucket_policy) that let the named Lab runtime role
# (var.lab_runtime_role_arn, required) pull/read them — granted unconditionally
# in a single apply. It deliberately does NOT contain the image-mirror
# workflow, the Wazuh Compose/config artifact set, certificates, runtime
# bootstrap, runtime EC2, or any Security Hub / EventBridge integration
# (B2/B3 and later phases).
#
# State (D-026): the Security account's S3 state bucket, key
# wazuh-artifacts/terraform.tfstate (backend.tf, README.md). Terraform >= 1.10
# is required for S3 native state locking; CI and the operator use 1.17.2
# (/.terraform-version).
#
# The account guard makes the provider refuse to operate in any account other
# than var.expected_account_id (Security), supplied from the Git-ignored
# .env.local as TF_VAR_expected_account_id. No account ID is committed.
#
# prevent_destroy guards the three ECR repositories (ecr.tf) and the artifact
# bucket (storage.tf): Lab pulls and reads them, and they hold the reviewed
# image digests and bundle objects. README.md gives the reason per resource.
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
