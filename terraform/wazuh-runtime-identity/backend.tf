############################################################
# Partial S3 backend configuration (D-026)
#
# State lives in the Lab account's state bucket under the key
# wazuh-runtime-identity/terraform.tfstate. The operator reuses the Git-ignored
# terraform/bootstrap/state-backend/backend.lab.hcl and overrides the key at
# init time. See README.md. Nothing account-specific is committed.
#
# The first init on this backend is the migration in docs/RUNBOOK.md (Phase 1
# state migration), which moves the existing local state into the bucket.
############################################################

terraform {
  backend "s3" {}
}
