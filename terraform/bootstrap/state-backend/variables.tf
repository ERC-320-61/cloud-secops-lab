############################################################
# Account guard (D-026)
#
# The provider's allowed_account_ids refuses to plan or apply against any
# other account. Supply it from the Git-ignored .env.local, for example:
#
#   export TF_VAR_expected_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
#
# Non-secret account metadata, but never committed (public repository).
############################################################

variable "expected_account_id" {
  description = "12-digit AWS account ID this bootstrap is allowed to run in. Required — no default. Supply via TF_VAR_expected_account_id from .env.local."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "expected_account_id must be a 12-digit AWS account ID."
  }
}


############################################################
# Region for the state bucket (D-026: us-east-2 in every account)
############################################################

variable "aws_region" {
  description = "AWS Region for the state bucket"
  type        = string
  default     = "us-east-2"
}
