# Bootstrap: per-account Terraform state backend (D-026)

This root creates one S3 state bucket in one AWS account, named
`cloudguard-tfstate-<account-id>` in `us-east-2`. It then moves its own state into that bucket,
under the key `bootstrap/state-backend/terraform.tfstate`. See
[D-026](../../../docs/DECISIONS.md#d-026--per-account-terraform-state-backends) for the decision.

> **Status: written and validated in CI only. Not applied in any account.** Each apply is a
> separately authorized operator task (Phase 2A.3, then 2A.8 for new accounts).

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
- `.env.local` filled from `.env.example`. Load it with `set -a; . ./.env.local; set +a`.
- An administrator session for the target account. This is the account's
  `AdministratorAccess` profile (`security-admin`, `lab-admin`, or `cloudguard-admin`), which
  the bucket policy allows to write state.

## Procedure (one account at a time)

Commands run from the repository root. The example is Security. For Lab, use
`ACCOUNT_LABEL=lab`, `AWS_PROFILE=lab-admin`, and `CLOUDGUARD_LAB_ACCOUNT_ID`.

```bash
set -euo pipefail
set -a; . ./.env.local; set +a

ACCOUNT_LABEL=security
export AWS_PROFILE=security-admin
export TF_VAR_expected_account_id="${CLOUDGUARD_SECURITY_ACCOUNT_ID:?set in .env.local}"
ROOT=terraform/bootstrap/state-backend

# 1. Confirm the caller is the intended account before anything else.
test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"

# 2. First apply uses local state. The override file is Git-ignored (*_override.tf).
cat > "$ROOT/backend_override.tf" <<EOF
terraform {
  backend "local" {
    path = "bootstrap-${ACCOUNT_LABEL}.tfstate"
  }
}
EOF
terraform -chdir="$ROOT" init -reconfigure -input=false
terraform -chdir="$ROOT" plan -input=false -out="bootstrap-${ACCOUNT_LABEL}.tfplan"
#    Review: exactly 7 to add, 0 to change, 0 to destroy. Bucket name ends in this account's ID.
terraform -chdir="$ROOT" apply -input=false "bootstrap-${ACCOUNT_LABEL}.tfplan"

# 3. Generate the Git-ignored backend config from .env.local.
cat > "$ROOT/backend.${ACCOUNT_LABEL}.hcl" <<EOF
bucket       = "cloudguard-tfstate-${TF_VAR_expected_account_id}"
key          = "bootstrap/state-backend/terraform.tfstate"
region       = "us-east-2"
use_lockfile = true
encrypt      = true
EOF

# 4. Move this root's state into the bucket it just created.
rm "$ROOT/backend_override.tf"
terraform -chdir="$ROOT" init -migrate-state -input=true -backend-config="backend.${ACCOUNT_LABEL}.hcl"
#    Answer "yes" to copy the existing local state to the new S3 backend.

# 5. Verify: no changes, and the state object exists in the bucket.
terraform -chdir="$ROOT" plan -input=false -detailed-exitcode   # exit code 0 = no changes
aws s3api head-object \
  --bucket "cloudguard-tfstate-${TF_VAR_expected_account_id}" \
  --key bootstrap/state-backend/terraform.tfstate
```

After step 5 passes, keep the local `bootstrap-<label>.tfstate` until it's in the next
encrypted off-machine backup, then delete it. Record the result in `docs/CURRENT_STATE.md`.

To bootstrap the next account, start again at step 1 with that account's label, profile, and
ID. `init -reconfigure` in step 2 discards the previous account's backend setting.

The `.terraform.lock.hcl` for this root doesn't exist yet. The first operator `terraform init`
generates it. Commit it after that run, as the Phase 1 roots do.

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
