# Packer build infrastructure — Security (D-012, D-013)

This root owns the persistent infrastructure that `packer build` uses in the Security account
([D-014](../../docs/DECISIONS.md#d-014--adopt-the-three-account-model-management--security--lab)):
- the build network
  ([D-012](../../docs/DECISIONS.md#d-012--persistent-dedicated-packer-build-network-ephemeral-builder-via-ssm)):
  VPC `10.10.0.0/24`, one subnet, an Internet Gateway with its default route, and a builder
  security group with no ingress. Packer finds them by tag filters (`Project`, `Purpose` and
  each resource's `Name`), which `packer/wazuh-ami.pkr.hcl` repeats verbatim.
- the builder's SSM role and instance profile, which Packer attaches to the temporary builder
  by name
- the Packer execution role
  ([D-013](../../docs/DECISIONS.md#d-013--least-privilege-iam-identity-for-running-packer-pb-4)),
  which the `CloudGuardOperator` identity (`security` profile) assumes for every Packer AWS
  call. Its policy includes the launch-permission grants that share the golden AMI with Lab
  ([D-015](../../docs/DECISIONS.md#d-015--golden-ami-owned-by-security-shared-to-lab-by-launch-permission)).

The builder itself is ephemeral: Packer creates and terminates it. Nothing in this root is
part of the Wazuh runtime's deploy → destroy cycle.

> **Status.** Applied in Security in the local `security` workspace (12 resources, live
> verified on 2026-11-22). The same code was first applied in Management, in the `default`
> workspace, and retired there on 2026-11-22: that state was empty (serial 29). **Migrated to
> the D-026 S3 backend on 2026-12-21 PT (2026-12-22 UTC), verified:** the `security` state
> was promoted to the default workspace, the S3 state holds the same resources and outputs,
> and `terraform plan` in the default workspace shows no changes
> ([record](../../docs/CURRENT_STATE.md#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21),
> [procedure](../../docs/RUNBOOK.md#root-4--terraformpacker-build-security)). The live state
> is the S3 object, in the default workspace: never set `TF_WORKSPACE=security`. The former
> `security` state, the workspace directory, and the Management state and its two backups
> are archived outside the repository. Any change here is a separately authorized operator
> task.

## Lifecycle and state

| | |
| --- | --- |
| Account | Security, with the `security-admin` profile (`AdministratorAccess`). Routine Packer builds use `security` (`CloudGuardOperator`) and assume the execution role. They don't run Terraform. |
| Lifecycle | Persistent (D-012, D-021). The build VPC, the subnet and the execution role have `prevent_destroy`. |
| State | Security's `cloudguard-tfstate-<ACCOUNT_ID>` bucket, key `packer-build/terraform.tfstate` (D-026), with S3 native locking, in the **default** workspace. `init` reuses `terraform/bootstrap/state-backend/backend.security.hcl` with a `key=` override. |
| Workspaces | Not used any more: the account guard selects the account. Until the migration (2026-12-21 PT), the local `security` workspace held the Security state, and `default` held the retired Management state. The migration first promoted the `security` state to `default` and archived the Management files and the workspace directory outside the repository. Only `default` reached S3 (D-026), and it is the only workspace on the S3 backend. Never set `TF_WORKSPACE=security` for this root. |
| Order | Independent of the three Wazuh roots. Apply it before any `packer build`. |
| Provider lock | `.terraform.lock.hcl` is committed: `hashicorp/aws` 6.57.1. It is one of the four Phase 1 lock files that the runbook's `lockcheck` uses as its reference set (HCSEC-2026-64 freeze). |

## Account guard

The provider has `allowed_account_ids = [var.expected_account_id]`. Terraform refuses to plan
or apply when the session's account isn't the Security account in
`TF_VAR_expected_account_id`. Before the guard, only the workspace name and the SSO profile
kept a Security apply out of Management. That was the case the guard closes. The root still
reads its account ID from `data.aws_caller_identity` for the execution role's trust and
policy, and the guard makes sure it is Security's.

## Inputs

| Variable | Source | Notes |
| --- | --- | --- |
| `expected_account_id` | `CLOUDGUARD_SECURITY_ACCOUNT_ID` from the Git-ignored `.env.local` | Required. Provider account guard. |
| `project_name` | default `cloud-secops-lab` | The resource names and the Packer filters derive from it. Leave the default. |
| `aws_region`, `availability_zone` | defaults `us-east-2`, `us-east-2a` | Must match the Packer build region |
| `build_vpc_cidr`, `build_subnet_cidr` | default `10.10.0.0/24` each | Must not overlap the runtime's `10.0.0.0/16`. A change replaces the VPC or the subnet, which `prevent_destroy` blocks. |
| `identity_center_region`, `operator_permission_set_name` | defaults `us-east-2`, `CloudGuardOperator` | Build the execution role's trust pattern for `AWSReservedSSO_CloudGuardOperator_*` |

## What it manages (12 resources)

| Resource | `prevent_destroy` | Why |
| --- | --- | --- |
| `aws_vpc.build` | **Yes** | The build network anchor (D-012). Replacing it replaces everything in it, and Packer's `vpc_filter` finds nothing, or the wrong VPC, while that runs. |
| `aws_subnet.build` | **Yes** | Packer launches every builder into it through `subnet_filter`, which fails rather than choose among several. Its CIDR and AZ are the reviewed D-012 layout, and a changed default would replace it. The 2A.3 design listed the VPC and the role only. The subnet was added on 2026-12-21. |
| `aws_iam_role.packer_execution` | **Yes** | The identity every `packer build` assumes (D-013). The `CloudGuardOperator` permission set and `PKR_VAR_packer_execution_role_arn` name it. A recreated role, even with the same name, gets a new unique ID, and nothing can build until it exists again. |
| `aws_iam_role_policy.packer_execution` | No | Inline policy text, rebuilt exactly from this code. Least-privilege edits are in-place updates, and a guard would block them if they replaced it. |
| `aws_internet_gateway.build`, `aws_route_table.build`, `aws_route.build_default`, `aws_route_table_association.build` | No | Leaves of the guarded VPC, rebuilt exactly from this code. Nothing outside the root refers to their IDs. |
| `aws_security_group.build` | No | Rebuilt with the same name and tags, so Packer's `security_group_filter` finds it again. Rule changes are in-place updates. |
| `aws_iam_role.build_ssm`, `aws_iam_role_policy_attachment.build_ssm_core`, `aws_iam_instance_profile.build_ssm` | No | Used only by the temporary builder, by name. A recreated role and profile keep their names and ARNs, so Packer's `iam_instance_profile` and the execution role's `iam:PassRole` and `iam:GetInstanceProfile` grants still match. |

The state also holds the data source `data.aws_caller_identity.current`. `prevent_destroy`
changes nothing in AWS and nothing in the plan. It makes any plan that would destroy or
replace a guarded resource fail, including `terraform destroy` of this root. Removing a guard
is a reviewed code change. The checkov triage's empty default security group for this root
([#16](../../docs/designs/checkov-baseline.md)) isn't in this change: it would add a
resource, and the migration requires a plan with no changes.

**Outputs:** `packer_execution_role_arn` (Packer's required `packer_execution_role_arn`, via
`PKR_VAR_packer_execution_role_arn`), and for operators and cross-checks
`build_vpc_id`, `build_subnet_id`, `build_security_group_id`, `build_instance_profile_name`,
`build_ssm_role_arn` and `packer_selectors`. Packer itself reads none of them.

## Init and plan (after the migration)

Run in bash from the repository root, as in the runbook. Each block checks the account
first. These blocks are for a checkout on a root that **has been migrated**. The first init on
the S3 backend is the migration itself, with the promotion before it
([runbook](../../docs/RUNBOOK.md#root-4--terraformpacker-build-security)). A checkout from
before the migration still has the `security` workspace selected in `.terraform/environment`
and the old local state files. Don't use it to init: Terraform would offer to migrate those.
Use a clean checkout.

```bash
set +H
unset TF_WORKSPACE
set -a; . ./.env.local; set +a
R=terraform/packer-build
BOOT="$PWD/terraform/bootstrap/state-backend"
```

```bash
# Init: point this checkout at the S3 state. -input=false: never prompt to copy local state.
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  [ -z "$(find "$R" -path "$R/.terraform" -prune -o -name '*.tfstate*' -print)" ] \
    || { echo "STOP: local state files in $R. Use a clean checkout." >&2; exit 1; }
  aws s3api head-object --bucket "cloudguard-tfstate-${CLOUDGUARD_SECURITY_ACCOUNT_ID}" \
    --key packer-build/terraform.tfstate --query ContentLength --output text
  terraform -chdir="$R" init -reconfigure -input=false \
    -backend-config="$BOOT/backend.security.hcl" \
    -backend-config="key=packer-build/terraform.tfstate"
  test "$(terraform -chdir="$R" workspace show)" = default
)
```

If `head-object` fails with `404`, the S3 state is missing: don't init. Stop and investigate.
S3 versioning keeps the earlier versions (D-026). After an init, run the runbook's `lockcheck`
(Phase 1 state migration, root 3, step 0b). It must print `lockcheck PASS`.

```bash
# Plan: expect "No changes." and exit code 0. No TF_WORKSPACE: the default workspace.
( set -euo pipefail
  [ -z "${TF_WORKSPACE+x}" ] || { echo "STOP: unset TF_WORKSPACE" >&2; exit 1; }
  export AWS_PROFILE=security-admin
  export TF_VAR_expected_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"
  terraform -chdir="$R" plan -input=false -detailed-exitcode
)
```

For a Packer build, read the role ARN from the S3 state
([runbook section 1b](../../docs/RUNBOOK.md#1b-build-the-ami)):
`AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/packer-build output -raw packer_execution_role_arn`.
Any apply needs its own authorization and a reviewed saved plan.

## Rollback: back to local state

D-026's rollback is to migrate back to local state from the retained copies. The exact blocks
are [runbook root 4 step 6](../../docs/RUNBOOK.md#root-4-step-6--rollback-only-if-step-3-or-4-fails).
It runs in two halves:
1. **Undo the migration, on the promoted layout.** Check out code without this root's
   `backend.tf`. Restore the retained copy of the `security` state as the default
   workspace's `terraform.tfstate`. Run `terraform init -migrate-state` and answer `no` when
   it offers to overwrite the restored copy. Then `terraform plan -detailed-exitcode` must
   exit 0, with no `TF_WORKSPACE`. Delete the S3 object only if this run created it.
2. **Undo the promotion.** Put back the original files byte for byte from the pre-flight
   copies: the empty Management `terraform.tfstate`, both of its backups,
   `terraform.tfstate.d/security/terraform.tfstate`, and `.terraform/environment`
   (`security`). Check every SHA-256.

If only the promotion ran (no migration yet), the second half alone restores the root
([runbook root 4 step 1c](../../docs/RUNBOOK.md#root-4-step-1c--undo-the-promotion)).

The retained copies match the live resources only until the first apply on the S3 backend.
After an apply, migrate the **current** S3 state back instead.
