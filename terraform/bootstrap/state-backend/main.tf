############################################################
# Per-account Terraform state bucket (D-026)
#
# One bucket per account, named cloudguard-tfstate-<account-id>. The account
# ID is read at apply time from data.aws_caller_identity and is already
# guarded by the provider's allowed_account_ids.
############################################################

data "aws_caller_identity" "current" {}

locals {
  account_id  = data.aws_caller_identity.current.account_id
  bucket_name = "cloudguard-tfstate-${local.account_id}"

  # Principals allowed to read and write state objects. Everything else is
  # denied object access by the bucket policy below.
  #   - The account's IAM Identity Center AdministratorAccess role (any region
  #     segment, any generated suffix).
  #   - The reserved deployment-role path for Phase 2A.13. No role exists on
  #     this path yet; reserving it now avoids a bucket-policy change later.
  state_writer_arn_patterns = [
    "arn:aws:iam::${local.account_id}:role/aws-reserved/sso.amazonaws.com/*/AWSReservedSSO_AdministratorAccess_*",
    "arn:aws:iam::${local.account_id}:role/cloudguard/deployment/*",
  ]
}

resource "aws_s3_bucket" "state" {
  bucket = local.bucket_name

  # Losing this bucket loses every Terraform state in the account.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_ownership_controls" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

# SSE-S3, consistent with D-010. A customer-managed KMS key is a later decision.
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Noncurrent versions expire after 90 days, but the newest 10 noncurrent
# versions of each object are always kept. S3 native locking creates and
# deletes a .tflock object on every run, which leaves delete markers; the
# expired-delete-marker cleanup removes them once their versions have expired.
resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    id     = "expire-old-noncurrent-state-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days           = 90
      newer_noncurrent_versions = 10
    }

    expiration {
      expired_object_delete_marker = true
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.state]
}

data "aws_iam_policy_document" "state" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.state.arn,
      "${aws_s3_bucket.state.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid    = "DenyStateObjectAccessExceptAdminAndDeployment"
    effect = "Deny"

    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
      "s3:RestoreObject",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = ["${aws_s3_bucket.state.arn}/*"]

    condition {
      test     = "ArnNotLike"
      variable = "aws:PrincipalArn"
      values   = local.state_writer_arn_patterns
    }
  }
}

# Lockout recovery: if this policy ever denies the administrators themselves,
# a principal in the IAM delegated-administrator account (Security, D-024) can
# run the centralized-root-access privileged task S3UnlockBucketPolicy, which
# deletes the bucket policy. See README.md.
resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = data.aws_iam_policy_document.state.json

  depends_on = [aws_s3_bucket_public_access_block.state]
}
