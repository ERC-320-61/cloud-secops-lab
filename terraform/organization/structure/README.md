# Organization structure — Management (D-023, D-027, Phase 2A.5)

This root creates the five [D-023](../../../docs/DECISIONS.md#d-023--organization-ou-structure-and-workload-placement)
OUs and moves the existing Security and Lab member accounts into them. It works inside the
[D-027](../../../docs/DECISIONS.md#d-027--organization-management-boundary) boundary: Terraform
owns the OUs and account placement, and never the organization resource itself.

> **Status: applied and verified (2026-12-08).** See the
> [apply record](../../../docs/CURRENT_STATE.md#phase-2a5-organization-structure-applied-2026-12-0708).
> Any change is a separately authorized operator task. Follow
> [RUNBOOK, Phase 2A.5](../../../docs/RUNBOOK.md#phase-2a5--organization-structure).

## Lifecycle and state

| | |
| --- | --- |
| Account | Management, with the `cloudguard-admin` profile (`AdministratorAccess`) |
| Lifecycle | Persistent (D-021). Every OU and account has `prevent_destroy`. |
| State | Management's `cloudguard-tfstate-<ACCOUNT_ID>` bucket, key `organization/structure/terraform.tfstate` (D-026). `init` reuses `terraform/bootstrap/state-backend/backend.management.hcl` with a `key=` override. |
| Prerequisites | The D-025 organization trail is recording (2A.4, verified 2026-12-08), so every change here lands in durable audit evidence. |
| Provider lock | `.terraform.lock.hcl` is committed, a byte-for-byte copy of the bootstrap root's: `hashicorp/aws` 6.57.1, with hashes identical to the four Phase 1 lock files: the September hashes plus the reviewed `darwin_arm64` `h1:` (HCSEC-2026-64 freeze). |

## Inputs

All values come from the Git-ignored `.env.local`. None is committed.

| Variable | Source | Notes |
| --- | --- | --- |
| `expected_account_id` | `CLOUDGUARD_MANAGEMENT_ACCOUNT_ID` | Provider account guard (`allowed_account_ids`) |
| `security_account_id` | `CLOUDGUARD_SECURITY_ACCOUNT_ID` | Import ID. Must not be the Management account. |
| `lab_account_id` | `CLOUDGUARD_LAB_ACCOUNT_ID` | Import ID. Must differ from Management and Security. |
| `security_account_email` | `CLOUDGUARD_SECURITY_ACCOUNT_EMAIL` | `sensitive`. Must equal the account's current root email. Runbook step 0 reads it read-only. |
| `lab_account_email` | `CLOUDGUARD_LAB_ACCOUNT_EMAIL` | Same, for Lab |
| `aws_region` | default `us-east-2` | Organizations is global. This only picks the API endpoint. |

## What it manages

| Resource | Notes |
| --- | --- |
| `aws_organizations_organizational_unit.security` | `Security`, under the root |
| `aws_organizations_organizational_unit.sandbox` | `Sandbox`, under the root |
| `aws_organizations_organizational_unit.workloads` | `Workloads`, under the root |
| `aws_organizations_organizational_unit.nonproduction` | `NonProduction`, under Workloads |
| `aws_organizations_organizational_unit.production` | `Production`, under Workloads |
| `aws_organizations_account.security` | **Imported.** Name `Security`, moved to the Security OU |
| `aws_organizations_account.lab` | **Imported.** Name `Lab`, moved to the Sandbox OU |

Account settings:
- `close_on_deletion = false` and `prevent_destroy`.
- `ignore_changes = [role_name, iam_user_access_to_billing]`. The Organizations API can't
  read these back after account creation.
- The `import` blocks take the account IDs from variables (Terraform 1.6 and later).
- The accounts' `name` values must match their current names exactly. Runbook step 0 checks
  this before any plan.

All resources get the default tags `Project`, `Purpose = org-structure`, `Lifecycle`, and
`ManagedBy`. The two accounts also declare `Environment` (`Security`, `Lab`). Before
Terraform they carried a hand-applied, misspelled `Enviornment` key with the same values. The
first apply deliberately replaces it with the correct spelling.

The `check "trusted_access_intact"` block reads the organization data source. It warns at plan
time if `cloudtrail`, `iam`, or `sso` trusted access is missing. It never changes anything.

**Outputs:** `root_id`, `organizational_unit_ids` (map by OU name), and `account_parents`
(map of the `security` and `lab` accounts to their parent OU IDs).

## What it does NOT manage (D-027)

- **`aws_organizations_organization`.** It's read through its data source only. Trusted
  service access, enabled policy types (including the SCP type enabled in 2A.5), and the
  feature set change only through reviewed, recorded CLI steps in the RUNBOOK. Managing
  that one resource in Terraform would put `aws_service_access_principals` and
  `enabled_policy_types` for the whole organization in one list, where drift or an omission
  disables IAM Identity Center, IAM delegated administration (D-024), or the organization
  trail (D-025).
- **The Management account.** It stays at the root and is not imported.
- **Organization policies.** No SCP, RCP, or other policy content or attachment. SCPs are
  2A.7.
- **New accounts.** Not yet. In 2A.8, Development, QA, and Production will be created by this
  root, with `parent_id` set to their target OU.

## Rollback

See [RUNBOOK, Phase 2A.5, step 7](../../../docs/RUNBOOK.md#step-7--rollback). In short, in
this order:
1. Disable the SCP policy type with the CLI, only while no custom SCP is attached.
2. Move the accounts back: set both accounts' `parent_id` to `local.root_id` in a reviewed
   change, plan (expect **2 to change**, nothing else), and apply.
3. Delete OUs only if needed. They must be empty, and their `prevent_destroy` must be removed
   in a reviewed change first.

**Never let Terraform destroy an account resource.** To stop managing an account, replace its
resource with a `removed` block:

```hcl
removed {
  from = aws_organizations_account.lab
  lifecycle {
    destroy = false
  }
}
```
