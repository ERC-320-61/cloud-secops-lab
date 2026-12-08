############################################################
# Partial S3 backend configuration (D-026)
#
# State lives in the Security account's state bucket under the key
# org-trail/log-bucket/terraform.tfstate. The operator reuses the Git-ignored
# terraform/bootstrap/state-backend/backend.security.hcl and overrides the key
# at init time. See README.md. Nothing account-specific is committed.
############################################################

terraform {
  backend "s3" {}
}
