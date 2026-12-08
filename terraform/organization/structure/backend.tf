############################################################
# Partial S3 backend configuration (D-026)
#
# State lives in the Management account's state bucket under the key
# organization/structure/terraform.tfstate. The operator reuses the Git-ignored
# terraform/bootstrap/state-backend/backend.management.hcl and overrides the
# key at init time. See README.md. Nothing account-specific is committed.
############################################################

terraform {
  backend "s3" {}
}
