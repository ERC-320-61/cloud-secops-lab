# Phase 2A.3 — IaC safety baseline design

> Status: **design, 2026-12-07.** This document gives exact changes but applies none of them.
> Each change that touches AWS needs its own explicit authorization
> ([mapping below](#7-authorization-map)). Related decisions:
> [D-026](../DECISIONS.md#d-026--per-account-terraform-state-backends) (state backends),
> [D-013](../DECISIONS.md#d-013--least-privilege-iam-identity-for-running-packer-pb-4) (Packer
> execution role), and
> [D-015](../DECISIONS.md#d-015--golden-ami-owned-by-security-shared-to-lab-by-launch-permission)
> (AMI share).

## 1. What this baseline delivers

| Item | Where | State |
| --- | --- | --- |
| Per-account state backend decision | [D-026](../DECISIONS.md#d-026--per-account-terraform-state-backends) | Accepted |
| Bootstrap root | [terraform/bootstrap/state-backend/](../../terraform/bootstrap/state-backend/README.md) | Applied in Security, Lab, and Management on 2026-12-07 ([record](../CURRENT_STATE.md#d-026-state-backends-bootstrapped-2026-12-07)) |
| Baseline CI | [.github/workflows/ci.yml](../../.github/workflows/ci.yml) | All eight jobs green on `main` and required by the "Protect Main" ruleset |
| Account-ID guard | [scripts/check_account_ids.sh](../../scripts/check_account_ids.sh) | Written, passes locally |
| Checkov triage | [checkov-baseline.md](checkov-baseline.md) | 22 findings triaged. CI uses `--soft-fail`. |
| Provider account guards, `prevent_destroy`, Packer tag conditions, account settings | This document | Designed, **not applied** |

### CI jobs

None of the jobs uses AWS credentials or repository secrets. All third-party actions are pinned
to full commit SHAs.

| Job | What it runs | Local check on 2026-12-07 |
| --- | --- | --- |
| `terraform` | Terraform 1.17.2. `fmt -check -recursive`, then for each of the five roots `init -backend=false` and `validate`. | `fmt -check` passed. `init`/`validate` weren't run locally (not allowed in this task). |
| `tflint` | tflint v0.66.0 with the AWS ruleset 0.50.0 (`.tflint.hcl`), per root. It fails on `error` severity. | Passed on all five roots with the same versions. |
| `checkov` | checkov 3.4.14 on `terraform/`, `--soft-fail` | 22 findings, matching [the baseline](checkov-baseline.md) |
| `packer` | Packer 1.16.0. `init`, `fmt -check`, and `validate` with the all-zeros placeholders. | `fmt -check` passed. `init`/`validate` run only in CI. |
| `shellcheck` | Every tracked `*.sh`, plus the `.tftpl` user-data rendered with placeholders, at `--severity=warning` | Passed with shellcheck 0.9.0, the runner image's version |
| `python` | Python 3.12, `python -m unittest discover -s scripts` | CI only |
| `secrets` | gitleaks 8.30.1 (checksum-verified) over the full history | No leaks |
| `account-id-guard` | `scripts/check_account_ids.sh` | Passed. A planted test ID was caught. |

**Shellcheck threshold.** Two existing `info` notes are false positives:
- SC1091: `install-wazuh-base.sh` sources `/etc/os-release` at runtime.
- SC2016: `provision-credentials.sh` uses an intentional single-quoted regex.

`provision-credentials.sh` is a published bundle object with a recorded SHA-256, so it isn't
edited here. CI fails on `warning` and above.

**Rendering the template for shellcheck.** `install-wazuh.sh.tftpl` uses `${name}` for
Terraform values and `$${NAME}` for Bash. CI rewrites a copy: Terraform values become
`tf_placeholder_<name>`, and `$${` becomes `${`. Then it runs shellcheck on the copy, so no
exclusion is needed.

## 2. Provider account guards for the four Phase 1 roots

Each root gets a required `expected_account_id` variable and `allowed_account_ids` on its
provider. The AWS provider then refuses to plan or apply against any other account, which
replaces the old reliance on workspace selection (D-026). The operator supplies the value from
`.env.local`. Plans after the change should show no resource changes.

| Root | Account | `TF_VAR_expected_account_id` from |
| --- | --- | --- |
| `terraform/packer-build/` | Security | `$CLOUDGUARD_SECURITY_ACCOUNT_ID` |
| `terraform/wazuh-artifacts/` | Security | `$CLOUDGUARD_SECURITY_ACCOUNT_ID` |
| `terraform/wazuh-runtime-identity/` | Lab | `$CLOUDGUARD_LAB_ACCOUNT_ID` |
| `terraform/wazuh-project/` | Lab | `$CLOUDGUARD_LAB_ACCOUNT_ID` |

### `terraform/packer-build/`

```diff
--- a/terraform/packer-build/providers.tf
+++ b/terraform/packer-build/providers.tf
@@ provider "aws" {
-  region = var.aws_region
+  region              = var.aws_region
+  allowed_account_ids = [var.expected_account_id]
 }
--- a/terraform/packer-build/variables.tf
+++ b/terraform/packer-build/variables.tf
@@ end of file
+
+
+############################################################
+# Account guard (D-026 / 2A.3): Security account only.
+# Supply TF_VAR_expected_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID".
+############################################################
+
+variable "expected_account_id" {
+  description = "12-digit account ID this root may run in (Security). Required — no default."
+  type        = string
+
+  validation {
+    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
+    error_message = "expected_account_id must be a 12-digit AWS account ID."
+  }
+}
```

### `terraform/wazuh-artifacts/`

```diff
--- a/terraform/wazuh-artifacts/providers.tf
+++ b/terraform/wazuh-artifacts/providers.tf
@@ provider "aws" {
-  region = var.aws_region
+  region              = var.aws_region
+  allowed_account_ids = [var.expected_account_id]
 }
--- a/terraform/wazuh-artifacts/variables.tf
+++ b/terraform/wazuh-artifacts/variables.tf
@@ end of file
+
+
+############################################################
+# Account guard (D-026 / 2A.3): Security account only.
+# Supply TF_VAR_expected_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID".
+############################################################
+
+variable "expected_account_id" {
+  description = "12-digit account ID this root may run in (Security). Required — no default."
+  type        = string
+
+  validation {
+    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
+    error_message = "expected_account_id must be a 12-digit AWS account ID."
+  }
+}
```

### `terraform/wazuh-runtime-identity/`

```diff
--- a/terraform/wazuh-runtime-identity/providers.tf
+++ b/terraform/wazuh-runtime-identity/providers.tf
@@ provider "aws" {
-  region = var.aws_region
+  region              = var.aws_region
+  allowed_account_ids = [var.expected_account_id]
 }
--- a/terraform/wazuh-runtime-identity/variables.tf
+++ b/terraform/wazuh-runtime-identity/variables.tf
@@ end of file
+
+
+############################################################
+# Account guard (D-026 / 2A.3): Lab account only. This is the account the
+# root RUNS in; security_account_id above is the account it GRANTS against.
+# Supply TF_VAR_expected_account_id="$CLOUDGUARD_LAB_ACCOUNT_ID".
+############################################################
+
+variable "expected_account_id" {
+  description = "12-digit account ID this root may run in (Lab). Required — no default."
+  type        = string
+
+  validation {
+    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
+    error_message = "expected_account_id must be a 12-digit AWS account ID."
+  }
+}
```

### `terraform/wazuh-project/`

```diff
--- a/terraform/wazuh-project/providers.tf
+++ b/terraform/wazuh-project/providers.tf
@@ provider "aws" {
-  region = var.aws_region
-}
\ No newline at end of file
+  region              = var.aws_region
+  allowed_account_ids = [var.expected_account_id]
+}
--- a/terraform/wazuh-project/variables.tf
+++ b/terraform/wazuh-project/variables.tf
@@ end of file
-}
\ No newline at end of file
+}
+
+
+############################################################
+# Account guard (D-026 / 2A.3): Lab account only.
+# Supply TF_VAR_expected_account_id="$CLOUDGUARD_LAB_ACCOUNT_ID".
+############################################################
+
+variable "expected_account_id" {
+  description = "12-digit account ID this root may run in (Lab). Required — no default."
+  type        = string
+
+  validation {
+    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
+    error_message = "expected_account_id must be a 12-digit AWS account ID."
+  }
+}
```

### Backend blocks (part of each root's migration, D-026)

At migration time each root also gets this `backend.tf`, and a Git-ignored `backend.hcl` with
`key = "<root-name>/terraform.tfstate"`:

```hcl
terraform {
  backend "s3" {}
}
```

`required_version` moves from `">= 1.7.0"` to `">= 1.10"` in the same change, because native
S3 locking needs 1.10.

## 3. `prevent_destroy` on persistent resources

The runtime root (`terraform/wazuh-project/`) gets none. It's disposable (D-021).

| Root | Resource | Why |
| --- | --- | --- |
| `wazuh-artifacts` | `aws_ecr_repository.wazuh` (all three) | Holds the reviewed image digests Lab pulls |
| `wazuh-artifacts` | `aws_s3_bucket.wazuh_artifacts` | Holds the 14 checksummed bundle objects |
| `wazuh-runtime-identity` | `aws_iam_role.wazuh_ec2`, `aws_iam_instance_profile.wazuh_ec2` | Security's ECR and S3 grants name this role. Recreating it breaks them. |
| `packer-build` | `aws_vpc.build` | The Packer build network anchor (D-012) |
| `packer-build` | `aws_iam_role.packer_execution` | The Packer execution identity (D-013) |

Each gets the same block, added as the last element of the resource:

```diff
 resource "aws_ecr_repository" "wazuh" {
   for_each = local.ecr_repositories
   ...
   tags = merge(local.common_tags, {
     Name = "${var.project_name}/${each.value}"
   })
+
+  lifecycle {
+    prevent_destroy = true
+  }
 }
```

The same lines go into `aws_s3_bucket.wazuh_artifacts` (`storage.tf`), `aws_iam_role.wazuh_ec2`
and `aws_iam_instance_profile.wazuh_ec2` (`iam.tf`), `aws_vpc.build` (`network.tf`), and
`aws_iam_role.packer_execution` (`packer-execution-role.tf`). `prevent_destroy` changes no AWS
resource. It makes any plan that would destroy or replace one of these fail. Removing a guard
is a reviewed code change.

## 4. Packer execution role tag conditions (D-013 follow-up)

**Today.** `Ec2BuilderAndAmiLifecycle` allows `RunInstances`, `StopInstances`,
`TerminateInstances`, `CreateImage`, the key-pair actions, and `CreateTags` on `*`.
`ShareGoldenAmiWithLabByLaunchPermission` allows `ModifyImageAttribute` and
`ModifySnapshotAttribute` on every image and snapshot in the region.

**Design.** Everything the build creates carries `Purpose = packer-build`. The role can only
launch, stop, terminate, image, tag, and share resources with that tag.

### Packer configuration change (`packer/wazuh-ami.pkr.hcl`)

```diff
   tags = {
     Name    = "cloud-secops-wazuh-base"
     Project = "cloud-secops-lab"
+    Purpose = "packer-build"
     BuiltBy = "Packer"
   }
+
+  # Tag the builder and its volumes at launch (RunInstances TagSpecifications) and the
+  # AMI's snapshots, so the execution role's tag conditions match (2A.3, D-013).
+  run_tags = {
+    Name    = "cloud-secops-packer-builder"
+    Project = "cloud-secops-lab"
+    Purpose = "packer-build"
+  }
+  run_volume_tags = {
+    Project = "cloud-secops-lab"
+    Purpose = "packer-build"
+  }
+  snapshot_tags = {
+    Name    = "cloud-secops-wazuh-base"
+    Project = "cloud-secops-lab"
+    Purpose = "packer-build"
+  }
```

### Policy change (`terraform/packer-build/packer-execution-role.tf`)

This replaces `Ec2BuilderAndAmiLifecycle` and `ShareGoldenAmiWithLabByLaunchPermission`. The
discovery, `PassRole`, instance-profile, and SSM statements are unchanged.

```hcl
locals {
  ec2_arn_prefix = "arn:aws:ec2:${var.aws_region}:${local.account_id}"
  build_tag      = { "aws:RequestTag/Purpose" = "packer-build" }
}

# 1. Launch only a tagged builder and tagged volumes.
{
  Sid       = "RunTaggedBuilderOnly"
  Effect    = "Allow"
  Action    = "ec2:RunInstances"
  Resource  = ["${local.ec2_arn_prefix}:instance/*", "${local.ec2_arn_prefix}:volume/*"]
  Condition = { StringEquals = local.build_tag }
},
# 2. The other resources RunInstances touches: the tagged build subnet and SG, the
#    source image (Canonical-owned), the ENI it creates, and Packer's temp key pair.
{
  Sid      = "RunInstancesInBuildNetwork"
  Effect   = "Allow"
  Action   = "ec2:RunInstances"
  Resource = ["${local.ec2_arn_prefix}:subnet/*", "${local.ec2_arn_prefix}:security-group/*"]
  Condition = { StringEquals = { "ec2:ResourceTag/Purpose" = "packer-build" } }
},
{
  Sid      = "RunInstancesSupportingResources"
  Effect   = "Allow"
  Action   = "ec2:RunInstances"
  Resource = [
    "arn:aws:ec2:${var.aws_region}::image/*",
    "${local.ec2_arn_prefix}:network-interface/*",
    "${local.ec2_arn_prefix}:key-pair/packer_*",
  ]
},
# 3. Tag only at launch time (no re-tagging of existing instances/volumes).
{
  Sid       = "TagBuilderAtLaunch"
  Effect    = "Allow"
  Action    = "ec2:CreateTags"
  Resource  = ["${local.ec2_arn_prefix}:instance/*", "${local.ec2_arn_prefix}:volume/*"]
  Condition = { StringEquals = { "ec2:CreateAction" = "RunInstances" } }
},
# 4. Tag the new AMI and snapshots: request must set Purpose=packer-build, and the
#    resource must not already carry a Purpose tag (blocks re-tagging other images).
{
  Sid      = "TagNewBuildImageAndSnapshots"
  Effect   = "Allow"
  Action   = "ec2:CreateTags"
  Resource = ["arn:aws:ec2:${var.aws_region}::image/*", "arn:aws:ec2:${var.aws_region}::snapshot/*"]
  Condition = {
    StringEquals = local.build_tag
    Null         = { "ec2:ResourceTag/Purpose" = "true" }
  }
},
# 5. Stop, terminate, and image only the tagged builder.
{
  Sid       = "ManageTaggedBuilderOnly"
  Effect    = "Allow"
  Action    = ["ec2:StopInstances", "ec2:TerminateInstances", "ec2:CreateImage"]
  Resource  = "${local.ec2_arn_prefix}:instance/*"
  Condition = { StringEquals = { "ec2:ResourceTag/Purpose" = "packer-build" } }
},
{
  Sid      = "CreateImageOutputs"
  Effect   = "Allow"
  Action   = "ec2:CreateImage"
  Resource = ["arn:aws:ec2:${var.aws_region}::image/*", "arn:aws:ec2:${var.aws_region}::snapshot/*"]
},
# 6. Packer's temporary key pair only.
{
  Sid      = "TempKeyPair"
  Effect   = "Allow"
  Action   = ["ec2:CreateKeyPair", "ec2:DeleteKeyPair"]
  Resource = "${local.ec2_arn_prefix}:key-pair/packer_*"
},
# 7. Share only images and snapshots this build tagged.
{
  Sid       = "ShareTaggedBuildImageWithLab"
  Effect    = "Allow"
  Action    = ["ec2:ModifyImageAttribute", "ec2:ModifySnapshotAttribute"]
  Resource  = ["arn:aws:ec2:${var.aws_region}::image/*", "arn:aws:ec2:${var.aws_region}::snapshot/*"]
  Condition = { StringEquals = { "ec2:ResourceTag/Purpose" = "packer-build" } }
},
```

**Assumptions the test build must confirm:**
- Packer applies `run_tags` and `run_volume_tags` through RunInstances `TagSpecifications`.
- Packer tags the AMI and snapshots before its `ModifyImageAttribute` and
  `ModifySnapshotAttribute` calls.

If the share step is denied because tagging comes later in the plugin's step order, there is
a fallback. Scope statement 7 by share target instead of tag, using the EC2 `ec2:Add/userId`
condition key with the Lab account ID supplied as a variable. Confirm that condition key in
the AWS Service Authorization Reference before relying on it.

**Residual risk.** A role session could still put `Purpose = packer-build` on an *untagged*
existing AMI and then share it. The account-level image block public access
(`block-new-sharing`, already on) prevents making it public. Sharing with an arbitrary account
remains possible until the `ec2:Add/userId` refinement is adopted. Record this in D-013 when
the change is applied.

### Test plan (separate authorized task, Security account)

1. Run `terraform plan` on `packer-build`. Only the inline policy changes, with 0 to add and
   0 to destroy.
2. Apply.
3. Run one full `packer build` with the updated configuration. Expect success.
4. Confirm the new AMI and its snapshot are tagged `Purpose=packer-build` and shared only with
   Lab.
5. Deny tests under an execution-role session, using `--dry-run` so nothing is created.
   `UnauthorizedOperation` is the expected result for each:
   - `ec2 run-instances --dry-run` without the `Purpose` tag
   - against an untagged instance an administrator launched for the test:
     - `ec2 stop-instances --dry-run`
     - `ec2 terminate-instances --dry-run`
     - `ec2 create-tags --dry-run` adding `Purpose=packer-build`
   - `ec2 modify-image-attribute --dry-run` on an image without the tag
6. The administrator terminates the test instance.
7. Record the results in D-013 and CURRENT_STATE.
8. Rollback: revert the commit and re-apply the previous policy, which restores the `*`
   statements.

## 5. Account settings

These settings are regional. Apply them in `us-east-2` in every account. In Management, also
apply them in `us-east-1` and `us-west-2`, where the
[2026-12-07 inventory](../CURRENT_STATE.md#management-workload-inventory-2026-12-07) found
resources.

**Approach.** For the three existing accounts, use the reviewed one-off CLI changes below,
each recorded in CURRENT_STATE. For Development, QA, and Production, use the Terraform form as
part of the 2A.8 account baseline. Run every CLI change under the account's
`AdministratorAccess` profile, after an STS check.

| Setting | Management | Security | Lab | Dev / QA / Prod |
| --- | --- | --- | --- | --- |
| Snapshot block public access `block-all-sharing` | Yes | Yes | Yes | Yes (2A.8) |
| S3 account-level public access block (all four) | Yes, after the recheck | Yes | Yes | Yes (2A.8) |
| EBS encryption by default | Not planned (no EC2) | **No** (D-015) | Yes | Yes (2A.8) |
| Image block public access `block-new-sharing` | Already on | Already on | Already on | Yes (2A.8) |

### Snapshot block public access

`block-all-sharing` blocks every *public* snapshot share. Explicit account shares, including
the D-015 Security → Lab `createVolumePermission`, keep working.

```bash
aws ec2 enable-snapshot-block-public-access --state block-all-sharing --region us-east-2
aws ec2 get-snapshot-block-public-access-state --region us-east-2      # verify
# Rollback:
aws ec2 disable-snapshot-block-public-access --region us-east-2
```

```hcl
resource "aws_ebs_snapshot_block_public_access" "this" {
  state = "block-all-sharing"
}
```

### S3 account-level public access block

In Management, first repeat the read-only check from the inventory. It found no public bucket
and no website hosting, and every CloudFront origin uses OAC.

```bash
aws s3control put-public-access-block --account-id "$ACCOUNT_ID" \
  --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3control get-public-access-block --account-id "$ACCOUNT_ID"      # verify
# Rollback:
aws s3control delete-public-access-block --account-id "$ACCOUNT_ID"
```

```hcl
resource "aws_s3_account_public_access_block" "this" {
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}
```

### EBS encryption by default (Lab, and Development, QA, and Production)

**Not in Security.** Default encryption there would encrypt future Packer AMI snapshots with
the AWS-managed key, which can't be shared, and that breaks the Lab share (D-015). In Lab it's
compatible: launching from the shared unencrypted AMI produces a volume encrypted with Lab's
own key. The Wazuh root volume is already explicitly encrypted (D-019).

```bash
aws ec2 enable-ebs-encryption-by-default --region us-east-2
aws ec2 get-ebs-encryption-by-default --region us-east-2              # verify
# Rollback:
aws ec2 disable-ebs-encryption-by-default --region us-east-2
```

```hcl
resource "aws_ebs_encryption_by_default" "this" {
  enabled = true
}
```

### Image block public access (unchanged)

The setting is already `block-new-sharing` in Management, Security, and Lab (2A.1). New
accounts get it in 2A.8:

```hcl
resource "aws_ec2_image_block_public_access" "this" {
  state = "block-new-sharing"
}
```

## 6. State migration and recovery drill

These follow D-026 and run after the Security and Lab bootstrap applies:

1. Make a fresh encrypted off-machine backup.
2. Per root, in this order: `wazuh-runtime-identity` (Lab), `wazuh-artifacts` (Security),
   `packer-build` (Security, `security` workspace), then `wazuh-project` (Lab, empty state):
   1. Add the account guard and `backend.tf`.
   2. Generate `backend.hcl`.
   3. Run `terraform init -migrate-state`.
   4. Run `terraform plan`. It must show no changes.
   5. Keep the local copy until step 4 is verified.
3. Archive the empty Management `default` state of `packer-build`. Don't migrate it.
4. Recovery drill: with Lab `wazuh-project` on the backend, write a trivial state change,
   restore the previous object version from S3 versioning, and confirm `terraform plan`
   reports the restored state.

## 7. Authorization map

| Change | Type | When | Authorization |
| --- | --- | --- | --- |
| CI workflow, account-ID guard, `.tflint.hcl`, hygiene files | Code only | This change | PR review |
| Bootstrap root code | Code only | This change | PR review |
| Bootstrap apply in Security, then Lab | **AWS change** (creates a bucket) | Next | Separate operator authorization per account |
| Bootstrap apply in Management | **AWS change** | Before 2A.4 | Separate authorization |
| Account guards, `backend.tf`, `required_version`, and `prevent_destroy` in the Phase 1 roots | Code change. Plan shows no resource changes. | With each root's migration | PR review, then per-root migration authorization |
| State migration per Phase 1 root | **AWS change** (writes state to S3) | After its bootstrap | Separate authorization per root |
| Packer config and execution-role tag conditions | Code plus **AWS change** (IAM policy), plus a test build | After the Security migration | Separate authorization, including the test build |
| Snapshot BPA, S3 account PAB, and EBS default encryption in the existing accounts | **AWS change** | After the bootstrap applies | Separate authorization per account and setting |
| checkov enforcing mode | Code only | After the baseline triage is accepted | PR review |
| Recovery drill | **AWS change** (S3 version restore) | After the `wazuh-project` migration | Separate authorization |
