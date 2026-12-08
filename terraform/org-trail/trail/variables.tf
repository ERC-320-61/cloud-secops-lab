############################################################
# Inputs. IDs come from the Git-ignored .env.local (see README.md):
#
#   TF_VAR_expected_account_id = $CLOUDGUARD_MANAGEMENT_ACCOUNT_ID
#   TF_VAR_log_bucket_name     = cloudguard-org-trail-$CLOUDGUARD_SECURITY_ACCOUNT_ID
#                                (must equal the log-bucket root's output)
############################################################

variable "expected_account_id" {
  description = "12-digit Management account ID. The provider refuses to run in any other account. Required, no default."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "expected_account_id must be a 12-digit AWS account ID."
  }
}

variable "log_bucket_name" {
  description = "Organization trail log bucket in Security: the log_bucket_name output of terraform/org-trail/log-bucket/. Required, no default."
  type        = string

  validation {
    condition     = can(regex("^cloudguard-org-trail-[0-9]{12}$", var.log_bucket_name))
    error_message = "log_bucket_name must be cloudguard-org-trail-<12-digit Security account ID>."
  }
}

variable "trail_name" {
  description = "Organization trail name. Must match terraform/org-trail/log-bucket/ var.trail_name, which the bucket policy's aws:SourceArn is built from."
  type        = string
  default     = "cloudguard-org-trail"
}

variable "aws_region" {
  description = "Home Region of the organization trail. Must match terraform/org-trail/log-bucket/ var.trail_home_region."
  type        = string
  default     = "us-east-2"
}
