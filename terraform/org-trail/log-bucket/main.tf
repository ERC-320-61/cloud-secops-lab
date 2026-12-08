############################################################
# Organization trail log bucket (D-025)
#
# Bucket cloudguard-org-trail-<security-account-id>. The account ID is read at
# apply time from data.aws_caller_identity and is guarded by the provider's
# allowed_account_ids. The bucket policy follows AWS's documented policy for
# organization trails: CloudTrail may write only for this one trail
# (aws:SourceArn), under AWSLogs/<management-account-id>/ and
# AWSLogs/<organization-id>/.
############################################################

data "aws_caller_identity" "current" {}

locals {
  bucket_name = "cloudguard-org-trail-${data.aws_caller_identity.current.account_id}"
  trail_arn   = "arn:aws:cloudtrail:${var.trail_home_region}:${var.management_account_id}:trail/${var.trail_name}"
}

resource "aws_s3_bucket" "logs" {
  bucket        = local.bucket_name
  force_destroy = false

  # Losing this bucket loses the organization's audit evidence.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_ownership_controls" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "logs" {
  bucket = aws_s3_bucket.logs.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "logs" {
  bucket = aws_s3_bucket.logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

# SSE-S3 (D-025). A customer-managed KMS key is a Phase 2B decision.
resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Retention (D-025): current log objects expire after 365 days and become
# noncurrent; noncurrent versions are removed 30 days later.
#
# Lifecycle actions are carried out by Amazon S3 itself and are NOT evaluated
# against the bucket policy, so DenyLogDeletion below does not stop them.
#
# S3 does not allow expired_object_delete_marker in the same expiration block
# as days, so delete-marker cleanup is a second rule.
resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    id     = "expire-logs-after-365-days"
    status = "Enabled"

    filter {}

    expiration {
      days = 365
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  rule {
    id     = "remove-expired-delete-markers"
    status = "Enabled"

    filter {}

    expiration {
      expired_object_delete_marker = true
    }
  }

  depends_on = [aws_s3_bucket_versioning.logs]
}

data "aws_iam_policy_document" "logs" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.logs.arn,
      "${aws_s3_bucket.logs.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid       = "AWSCloudTrailAclCheck"
    effect    = "Allow"
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.logs.arn]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid     = "AWSCloudTrailWrite"
    effect  = "Allow"
    actions = ["s3:PutObject"]

    resources = [
      "${aws_s3_bucket.logs.arn}/AWSLogs/${var.management_account_id}/*",
      "${aws_s3_bucket.logs.arn}/AWSLogs/${var.organization_id}/*",
    ]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
  }

  # Nobody, including administrators, can delete a log object or version.
  # Removing logs early requires a reviewed bucket-policy change first.
  # Lifecycle expiry (above) is not subject to this statement.
  statement {
    sid    = "DenyLogDeletion"
    effect = "Deny"

    actions = [
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = ["${aws_s3_bucket.logs.arn}/*"]
  }
}

# This policy denies only plain-HTTP requests and object deletion. It never
# denies s3:PutBucketPolicy or s3:DeleteBucketPolicy, so the Security
# administrators can always replace it through a reviewed change.
resource "aws_s3_bucket_policy" "logs" {
  bucket = aws_s3_bucket.logs.id
  policy = data.aws_iam_policy_document.logs.json

  depends_on = [aws_s3_bucket_public_access_block.logs]
}
