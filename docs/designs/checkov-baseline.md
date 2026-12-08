# Checkov baseline (Phase 2A.3)

> Baseline from checkov **3.4.14**: `checkov -d terraform --framework terraform`, run locally
> on 2026-12-07 against the commit that introduced CI. **119 passed, 22 failed.** CI runs with
> `--soft-fail` until this list is accepted. Then `--soft-fail` is removed. Each check accepted
> by decision gets an inline `#checkov:skip=<ID>:<reason>` in the same change, and every
> "fix later" item stays visible as a failure until it's fixed.

Each finding is marked **fix later** (with the roadmap item that fixes it) or **accepted**
(with the decision that justifies it).

| # | Check | Resource | Disposition |
| --- | --- | --- | --- |
| 1 | CKV_AWS_355: IAM policy allows `*` resource for restrictable actions | `packer-build` `aws_iam_role_policy.packer_execution` | **Fix later**: Packer tag conditions, [2A.3 design §4](2A3-iac-safety-baseline.md#4-packer-execution-role-tag-conditions-d-013-follow-up). The `ec2:Describe*` actions can't be resource-scoped and will stay accepted under [D-013](../DECISIONS.md#d-013--least-privilege-iam-identity-for-running-packer-pb-4). |
| 2 | CKV_AWS_290: IAM write access without constraints | same | **Fix later**: same as #1 |
| 3–5 | CKV_AWS_136: ECR not encrypted with KMS (×3) | `wazuh-artifacts` `aws_ecr_repository.wazuh[*]` | **Accepted**: AES256 at rest. A customer-managed key is deferred, as for the artifact bucket ([D-010](../DECISIONS.md#d-010--artifact-bucket-encryption-sse-s3--tls-for-phase-1-cmk-deferred)). |
| 6 | CKV_AWS_145: S3 bucket not KMS-encrypted by default | `wazuh-artifacts` `aws_s3_bucket.wazuh_artifacts` | **Accepted**: [D-010](../DECISIONS.md#d-010--artifact-bucket-encryption-sse-s3--tls-for-phase-1-cmk-deferred) |
| 7 | CKV_AWS_145: same | `bootstrap/state-backend` `aws_s3_bucket.state` | **Accepted**: [D-026](../DECISIONS.md#d-026--per-account-terraform-state-backends) (SSE-S3, KMS later) |
| 8 | CKV_AWS_21: S3 versioning not enabled | `aws_s3_bucket.wazuh_artifacts` | **Fix later**: artifact retention decision ([D-016](../DECISIONS.md#d-016--persistent-wazuh-artifact-infrastructure-is-its-own-terraform-root-in-security), open decision in [CURRENT_STATE](../CURRENT_STATE.md#open-decisions--open-questions)) |
| 9 | CKV2_AWS_61: S3 bucket has no lifecycle configuration | `aws_s3_bucket.wazuh_artifacts` | **Fix later**: same retention decision as #8 |
| 10 | CKV_AWS_18: S3 access logging not enabled | `aws_s3_bucket.wazuh_artifacts` | **Fix later**: central logging, [Phase 2B](../ROADMAP.md#phase-2b--aws-security-sources--centralized-telemetry) |
| 11 | CKV_AWS_18: same | `aws_s3_bucket.state` | **Fix later**: [Phase 2B](../ROADMAP.md#phase-2b--aws-security-sources--centralized-telemetry) |
| 12 | CKV_AWS_144: no cross-region replication | `aws_s3_bucket.wazuh_artifacts` | **Accepted**: single-region `us-east-2` design and cost ([D-021](../DECISIONS.md#d-021--separate-persistent-and-temporary-infrastructure)). The artifacts are reproducible from pinned sources. |
| 13 | CKV_AWS_144: same | `aws_s3_bucket.state` | **Accepted**: [D-026](../DECISIONS.md#d-026--per-account-terraform-state-backends). Versioning plus the encrypted off-machine backup cover recovery. |
| 14 | CKV2_AWS_62: no S3 event notifications | `aws_s3_bucket.wazuh_artifacts` | **Accepted**: no consumer exists ([D-008](../DECISIONS.md#d-008--keep-implementation-minimal-and-maintainable)) |
| 15 | CKV2_AWS_62: same | `aws_s3_bucket.state` | **Accepted**: [D-008](../DECISIONS.md#d-008--keep-implementation-minimal-and-maintainable) |
| 16 | CKV2_AWS_12: VPC default security group doesn't restrict all traffic | `packer-build` `aws_vpc.build` | **Fix later**: add an empty `aws_default_security_group` with the Phase 1 root guard changes ([2A.3](../ROADMAP.md#phase-2a--multi-account-governance--identity-engineering)) |
| 17 | CKV2_AWS_12: same | `wazuh-project` `aws_vpc.secops_lab_vpc` | **Fix later**: same as #16 |
| 18 | CKV2_AWS_11: VPC flow logs not enabled | `aws_vpc.build` | **Fix later**: [Phase 2B](../ROADMAP.md#phase-2b--aws-security-sources--centralized-telemetry) telemetry design |
| 19 | CKV2_AWS_11: same | `aws_vpc.secops_lab_vpc` | **Fix later**: [Phase 2B](../ROADMAP.md#phase-2b--aws-security-sources--centralized-telemetry) |
| 20 | CKV2_AWS_5: security group not attached to a resource | `packer-build` `aws_security_group.build` | **Accepted**: false positive. Packer attaches it to the ephemeral builder at build time ([D-012](../DECISIONS.md#d-012--persistent-dedicated-packer-build-network-ephemeral-builder-via-ssm)). |
| 21 | CKV_AWS_126: EC2 detailed monitoring not enabled | `wazuh-project` `aws_instance.wazuh` | **Accepted**: disposable Lab runtime and cost ([D-021](../DECISIONS.md#d-021--separate-persistent-and-temporary-infrastructure)) |
| 22 | CKV_AWS_135: EC2 not EBS-optimized | `aws_instance.wazuh` | **Accepted**: false positive. `c5a.xlarge` is EBS-optimized by default, so the attribute has no effect ([D-019](../DECISIONS.md#d-019--wazuh-runtime-ec2-hardening-dedicated-sg-encrypted-gp3-root-volume-imdsv2-outputs)). |

**Summary:** 10 fix later and 12 accepted. Nothing here blocks the 2A.3 gate. The gate is
the state backup, the backend and recovery design, and CI running.

## Phase 2A.4 additions (organization trail roots)

Same checkov 3.4.14 command, run locally on 2026-12-07 against the
`terraform/org-trail/` roots. They add **7 findings**, so the whole tree is now
**149 passed, 29 failed**.

| # | Check | Resource | Disposition |
| --- | --- | --- | --- |
| 23 | CKV_AWS_35: CloudTrail logs not encrypted with a KMS CMK | `org-trail/trail` `aws_cloudtrail.org` | **Accepted**: [D-025](../DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a). SSE-S3 now; a customer-managed key is a [Phase 2B](../ROADMAP.md#phase-2b--aws-security-sources--centralized-telemetry) decision. |
| 24 | CKV_AWS_145: S3 bucket not KMS-encrypted by default | `org-trail/log-bucket` `aws_s3_bucket.logs` | **Accepted**: same as #23 ([D-025](../DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a), KMS in Phase 2B) |
| 25 | CKV2_AWS_10: CloudTrail not integrated with CloudWatch Logs | `aws_cloudtrail.org` | **Accepted**: [D-025](../DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a) keeps the trail minimal, with no CloudWatch Logs delivery. Alerting is [Phase 2B](../ROADMAP.md#phase-2b--aws-security-sources--centralized-telemetry) work. |
| 26 | CKV_AWS_252: CloudTrail has no SNS topic | `aws_cloudtrail.org` | **Accepted**: no consumer exists ([D-025](../DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a), [D-008](../DECISIONS.md#d-008--keep-implementation-minimal-and-maintainable)) |
| 27 | CKV_AWS_18: S3 access logging not enabled | `aws_s3_bucket.logs` | **Fix later**: central logging, [Phase 2B](../ROADMAP.md#phase-2b--aws-security-sources--centralized-telemetry) |
| 28 | CKV_AWS_144: no cross-region replication | `aws_s3_bucket.logs` | **Accepted**: single-region `us-east-2` design and cost ([D-021](../DECISIONS.md#d-021--separate-persistent-and-temporary-infrastructure)) |
| 29 | CKV2_AWS_62: no S3 event notifications | `aws_s3_bucket.logs` | **Accepted**: no consumer exists ([D-008](../DECISIONS.md#d-008--keep-implementation-minimal-and-maintainable)) |

**Updated summary:** 11 fix later and 18 accepted. These additions don't block 2A.4: the trail
and bucket implement D-025 as decided.

## Phase 2A.5 additions (organization structure root)

Same checkov 3.4.14 command, run locally on 2026-12-08 with
`terraform/organization/structure/` added. It adds **no findings**: 1 check passed on the new
root, so the whole tree is now **150 passed, 29 failed**. The table above is unchanged at 11
fix later and 18 accepted.
