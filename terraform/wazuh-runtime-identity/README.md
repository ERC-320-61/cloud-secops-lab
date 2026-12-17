# Wazuh runtime identity — Lab (D-018)

This root owns the IAM role and instance profile of the Wazuh runtime EC2 instance in Lab.
[D-018](../../docs/DECISIONS.md#d-018--break-the-wazuh-artifacts--wazuh-project-circular-dependency-with-a-persistent-lab-identity-root)
split it out of `terraform/wazuh-project/` to break a circular dependency:
- This identity exists before `terraform/wazuh-artifacts/` (Security) grants it ECR pull and
  S3 read, so that grant is a single apply.
- The disposable runtime, `terraform/wazuh-project/`, only consumes it.
- The role's own ECR and S3 permissions are built from `security_account_id` plus the naming
  convention shared with `terraform/wazuh-artifacts/`, not from a live output. This root
  depends on no other root.

> **Status.** Applied and verified in Lab on 2026-11-22 (five resources, `default`
> workspace). **Migrated to the D-026 S3 backend on 2026-12-17 (UTC), verified:** the S3
> state holds the same resources and outputs as the local state did, and `terraform plan`
> shows no changes
> ([record](../../docs/CURRENT_STATE.md#phase-1-state-migration-root-1-migrated-and-verified-2026-12-17),
> [procedure](../../docs/RUNBOOK.md#phase-1-state-migration)). The live state is the S3
> object. The former local files are archived outside the repository. Any change here is a
> separately authorized operator task.

## Lifecycle and state

| | |
| --- | --- |
| Account | Lab, with the `lab-admin` profile (`AdministratorAccess`) |
| Lifecycle | Persistent (D-018, D-021). Not part of the runtime's deploy → destroy cycle. The role and the instance profile have `prevent_destroy`. |
| State | Lab's `cloudguard-tfstate-<ACCOUNT_ID>` bucket, key `wazuh-runtime-identity/terraform.tfstate` (D-026), with S3 native locking. `init` reuses `terraform/bootstrap/state-backend/backend.lab.hcl` with a `key=` override. Workspaces aren't used: the account guard selects the account. |
| Order | First of the three (D-018): this root, then `terraform/wazuh-artifacts/`, then `terraform/wazuh-project/`. |
| Provider lock | `.terraform.lock.hcl` is committed: `hashicorp/aws` 6.57.1. It is one of the four Phase 1 lock files that the runbook's `lockcheck` uses as its reference set (HCSEC-2026-64 freeze). |

## Account guard

The provider has `allowed_account_ids = [var.expected_account_id]`. Terraform refuses to plan
or apply when the session's account isn't the Lab account in `TF_VAR_expected_account_id`.
Don't confuse the two account variables: `expected_account_id` is the account the root **runs
in** (Lab). `security_account_id` is the account it **grants against** (Security). No existing
variable held the Lab ID before the guard was added.

## Inputs

All account IDs come from the Git-ignored `.env.local`. None is committed.

| Variable | Source | Notes |
| --- | --- | --- |
| `expected_account_id` | `CLOUDGUARD_LAB_ACCOUNT_ID` | Required. Provider account guard. |
| `security_account_id` | `CLOUDGUARD_SECURITY_ACCOUNT_ID` | Required. Builds the three ECR repository ARNs and the artifact bucket ARN. |
| `project_name` | default `cloud-secops-lab` | Must match `wazuh-artifacts` and `wazuh-project`. The live resource names derive from it, so leave the default. |
| `aws_region` | default `us-east-2` | Must match `wazuh-artifacts` |

## What it manages (5 resources)

| Resource | `prevent_destroy` | Why |
| --- | --- | --- |
| `aws_iam_role.wazuh_ec2` | **Yes** | Security's ECR repository policies and S3 bucket policy grant this role by ARN. A recreated role, even with the same name, gets a new unique ID and loses those grants until Security re-applies `wazuh-artifacts`, the re-apply D-018 removed. |
| `aws_iam_instance_profile.wazuh_ec2` | **Yes** | `terraform/wazuh-project/` launches the runtime with this profile by name. Destroying or replacing it breaks the next runtime deploy, and the credentials of a running instance. |
| `aws_iam_role_policy_attachment.wazuh_ssm` | No | Attaches the AWS managed `AmazonSSMManagedInstanceCore`. Nothing outside this root refers to the attachment, and recreating it restores exactly the same access. A guard would only block a reviewed change of the attached policy. |
| `aws_iam_role_policy.wazuh_ecr_pull` | No | Inline policy text, rebuilt from this code. Content edits are in-place updates, and nothing outside the role refers to it. A guard would block reviewed least-privilege changes that rename or replace it. |
| `aws_iam_role_policy.wazuh_s3_config_read` | No | Same as `wazuh_ecr_pull` |

`prevent_destroy` changes nothing in AWS and nothing in the plan. It makes any plan that
would destroy or replace a guarded resource fail, including `terraform destroy` of this root.
Removing a guard is a reviewed code change.

**Outputs:** `wazuh_runtime_role_arn` (for `wazuh-artifacts` `lab_runtime_role_arn`),
`wazuh_runtime_role_name`, and `wazuh_runtime_instance_profile_name` (for `wazuh-project`).

## Init and plan (after the migration)

Run in bash from the repository root, as in the runbook. Each block checks the account
first. These blocks are for a checkout on a root that **has been migrated**. The first init on
the S3 backend is the migration itself
([runbook](../../docs/RUNBOOK.md#phase-1-state-migration)), so the init block stops if the
state object doesn't exist yet.

```bash
set -a; . ./.env.local; set +a
R=terraform/wazuh-runtime-identity
BOOT="$PWD/terraform/bootstrap/state-backend"
```

```bash
# Init: point this checkout at the S3 state. -input=false: never prompt to copy local state.
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  aws s3api head-object --bucket "cloudguard-tfstate-${CLOUDGUARD_LAB_ACCOUNT_ID}" \
    --key wazuh-runtime-identity/terraform.tfstate --query ContentLength --output text
  terraform -chdir="$R" init -reconfigure -input=false \
    -backend-config="$BOOT/backend.lab.hcl" \
    -backend-config="key=wazuh-runtime-identity/terraform.tfstate"
)
```

If `head-object` fails with `404`, the S3 state is missing: don't init. Stop and investigate.
S3 versioning keeps the earlier versions (D-026).
After an init, run the runbook's `lockcheck` (Phase 1 state migration, step 0b). It must
print `lockcheck PASS`.

```bash
# Plan: expect "No changes." and exit code 0.
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  export TF_VAR_expected_account_id="$CLOUDGUARD_LAB_ACCOUNT_ID"
  export TF_VAR_security_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"
  terraform -chdir="$R" plan -input=false -detailed-exitcode
)
```

Any apply needs its own authorization and a reviewed saved plan.

## Rollback: back to local state

D-026's rollback is to migrate back to local state from the retained copy. The exact blocks
are [runbook step 6](../../docs/RUNBOOK.md#step-6--rollback-only-if-step-3-or-4-fails). In
short:
1. Check out code without `backend.tf`: `main` while the migration PR is open, or a reviewed
   revert after it has merged.
2. Move the local leftovers of the migration into the archive (never delete them). Then copy
   the retained pre-migration copy back to `terraform.tfstate` and check its SHA-256.
3. Run `terraform init -migrate-state`. Terraform asks whether to overwrite the state in the
   new `local` backend: the S3 copy has its own lineage, so it doesn't count as the same
   state. Answer `no`, to keep the restored copy.
4. `terraform plan -detailed-exitcode` must exit 0 against the local state.
5. Only if this run created the S3 object, delete it. The pre-flight saw `404`, and either the
   object's lineage is the one the migration recorded (`postmigration.env`), or, without that
   record, its resources and outputs are identical to the pre-migration copy's. The lineage
   can't be compared with the local state's: the migration gives the S3 copy a new lineage.
   With versioning on, the delete adds a delete marker and keeps the version as history.

The retained copy matches the live resources only until the first apply on the S3 backend.
After an apply, migrate the **current** S3 state back instead: skip the restore in step 2,
and answer `yes` when step 3 offers to copy the existing state to the new `local` backend.
