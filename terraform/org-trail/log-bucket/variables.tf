############################################################
# Inputs. All IDs come from the Git-ignored .env.local (see README.md):
#
#   TF_VAR_expected_account_id   = $CLOUDGUARD_SECURITY_ACCOUNT_ID
#   TF_VAR_management_account_id = $CLOUDGUARD_MANAGEMENT_ACCOUNT_ID
#   TF_VAR_organization_id       = $CLOUDGUARD_ORG_ID
#
# Non-secret metadata, but never committed (public repository).
############################################################

variable "expected_account_id" {
  description = "12-digit Security account ID. The provider refuses to run in any other account. Required, no default."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "expected_account_id must be a 12-digit AWS account ID."
  }
}

variable "management_account_id" {
  description = "12-digit Management account ID. It owns the organization trail and appears in the trail ARN and the AWSLogs/<management-account-id>/ prefix."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.management_account_id))
    error_message = "management_account_id must be a 12-digit AWS account ID."
  }
}

variable "organization_id" {
  description = "AWS Organizations ID (o-...). Organization trail logs are written under AWSLogs/<organization-id>/."
  type        = string

  validation {
    condition     = can(regex("^o-[a-z0-9]{10,32}$", var.organization_id))
    error_message = "organization_id must match ^o-[a-z0-9]{10,32}$."
  }
}

variable "trail_name" {
  description = "Name of the organization trail in Management. Must match terraform/org-trail/trail/ var.trail_name."
  type        = string
  default     = "cloudguard-org-trail"
}

variable "trail_home_region" {
  description = "Home Region of the organization trail. Must match terraform/org-trail/trail/ var.aws_region."
  type        = string
  default     = "us-east-2"
}

variable "aws_region" {
  description = "AWS Region for the log bucket."
  type        = string
  default     = "us-east-2"
}
