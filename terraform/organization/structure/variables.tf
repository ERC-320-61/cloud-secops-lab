############################################################
# Inputs. All values come from the Git-ignored .env.local (see README.md):
#
#   TF_VAR_expected_account_id    = $CLOUDGUARD_MANAGEMENT_ACCOUNT_ID
#   TF_VAR_security_account_id    = $CLOUDGUARD_SECURITY_ACCOUNT_ID
#   TF_VAR_lab_account_id         = $CLOUDGUARD_LAB_ACCOUNT_ID
#   TF_VAR_security_account_email = $CLOUDGUARD_SECURITY_ACCOUNT_EMAIL
#   TF_VAR_lab_account_email      = $CLOUDGUARD_LAB_ACCOUNT_EMAIL
#
# The emails must equal the accounts' current root emails exactly. The runbook
# reads them read-only with `organizations describe-account` (D-027).
############################################################

variable "expected_account_id" {
  description = "12-digit Management account ID. The provider refuses to run in any other account. Required, no default."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "expected_account_id must be a 12-digit AWS account ID."
  }
}

variable "security_account_id" {
  description = "12-digit Security account ID, imported into aws_organizations_account.security. Required, no default."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.security_account_id)) && var.security_account_id != var.expected_account_id
    error_message = "security_account_id must be a 12-digit AWS account ID, and not the Management account (D-027)."
  }
}

variable "lab_account_id" {
  description = "12-digit Lab account ID, imported into aws_organizations_account.lab. Required, no default."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.lab_account_id)) && var.lab_account_id != var.expected_account_id && var.lab_account_id != var.security_account_id
    error_message = "lab_account_id must be a 12-digit AWS account ID, distinct from the Management and Security accounts (D-027)."
  }
}

variable "security_account_email" {
  description = "Current root email of the Security account. Never committed (D-027). Required, no default."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[^@[:space:]]+@[^@[:space:]]+\\.[^@[:space:]]+$", var.security_account_email))
    error_message = "security_account_email must be an email address."
  }
}

variable "lab_account_email" {
  description = "Current root email of the Lab account. Never committed (D-027). Required, no default."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[^@[:space:]]+@[^@[:space:]]+\\.[^@[:space:]]+$", var.lab_account_email))
    error_message = "lab_account_email must be an email address."
  }
}

variable "aws_region" {
  description = "Provider Region. AWS Organizations is a global service; this only selects the API endpoint Region."
  type        = string
  default     = "us-east-2"
}
