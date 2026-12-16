# Organization trail log bucket — Security (D-025, Phase 2A.4)

This root creates the Security-account S3 bucket that receives the organization CloudTrail
trail's logs. The trail itself is in [../trail/](../trail/README.md), in Management.
See [D-025](../../../docs/DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a)
for the decision.

> **Status: applied and verified (2026-12-07/08).** See the
> [apply record](../../../docs/CURRENT_STATE.md#phase-2a4-organization-trail-applied-2026-12-0708).
> Any change is a separately authorized operator task. Follow
> [RUNBOOK, Phase 2A.4](../../../docs/RUNBOOK.md#phase-2a4--organization-trail), step 2.

## Lifecycle and state

| | |
| --- | --- |
| Account | Security, with the `security-admin` profile (`AdministratorAccess`) |
| Lifecycle | Persistent (D-021). The bucket has `prevent_destroy`. |
| State | Security's `cloudguard-tfstate-<ACCOUNT_ID>` bucket, key `org-trail/log-bucket/terraform.tfstate` (D-026). `init` reuses `terraform/bootstrap/state-backend/backend.security.hcl` with a `key=` override. |
| Order | Apply **before** the trail root. The trail can't be created until this bucket policy allows it (D-018: one-directional inputs). |
| Provider lock | `.terraform.lock.hcl` is committed. It pins `hashicorp/aws` 6.57.1, with hashes identical to the four Phase 1 lock files: the September hashes plus the reviewed `darwin_arm64` `h1:` (HCSEC-2026-64 freeze). The runbook's `lockcheck` confirms `init` didn't change it. |

## Inputs

All come from the Git-ignored `.env.local`. No ID is committed.

| Variable | Source | Notes |
| --- | --- | --- |
| `expected_account_id` | `CLOUDGUARD_SECURITY_ACCOUNT_ID` | Provider account guard (`allowed_account_ids`) |
| `management_account_id` | `CLOUDGUARD_MANAGEMENT_ACCOUNT_ID` | Trail ARN and the `AWSLogs/<management-account-id>/` prefix |
| `organization_id` | `CLOUDGUARD_ORG_ID` | The `AWSLogs/<organization-id>/` prefix |
| `trail_name` | default `cloudguard-org-trail` | Must match the trail root |
| `trail_home_region` | default `us-east-2` | Must match the trail root's `aws_region` |
| `aws_region` | default `us-east-2` | Bucket Region |

## What it creates (7 resources)

| Setting | Value |
| --- | --- |
| Bucket | `cloudguard-org-trail-<security-account-id>`, `force_destroy = false`, `prevent_destroy` |
| Ownership and access | `BucketOwnerEnforced`. All four public access block settings on. |
| Versioning and encryption | Versioning enabled. SSE-S3 (`AES256`). A KMS key is a Phase 2B decision. |
| Lifecycle | Current objects expire after 365 days. Noncurrent versions expire 30 days later. Expired delete markers are removed (a separate rule, because S3 rejects that flag next to `days`). Incomplete multipart uploads are aborted after 7 days. |
| Bucket policy | See below |

**Bucket policy.** It follows AWS's documented bucket policy for organization trails.
- `DenyInsecureTransport`: denies any request without TLS.
- `AWSCloudTrailAclCheck`: lets `cloudtrail.amazonaws.com` call `s3:GetBucketAcl`, only
  when `aws:SourceArn` is this trail's ARN
  (`arn:aws:cloudtrail:<home-region>:<management-account-id>:trail/<trail-name>`).
- `AWSCloudTrailWrite`: lets `cloudtrail.amazonaws.com` call `s3:PutObject` on
  `AWSLogs/<management-account-id>/*` and `AWSLogs/<organization-id>/*`. It applies only
  for this trail's `aws:SourceArn`, and only with `s3:x-amz-acl = bucket-owner-full-control`.
- `DenyLogDeletion`: denies `s3:DeleteObject` and `s3:DeleteObjectVersion` on every object,
  for every principal, administrators included.
  - **Lifecycle expiry still works.** S3 lifecycle actions are carried out by S3 itself and
    aren't evaluated against the bucket policy.
  - Removing logs early requires a reviewed bucket-policy change first.
  - The policy never denies `s3:PutBucketPolicy` or `s3:DeleteBucketPolicy`, so
    administrators can't be locked out of it.

## Rollback

`prevent_destroy` blocks `terraform destroy`, and the logs are audit evidence. Delete the
trail first (trail root rollback). Removing the bucket afterwards requires a reviewed change
that lifts `prevent_destroy` and `DenyLogDeletion`, after a decision about the retained logs.
