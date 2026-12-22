############################################################
# Partial S3 backend configuration (D-026)
#
# State lives in the Security account's state bucket under the key
# packer-build/terraform.tfstate, in the default workspace. The operator
# reuses the Git-ignored terraform/bootstrap/state-backend/backend.security.hcl
# and overrides the key at init time. See README.md. Nothing account-specific
# is committed.
#
# The first init on this backend is the migration in docs/RUNBOOK.md (Phase 1
# state migration, root 4). It first promotes the local `security` workspace
# state to the default workspace, then moves it into the bucket. The empty
# Management `default` state is archived, not migrated (D-026).
############################################################

terraform {
  backend "s3" {}
}
