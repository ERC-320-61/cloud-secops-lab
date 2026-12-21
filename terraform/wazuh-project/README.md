# Wazuh runtime — Lab (disposable, D-006)

This root deploys the single-node Wazuh runtime in Lab: a private VPC and subnet with no
internet gateway or NAT (D-002), the S3 gateway endpoint and five interface endpoints, two
security groups, and one EC2 instance from the Security golden AMI. Administration goes
through SSM only (D-001).

The root creates no IAM role, ECR repository or S3 bucket. It consumes, through required
inputs:
- the instance profile from `terraform/wazuh-runtime-identity/` (Lab, persistent,
  [D-018](../../docs/DECISIONS.md#d-018--break-the-wazuh-artifacts--wazuh-project-circular-dependency-with-a-persistent-lab-identity-root))
- the ECR registry and the artifact bucket from `terraform/wazuh-artifacts/` (Security,
  persistent, D-016/D-017)

> **Status.** Deployed, validated and destroyed on 2026-12-03: 13 resources, `default`
> workspace ([teardown record](../../docs/CURRENT_STATE.md#december-3-lab-runtime-teardown-results)).
> The local state held 0 resources and 0 outputs from then on. **Migrated to the D-026 S3
> backend on 2026-12-21 (UTC)** and verified with the empty-state check, step 4b
> ([procedure](../../docs/RUNBOOK.md#root-2--terraformwazuh-project-lab),
> [record](../../docs/CURRENT_STATE.md#phase-1-state-migration-root-2-migrated-and-verified-2026-12-21)).
> Terraform copied nothing, so the S3 key has no object yet. The former local files are
> archived outside the repository. Each deploy and each destroy is a separately authorized
> operator task.

## Lifecycle and state

| | |
| --- | --- |
| Account | Lab, with the `lab-admin` profile (`AdministratorAccess`) |
| Lifecycle | **Disposable** ([D-006](../../docs/DECISIONS.md#d-006--temporary-environment-lifecycle), D-021): deploy → test → validate → document → destroy. **No resource here has `prevent_destroy`, on purpose.** A guard would block the `terraform destroy` that ends every cycle ([2A.3 design, section 3](../../docs/designs/2A3-iac-safety-baseline.md#3-prevent_destroy-on-persistent-resources)). The persistent resources the runtime uses belong to other roots, so this root's destroy never touches them. |
| State | Lab's `cloudguard-tfstate-<ACCOUNT_ID>` bucket, key `wazuh-project/terraform.tfstate` (D-026), with S3 native locking. `init` reuses `terraform/bootstrap/state-backend/backend.lab.hcl` with a `key=` override. Workspaces aren't used: the account guard selects the account. |
| State object | **None yet (2026-12-21).** The local state was empty, and Terraform doesn't copy an empty local state when it first configures a backend. The migration wrote no object (`POST_OBJECT=absent`), and the key has no version history. The first object appears with the first state write, which is the next deploy or the recovery drill. Terraform reads a missing object as "no state". |
| Order | Third of the three (D-018): `terraform/wazuh-runtime-identity/`, then `terraform/wazuh-artifacts/`, then this root. |
| Provider lock | `.terraform.lock.hcl` is committed: `hashicorp/aws` 6.57.1. It is one of the four Phase 1 lock files that the runbook's `lockcheck` uses as its reference set (HCSEC-2026-64 freeze). |

## Account guard

The provider has `allowed_account_ids = [var.expected_account_id]`. Terraform refuses to plan,
apply or destroy when the session's account isn't the Lab account in
`TF_VAR_expected_account_id`. The guard only acts when Terraform configures the AWS provider.
`init`, `validate` and the `state` commands don't do that, and the migration procedure runs
nothing else. The guard's first real check is therefore the plan of the next deploy (RUNBOOK
section 5a).

## Inputs

All account IDs come from the Git-ignored `.env.local`. None is committed.

| Variable | Source | Notes |
| --- | --- | --- |
| `expected_account_id` | `CLOUDGUARD_LAB_ACCOUNT_ID` | Required. Provider account guard. |
| `wazuh_ami_id` | The Security golden AMI shared to Lab (D-015). RUNBOOK section 5a passes it with `-var`. | Required, no default. Built by Packer in Security ([RUNBOOK section 1](../../docs/RUNBOOK.md#1-build-the-wazuh-base-ami-packer--security-infrastructure-verified)). |
| `wazuh_ecr_registry` | `terraform/wazuh-artifacts` output `ecr_registry` | Required. Validated as `<12-digit account>.dkr.ecr.<region>.amazonaws.com`. Used by the user-data for `docker login` and the pulls. |
| `wazuh_artifact_bucket_name` | `terraform/wazuh-artifacts` output `artifact_bucket_name` | Required. The user-data syncs the Wazuh bundle from it. |
| `wazuh_runtime_instance_profile_name` | `terraform/wazuh-runtime-identity` output `wazuh_runtime_instance_profile_name` | Required. Attached to the instance by name. |
| `aws_region` | default `us-east-2` | RUNBOOK section 5a also passes it with `-var`. |
| `availability_zone`, `vpc_cidr`, `subnet_cidr` | defaults `us-east-2a`, `10.0.0.0/16`, `10.0.1.0/24` | |
| `wazuh_instance_type` | default `c5a.xlarge` | |
| `project_name` | default `cloud-secops-lab` | Must match `wazuh-runtime-identity` and `wazuh-artifacts`. Leave the default. |

Only `plan`, `apply` and `destroy` need these values. `init`, `validate` and the `state`
commands don't.

## What it manages (13 resources when deployed)

| Resource | Notes |
| --- | --- |
| `aws_vpc.secops_lab_vpc` | `10.0.0.0/16`, DNS support and hostnames on |
| `aws_subnet.private_1` | `10.0.1.0/24` in `us-east-2a` |
| `aws_route_table.private_1_rt`, `aws_route_table_association.private_1` | No internet route: no IGW, no NAT (D-002) |
| `aws_vpc_endpoint.s3_gateway` | S3 gateway endpoint on the private route table |
| `aws_vpc_endpoint.interface_endpoints` (5) | `ssm`, `ssmmessages`, `ec2messages`, `ecr.api`, `ecr.dkr` |
| `aws_security_group.vpc_endpoints` | HTTPS from the subnet to the interface endpoints |
| `aws_security_group.wazuh_ec2` | No ingress. Egress 443 to the interface endpoints and the S3 prefix list only (D-019). |
| `aws_instance.wazuh` | No public IP, IMDSv2 required, encrypted 50 GiB `gp3` root volume (D-019) |

**Outputs:** `instance_id`, `ssm_start_session_command` and `security_group_id`.

## Init (after the migration)

Run in bash from the repository root, as in the runbook. The block checks the account first.
It is for a checkout on a root that **has been migrated**. The first init on the S3 backend
is the migration itself ([runbook](../../docs/RUNBOOK.md#root-2--terraformwazuh-project-lab)).

```bash
set -a; . ./.env.local; set +a
R=terraform/wazuh-project
BOOT="$PWD/terraform/bootstrap/state-backend"
```

```bash
# Init: point this checkout at the S3 state. -input=false: never prompt to copy local state.
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  B="cloudguard-tfstate-${CLOUDGUARD_LAB_ACCOUNT_ID}"; K=wazuh-project/terraform.tfstate
  if out="$(aws s3api head-object --bucket "$B" --key "$K" --query ContentLength --output text 2>&1)"; then
    echo "state object: $out bytes"
  else
    [[ "$out" == *"(404)"* ]] || { echo "STOP: head-object failed, and not with 404" >&2; exit 1; }
    read -r v d < <(aws s3api list-object-versions --bucket "$B" --prefix "$K" \
      --query "[length(Versions[?Key=='$K'] || \`[]\`), length(DeleteMarkers[?Key=='$K'] || \`[]\`)]" --output text)
    [ "$v" -eq 0 ] && [ "$d" -eq 0 ] \
      || { echo "STOP: no current state object, but $v versions and $d delete markers. Investigate first." >&2; exit 1; }
    echo "no state object yet, and no history: nothing has written this root's state since the migration"
  fi
  terraform -chdir="$R" init -reconfigure -input=false \
    -backend-config="$BOOT/backend.lab.hcl" \
    -backend-config="key=$K"
)
```

- A missing object with no history is normal until the first apply on S3.
- A missing object **with** history means a state object was deleted. Don't init. Restore
  the version from S3 versioning first (D-026). There is one exception: a rolled-back
  migration attempt that the record lists ([runbook step 6d](../../docs/RUNBOOK.md#root-2-step-6--rollback-only-if-step-3-or-4-fails)),
  if nothing ran after it.
- After an init, run the runbook's `lockcheck` (Phase 1 state migration, root 2, step 0b). It
  must print `lockcheck PASS`.

## Deploy and teardown

These are [RUNBOOK section 5](../../docs/RUNBOOK.md#5-review-and-deploy-the-lab-runtime)
(plan, then apply after separate authorization) and
[section 10](../../docs/RUNBOOK.md#10-terraform-teardown--the-lab-runtime-only) (teardown).
Both need `TF_VAR_expected_account_id` and the four required inputs above. With no runtime
deployed, a plan proposes the whole runtime: 13 to add. It never shows "No changes.", so
this root has no no-change plan check.

## Rollback: back to local state

D-026's rollback is to migrate back to local state from the retained copy. The exact blocks
are [runbook step 6](../../docs/RUNBOOK.md#root-2-step-6--rollback-only-if-step-3-or-4-fails).
In short:
1. Check out code without `backend.tf`: `main` while the migration PR is open, or a reviewed
   revert after it has merged.
2. Move the local leftovers into the archive (never delete them). Copy **both** retained
   pre-migration copies back, `terraform.tfstate` and `terraform.tfstate.backup`, and check
   their SHA-256.
3. Run `terraform init -migrate-state`. Both states are empty, so Terraform isn't expected to
   ask anything. If it asks, press Ctrl-C and stop.
4. Check that the backend setting is gone, the restored files are unchanged, `state list`
   prints nothing, and `validate` passes. There is no plan: on an empty state it proposes the
   whole runtime.
5. Only if this run created an S3 object, delete it. If `head-object` gives `404`, there is
   nothing to delete. Otherwise the conditions are in runbook step 6d. With versioning on,
   the delete adds a delete marker and keeps the version as history.

The retained copies match AWS only until the first apply on the S3 backend. After an apply,
migrate the **current** S3 state back instead: skip the restore in step 2, and answer `yes`
when step 3 offers to copy the existing state to the new `local` backend.
