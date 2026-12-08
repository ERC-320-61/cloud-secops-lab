# Bootstrap: per-account Terraform state backend (D-026)

This root creates one S3 state bucket in one AWS account, named
`cloudguard-tfstate-<account-id>` in `us-east-2`. It then moves its own state into that bucket,
under the key `bootstrap/state-backend/terraform.tfstate`. See
[D-026](../../../docs/DECISIONS.md#d-026--per-account-terraform-state-backends) for the decision.

> **Status: applied in Security, Lab and Management on 2026-12-07; Development, QA and
> Production follow in 2A.8.** Evidence is in
> [CURRENT_STATE](../../../docs/CURRENT_STATE.md#d-026-state-backends-bootstrapped-2026-12-07).
> Each new account's apply is a separately authorized operator task.

## What it creates

| Setting | Value |
| --- | --- |
| Bucket | `cloudguard-tfstate-<account-id>`, `us-east-2`, `prevent_destroy` |
| Versioning | Enabled. Noncurrent versions expire after 90 days, but the newest 10 noncurrent versions are always kept. Expired delete markers are cleaned up. |
| Encryption | SSE-S3 (`AES256`), consistent with D-010 |
| Public access | All four public access block settings on. Object Ownership `BucketOwnerEnforced`. |
| Bucket policy | Deny any request without TLS. Deny object reads and writes to every principal except the account's `AWSReservedSSO_AdministratorAccess_*` role and the reserved deployment-role path `role/cloudguard/deployment/*` (2A.13), matched with `ArnNotLike` on `aws:PrincipalArn`. |
| Locking | S3 native lock files (`use_lockfile = true`). No DynamoDB table. |

## Order

Security and Lab first, because they hold the existing Phase 1 roots. Then Management, for the
D-025 organization trail and the 2A.5 organization roots. Development, QA, and Production get
theirs in 2A.8.

## Prerequisites

- Terraform 1.17.2 (`/.terraform-version`). The root requires `>= 1.10`.
- `.env.local` at the repository root, holding the account IDs. It is Git-ignored. See
  [Generate `.env.local`](#generate-envlocal).
- An administrator session for the target account. This is the account's
  `AdministratorAccess` profile, which the bucket policy allows to write state.

| Account | `ACCOUNT_LABEL` | `AWS_PROFILE` | `.env.local` variable |
| --- | --- | --- | --- |
| Security | `security` | `security-admin` | `CLOUDGUARD_SECURITY_ACCOUNT_ID` |
| Lab | `lab` | `lab-admin` | `CLOUDGUARD_LAB_ACCOUNT_ID` |
| Management | `management` | `cloudguard-admin` | `CLOUDGUARD_MANAGEMENT_ACCOUNT_ID` |

The commands below are meant to be pasted into an interactive terminal. They don't use
`set -e` at the top level, because in an interactive shell that closes the terminal on the
first error. Each step that can fail runs in a subshell `( ... )` with `set -euo pipefail`
inside it. An error stops that step only and leaves your shell open. **Run the next step only
if the previous one ended without an error.**

### Generate `.env.local`

This reads each account ID from the existing IAM Identity Center profiles in
`~/.aws/config`. It makes no AWS API call. It overwrites any existing `.env.local`, then
prints the result with all but the last four digits masked. Run it from the repository root.

```bash
( set -euo pipefail; umask 077
  {
    printf 'CLOUDGUARD_MANAGEMENT_ACCOUNT_ID="%s"\n' "$(aws configure get sso_account_id --profile cloudguard-admin)"
    printf 'CLOUDGUARD_SECURITY_ACCOUNT_ID="%s"\n'   "$(aws configure get sso_account_id --profile security-admin)"
    printf 'CLOUDGUARD_LAB_ACCOUNT_ID="%s"\n'        "$(aws configure get sso_account_id --profile lab-admin)"
  } > .env.local
  test "$(grep -cE '^CLOUDGUARD_[A-Z]+_ACCOUNT_ID="[0-9]{12}"$' .env.local)" -eq 3
  git check-ignore -q .env.local
  sed -E 's/"[0-9]{8}([0-9]{4})"/"********\1"/' .env.local
)
```

Expect three lines that each end in `"********NNNN"`. If the subshell stops, a profile is
missing `sso_account_id`, or `.env.local` isn't ignored. Fix that before continuing.

This generator writes only the three account IDs. It does **not** write `CLOUDGUARD_ORG_ID`,
which the 2A.4 organization trail needs. After re-running it, re-add that line with
[RUNBOOK Phase 2A.4, step 0](../../../docs/RUNBOOK.md#step-0--environment).

## Procedure (one account at a time)

Commands run from the repository root. The example is Security. For another account, change
the four values in step 0 using the table above.

```bash
# 0. Select the account in the current shell. No subshell here: later steps need these values.
set -a; . ./.env.local; set +a
ACCOUNT_LABEL=security
export AWS_PROFILE=security-admin
export TF_VAR_expected_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
ROOT=terraform/bootstrap/state-backend
```

```bash
# 1 and 2. Confirm the caller is the intended account, then plan the first apply on local
#    state. The override file is Git-ignored (*_override.tf).
( set -euo pipefail
  test -n "$TF_VAR_expected_account_id"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"
  cat > "$ROOT/backend_override.tf" <<EOF
terraform {
  backend "local" {
    path = "bootstrap-${ACCOUNT_LABEL}.tfstate"
  }
}
EOF
  terraform -chdir="$ROOT" init -reconfigure -input=false
  terraform -chdir="$ROOT" plan -input=false -out="bootstrap-${ACCOUNT_LABEL}.tfplan"
)
```

Review the plan: exactly 7 to add, 0 to change, 0 to destroy. The bucket name must end in
this account's ID.

```bash
# 3. Apply the reviewed plan, then generate the Git-ignored backend config from .env.local.
( set -euo pipefail
  test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"
  terraform -chdir="$ROOT" apply -input=false "bootstrap-${ACCOUNT_LABEL}.tfplan"
  cat > "$ROOT/backend.${ACCOUNT_LABEL}.hcl" <<EOF
bucket       = "cloudguard-tfstate-${TF_VAR_expected_account_id}"
key          = "bootstrap/state-backend/terraform.tfstate"
region       = "us-east-2"
use_lockfile = true
encrypt      = true
EOF
)
```

```bash
# 4. Move this root's state into the bucket it just created.
#    Answer "yes" to copy the existing local state to the new S3 backend.
( set -euo pipefail
  rm "$ROOT/backend_override.tf"
  terraform -chdir="$ROOT" init -migrate-state -input=true -backend-config="backend.${ACCOUNT_LABEL}.hcl"
)
```

```bash
# 5. Verify: no changes, and the state object exists in the bucket.
( set -euo pipefail
  terraform -chdir="$ROOT" plan -input=false -detailed-exitcode   # stops unless exit code 0 = no changes
  aws s3api head-object \
    --bucket "cloudguard-tfstate-${TF_VAR_expected_account_id}" \
    --key bootstrap/state-backend/terraform.tfstate \
    --query ContentLength
)
```

```bash
# 6. Deny check: the account's read-only profile must NOT be able to read the state object.
#    Use cloudguard-readonly-security, cloudguard-readonly-lab, or cloudguard-readonly-mgmt.
aws s3api head-object --profile cloudguard-readonly-security \
  --bucket "cloudguard-tfstate-${TF_VAR_expected_account_id}" \
  --key bootstrap/state-backend/terraform.tfstate
```

Step 6 must fail with `403` (Forbidden). Any other error, such as an expired SSO session, is
not evidence. Fix it and run the check again.

After step 5 passes, keep the local `bootstrap-<label>.tfstate` until it's in the next
encrypted off-machine backup, or until the checks are recorded. Then delete it and the saved
plan. Record the result in `docs/CURRENT_STATE.md`.

To bootstrap the next account, start again at step 0 with that account's values.
`init -reconfigure` in step 2 discards the previous account's backend setting.

The `.terraform.lock.hcl` for this root was generated by the first operator `init`
(hashicorp/aws 6.57.1) and is committed, as for the Phase 1 roots.

## Reusing this folder for another account

This one root directory serves every account. Its local `.terraform/` directory remembers
only the **last** backend it was initialized with. Before any `plan`, `apply`, or
`state` command against an account that is already bootstrapped, select that account and
point the root at its own backend:

```bash
# After step 0 for the account you want:
terraform -chdir="$ROOT" init -reconfigure -backend-config="backend.${ACCOUNT_LABEL}.hcl"
```

If you skip this, Terraform reads the previous account's state. Two safeguards stop that
from causing damage:
- The provider's account guard (`allowed_account_ids`) refuses to plan or apply when the
  session's account doesn't match `TF_VAR_expected_account_id`.
- Each bucket's policy denies state-object access to every principal outside its own
  account's administrator and deployment roles.

Both are safety nets, not the procedure. Always run `init -reconfigure` first.

## Lockout recovery

If the bucket policy ever denies the administrators themselves, use the centralized root access
privileged task (D-024). From the Security account, the IAM delegated administrator, run
`sts:AssumeRoot` for the affected member account with the AWS managed task policy
`arn:aws:iam::aws:policy/root-task/S3UnlockBucketPolicy`. Then delete the bucket policy with
that root session, and re-apply this root to restore the intended policy. The Management
account's own bucket can't be unlocked this way. There, use the Management root user, which is
the final break-glass (D-024).

## Rollback

`prevent_destroy` blocks `terraform destroy`. Removing a state bucket requires first migrating
every root's state out of it, then removing the lifecycle guard in a reviewed change. If step 4
fails, the local `bootstrap-<label>.tfstate` is still intact. Restore the override file and
re-run `terraform init -reconfigure` to continue on local state.
