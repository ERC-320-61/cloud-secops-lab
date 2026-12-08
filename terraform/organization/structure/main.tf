############################################################
# Organization structure (D-023) within the D-027 management boundary
#
# Manages:
#   - the five D-023 OUs
#   - the OU placement of the existing Security and Lab member accounts,
#     which are imported, never created
#
# Does NOT manage (D-027):
#   - aws_organizations_organization. It is read through its data source only.
#     Trusted service access, enabled policy types, and the feature set are
#     changed only through reviewed, recorded CLI steps (RUNBOOK).
#   - the Management account, which stays at the root
#   - any organization policy (SCP content and attachment are 2A.7)
#
# Every OU and account has prevent_destroy. An account resource is never
# destroyed through this root: to stop managing one, use a `removed` block with
# `lifecycle { destroy = false }` (see README.md, Rollback).
############################################################

data "aws_organizations_organization" "this" {}

locals {
  root_id = data.aws_organizations_organization.this.roots[0].id
}

# D-027 boundary check. Not a guard: a plan only warns. These principals are
# managed outside Terraform, and losing any of them breaks IAM Identity Center
# (sso), IAM delegated administration (iam, D-024), or the organization trail
# (cloudtrail, D-025).
check "trusted_access_intact" {
  assert {
    condition = alltrue([
      for p in ["cloudtrail.amazonaws.com", "iam.amazonaws.com", "sso.amazonaws.com"] :
      contains(data.aws_organizations_organization.this.aws_service_access_principals, p)
    ])
    error_message = "Trusted access for cloudtrail, iam, or sso is missing from the organization. Investigate before any further change (D-027)."
  }
}

############################################################
# OUs (D-023)
############################################################

resource "aws_organizations_organizational_unit" "security" {
  name      = "Security"
  parent_id = local.root_id

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_organizations_organizational_unit" "sandbox" {
  name      = "Sandbox"
  parent_id = local.root_id

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_organizations_organizational_unit" "workloads" {
  name      = "Workloads"
  parent_id = local.root_id

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_organizations_organizational_unit" "nonproduction" {
  name      = "NonProduction"
  parent_id = aws_organizations_organizational_unit.workloads.id

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_organizations_organizational_unit" "production" {
  name      = "Production"
  parent_id = aws_organizations_organizational_unit.workloads.id

  lifecycle {
    prevent_destroy = true
  }
}

############################################################
# Existing member accounts, imported (D-027)
#
# role_name and iam_user_access_to_billing can't be read back from the
# Organizations API, so they're ignored. close_on_deletion stays false.
# The intended changes on import are parent_id (root -> OU), the default tags,
# and the Environment tag below.
#
# Environment tag: before Terraform, both accounts were tagged by hand with the
# misspelled key "Enviornment" (values "Security" and "Lab"). Declaring the
# correctly spelled key with the same value deliberately replaces it: the plan
# removes "Enviornment" and adds "Environment".
############################################################

import {
  to = aws_organizations_account.security
  id = var.security_account_id
}

resource "aws_organizations_account" "security" {
  name              = "Security"
  email             = var.security_account_email
  parent_id         = aws_organizations_organizational_unit.security.id
  close_on_deletion = false
  tags              = { Environment = "Security" }

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [role_name, iam_user_access_to_billing]
  }
}

import {
  to = aws_organizations_account.lab
  id = var.lab_account_id
}

resource "aws_organizations_account" "lab" {
  name              = "Lab"
  email             = var.lab_account_email
  parent_id         = aws_organizations_organizational_unit.sandbox.id
  close_on_deletion = false
  tags              = { Environment = "Lab" }

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [role_name, iam_user_access_to_billing]
  }
}
