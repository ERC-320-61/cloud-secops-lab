############################################################
# Partial S3 backend configuration (D-026)
#
# The bucket, key, region, and locking settings come from a Git-ignored
# backend.<account>.hcl generated from .env.local (see backend.hcl.example and
# README.md). Nothing account-specific is committed.
#
# First apply in a new account: the bucket does not exist yet, so the operator
# temporarily overrides this block with a Git-ignored backend_override.tf that
# selects the local backend, applies, deletes the override, and then runs
# `terraform init -migrate-state` to move this root's state into the new bucket.
############################################################

terraform {
  backend "s3" {}
}
