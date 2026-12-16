# Organization CloudTrail trail — Management (D-025, Phase 2A.4)

This root creates one multi-Region organization trail in Management. It records management
events (read and write) for every account in the organization, and delivers them to the
Security log bucket from [../log-bucket/](../log-bucket/README.md).
See [D-025](../../../docs/DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a)
for the decision.

> **Status: applied and verified (2026-12-08).** See the
> [apply record](../../../docs/CURRENT_STATE.md#phase-2a4-organization-trail-applied-2026-12-0708).
> Any change is a separately authorized operator task. Follow
> [RUNBOOK, Phase 2A.4](../../../docs/RUNBOOK.md#phase-2a4--organization-trail), steps 1
> and 3.

## Lifecycle and state

| | |
| --- | --- |
| Account | Management, with the `cloudguard-admin` profile (`AdministratorAccess`) |
| Lifecycle | Persistent (D-021). It must be recording before 2A.5 creates any OU or enables any policy type. |
| State | Management's `cloudguard-tfstate-<ACCOUNT_ID>` bucket, key `org-trail/trail/terraform.tfstate` (D-026). `init` reuses `terraform/bootstrap/state-backend/backend.management.hcl` with a `key=` override. |
| Prerequisites | CloudTrail trusted access in AWS Organizations (runbook step 1). The log-bucket root applied in Security (step 2). |
| Provider lock | `.terraform.lock.hcl` is committed. It pins `hashicorp/aws` 6.57.1, with hashes identical to the four Phase 1 lock files: the September hashes plus the reviewed `darwin_arm64` `h1:` (HCSEC-2026-64 freeze). |

## Inputs

| Variable | Source | Notes |
| --- | --- | --- |
| `expected_account_id` | `CLOUDGUARD_MANAGEMENT_ACCOUNT_ID` | Provider account guard (`allowed_account_ids`) |
| `log_bucket_name` | `cloudguard-org-trail-$CLOUDGUARD_SECURITY_ACCOUNT_ID` | Required. Must equal the log-bucket root's `log_bucket_name` output. |
| `trail_name` | default `cloudguard-org-trail` | Must match the log-bucket root, whose `aws:SourceArn` condition is built from it |
| `aws_region` | default `us-east-2` | Trail home Region. Must match the log-bucket root's `trail_home_region`. |

## What it creates (1 resource)

`aws_cloudtrail.org`:
- `is_organization_trail`, `is_multi_region_trail`, `include_global_service_events`, and
  `enable_log_file_validation` are all `true`.
- One advanced event selector, `eventCategory = Management`. That records management events,
  read and write, and **no data events**.
- Deliberately absent (D-025, minimal):
  - KMS encryption. The bucket uses SSE-S3, and KMS is a Phase 2B decision.
  - CloudWatch Logs delivery, an SNS topic, and CloudTrail Insights.

CloudTrail creates its service-linked role `AWSServiceRoleForCloudTrail` when the trail is
created. The first copy of management events has no CloudTrail charge, so the cost is S3
storage in Security.

## Rollback

1. Delete the trail with a reviewed `plan -destroy` and apply in this root.
2. Then disable CloudTrail trusted access (runbook step 1 rollback). Never do this the other
   way round.

The log bucket and its logs stay.
