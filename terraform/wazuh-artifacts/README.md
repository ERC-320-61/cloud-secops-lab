# Wazuh artifact layer — Security (D-016)

This root owns the persistent registry and bucket that the Lab runtime pulls from, in the
Security account:
- three private ECR repositories, `cloud-secops-lab/wazuh-{manager,indexer,dashboard}`
  (immutable tags, scan on push), holding the reviewed Wazuh 4.14.7 image digests (D-009)
- the artifact bucket `cloud-secops-lab-artifacts-<SECURITY_ACCOUNT_ID>` (SSE-S3, TLS
  enforced, public access blocked), holding the checksummed configuration bundle under
  `wazuh/` ([D-016](../../docs/DECISIONS.md#d-016--persistent-wazuh-artifact-infrastructure-is-its-own-terraform-root-in-security))
- the repository policies and the bucket policy that grant the Lab runtime role pull and
  read access, and nothing more (D-017)

The Lab role it grants to comes from `terraform/wazuh-runtime-identity/`, applied first. The
disposable runtime, `terraform/wazuh-project/`, consumes this root's outputs
([D-018](../../docs/DECISIONS.md#d-018--break-the-wazuh-artifacts--wazuh-project-circular-dependency-with-a-persistent-lab-identity-root)).

> **Status.** Applied and verified in Security on 2026-11-22 (ten resources, `default`
> workspace). The Wazuh 4.14.7 images and bundle were published on 2026-11-30. **Migrated to
> the D-026 S3 backend on 2026-12-21 PT (2026-12-22 UTC), verified:** the S3 state holds the
> same resources and outputs as the local state did, and `terraform plan` shows no changes
> ([record](../../docs/CURRENT_STATE.md#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21),
> [procedure](../../docs/RUNBOOK.md#root-3--terraformwazuh-artifacts-security)). The live
> state is the S3 object. The former local files are archived outside the repository. Any
> change here is a separately authorized operator task.

## Lifecycle and state

| | |
| --- | --- |
| Account | Security, with the `security-admin` profile (`AdministratorAccess`) |
| Lifecycle | Persistent (D-016, D-021). Not part of the runtime's deploy → destroy cycle. The repositories and the bucket have `prevent_destroy`. |
| State | Security's `cloudguard-tfstate-<ACCOUNT_ID>` bucket, key `wazuh-artifacts/terraform.tfstate` (D-026), with S3 native locking. `init` reuses `terraform/bootstrap/state-backend/backend.security.hcl` with a `key=` override. Workspaces aren't used: the account guard selects the account. |
| Order | Second of the three (D-018): `terraform/wazuh-runtime-identity/`, then this root, then `terraform/wazuh-project/`. |
| Provider lock | `.terraform.lock.hcl` is committed: `hashicorp/aws` 6.57.1. It is one of the four Phase 1 lock files that the runbook's `lockcheck` uses as its reference set (HCSEC-2026-64 freeze). |

## Account guard

The provider has `allowed_account_ids = [var.expected_account_id]`. Terraform refuses to plan
or apply when the session's account isn't the Security account in
`TF_VAR_expected_account_id`. Don't confuse the two account inputs: `expected_account_id` is
the account the root **runs in** (Security). `lab_runtime_role_arn` names the Lab role it
**grants to**. The root still reads its own account ID from `data.aws_caller_identity` for
the bucket name and the registry output. The guard makes sure that ID is Security's.

## Inputs

All account IDs come from the Git-ignored `.env.local` or from another root's output. None
is committed.

| Variable | Source | Notes |
| --- | --- | --- |
| `expected_account_id` | `CLOUDGUARD_SECURITY_ACCOUNT_ID` | Required. Provider account guard. |
| `lab_runtime_role_arn` | output `wazuh_runtime_role_arn` of `terraform/wazuh-runtime-identity/` (Lab, on the Lab S3 backend since 2026-12-17) | Required. Read it with `lab-admin`: `AWS_PROFILE=lab-admin terraform -chdir=terraform/wazuh-runtime-identity output -raw wazuh_runtime_role_arn`. Never invented. |
| `project_name` | default `cloud-secops-lab` | Must match `wazuh-runtime-identity` and `wazuh-project`. The live names derive from it, so leave the default. |
| `aws_region` | default `us-east-2` | Must match the runtime and the Packer build |

## What it manages (10 resources)

| Resource | `prevent_destroy` | Why |
| --- | --- | --- |
| `aws_ecr_repository.wazuh` (three, `for_each`) | **Yes** | Lab pulls the three reviewed, immutable image digests from them, and the runtime bootstrap pins them. A destroy deletes the repositories and their images. Recreating them needs a new publication (RUNBOOK section 4) before any runtime deploy. |
| `aws_s3_bucket.wazuh_artifacts` | **Yes** | Holds the 14 checksummed bundle objects that Lab reads at first boot. The name is fixed by the account ID, so a recreated bucket is empty until the bundle is published again. |
| `aws_ecr_repository_policy.lab_pull` (three) | No | Rebuilt exactly from this code and `lab_runtime_role_arn`. Policy edits are in-place updates. A guard would only block a reviewed change of the grant. |
| `aws_s3_bucket_public_access_block.wazuh_artifacts` | No | Configuration of the guarded bucket, rebuilt exactly from this code. A whole-root `terraform destroy` already fails on the bucket's guard. Removing it alone would be a reviewed code change. |
| `aws_s3_bucket_server_side_encryption_configuration.wazuh_artifacts` | No | Same as the public access block |
| `aws_s3_bucket_policy.wazuh_artifacts` | No | TLS deny and the Lab read grant, rebuilt exactly from this code. Edits are in-place updates. |

The state also holds the data source `data.aws_caller_identity.current`. `prevent_destroy`
changes nothing in AWS and nothing in the plan. It makes any plan that would destroy or
replace a guarded resource fail, including `terraform destroy` of this root. Removing a guard
is a reviewed code change. The [2A.3 design, section 3](../../docs/designs/2A3-iac-safety-baseline.md#3-prevent_destroy-on-persistent-resources)
lists the same two resources.

**Outputs:** `ecr_registry` and `artifact_bucket_name` (for `wazuh-project`),
`ecr_repository_urls` (for the B2 mirror), `ecr_repository_arns` and `artifact_bucket_arn`
(informational).

## Init and plan (after the migration)

Run in bash from the repository root, as in the runbook. Each block checks the account
first. These blocks are for a checkout on a root that **has been migrated**. The first init on
the S3 backend is the migration itself
([runbook](../../docs/RUNBOOK.md#root-3--terraformwazuh-artifacts-security)), so the init
block stops if the state object doesn't exist yet.

```bash
set +H
set -a; . ./.env.local; set +a
R=terraform/wazuh-artifacts
BOOT="$PWD/terraform/bootstrap/state-backend"
```

```bash
# Init: point this checkout at the S3 state. -input=false: never prompt to copy local state.
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  aws s3api head-object --bucket "cloudguard-tfstate-${CLOUDGUARD_SECURITY_ACCOUNT_ID}" \
    --key wazuh-artifacts/terraform.tfstate --query ContentLength --output text
  terraform -chdir="$R" init -reconfigure -input=false \
    -backend-config="$BOOT/backend.security.hcl" \
    -backend-config="key=wazuh-artifacts/terraform.tfstate"
)
```

If `head-object` fails with `404`, the S3 state is missing: don't init. Stop and investigate.
S3 versioning keeps the earlier versions (D-026). After an init, run the runbook's `lockcheck`
(Phase 1 state migration, root 3, step 0b). It must print `lockcheck PASS`.

```bash
# Plan: expect "No changes." and exit code 0. Needs SSO sessions for security-admin and lab-admin.
( set -euo pipefail
  export AWS_PROFILE=security-admin
  export TF_VAR_expected_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  TF_VAR_lab_runtime_role_arn="$(AWS_PROFILE=lab-admin terraform -chdir=terraform/wazuh-runtime-identity output -raw wazuh_runtime_role_arn)"
  export TF_VAR_lab_runtime_role_arn
  test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"
  terraform -chdir="$R" plan -input=false -detailed-exitcode
)
```

Any apply needs its own authorization and a reviewed saved plan.

## Rollback: back to local state

D-026's rollback is to migrate back to local state from the retained copy. The exact blocks
are [runbook root 3 step 6](../../docs/RUNBOOK.md#root-3-step-6--rollback-only-if-step-3-or-4-fails).
In short:
1. Check out code without this root's `backend.tf`: `main` while the migration PR is open,
   or a reviewed revert after it has merged.
2. Move the local leftovers of the migration into the archive (never delete them). Then copy
   the retained pre-migration copy back to `terraform.tfstate` and check its SHA-256.
3. Run `terraform init -migrate-state`. Terraform asks whether to overwrite the state in the
   new `local` backend: the S3 copy has its own lineage. Answer `no`, to keep the restored
   copy.
4. `terraform plan -detailed-exitcode` must exit 0 against the local state.
5. Only if this run created the S3 object, delete it (runbook 6d). With versioning on, the
   delete adds a delete marker and keeps the version as history.

The retained copy matches the live resources only until the first apply on the S3 backend.
After an apply, migrate the **current** S3 state back instead: skip the restore in step 2,
and answer `yes` when step 3 offers to copy the existing state to the new `local` backend.
