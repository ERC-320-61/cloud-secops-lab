# CloudGuard — Runbook

Phase 1 procedures cover the temporary Wazuh runtime and its persistent dependencies.
The Lab runtime was deployed, validated, and torn down on December 3, 2026. Bootstrap,
service health, Dashboard sign-in via SSM, and Manager API connectivity passed. Runtime-only
teardown removed all 13 resources. The Lab IAM identity, Security build and artifact
infrastructure, and retained Management rollback artifacts were reverified.
[Validation and teardown evidence](CURRENT_STATE.md#december-3-lab-runtime-teardown-results)

The Phase 1 commands assume the repository root and verified credentials for the
indicated account. Preserve the existing profiles, workspaces, state, and saved plans.
Organizational governance, central logging and retained data, shared security infrastructure,
required production monitoring, and production workloads follow the persistent lifecycle.
Regular Lab teardown applies only to `terraform/wazuh-project/`.
[Lifecycle decision](DECISIONS.md#d-021--separate-persistent-and-temporary-infrastructure)

## Phase 2A.1 — Read-only Organizational Discovery

**Status:** Complete (2026-12-07). The results were reviewed and led to the 2A.2 decisions
[D-023–D-025](DECISIONS.md#d-023--organization-ou-structure-and-workload-placement).
- The [sanitized summary](CURRENT_STATE.md#phase-2a1-read-only-discovery-december-7) is
  in CURRENT_STATE.md.
- Raw JSON stays in the operator's WSL home (`~/cloudguard-discovery-raw`), outside Git.
  The masked report also stays on the operator workstation.
- One call was denied, `ce:GetCostAndUsage`, as expected. No write was attempted.

**Prerequisite (done; recorded in [CURRENT_STATE.md](CURRENT_STATE.md#phase-2a1-read-only-discovery-december-7)):
read-only discovery permission set.** Before discovery, the operator creates a
`CloudGuardReadOnly` permission set in IAM Identity Center:
- It uses the AWS managed `SecurityAudit` policy.
- It is assigned to the operator in Management, Security, and Lab.
- It has three matching CLI profiles, because an AWS CLI SSO profile is tied to one account:
  `cloudguard-readonly-mgmt` (Management), `cloudguard-readonly-security` (Security), and
  `cloudguard-readonly-lab` (Lab).

Creating the permission set is a small, reviewed operator change in Management. Record it in
[CURRENT_STATE.md](CURRENT_STATE.md) when it is done. Discovery runs only under those profiles,
so AWS enforces read-only access rather than relying on instructions. Agents must not use the
administrator or operator profiles for discovery.

If a read is denied under `SecurityAudit`, record the gap and the owner who can verify it. Do
not widen the permission set without a separate reviewed change.

**Run discovery.** Verify the intended caller with STS under the matching read-only profile.
Use `cloudguard-readonly-mgmt` for Organizations and IAM Identity Center reads from
Management, and confirm the Identity Center home region.

| Read-only inventory | Evidence to capture |
| --- | --- |
| AWS Organizations | Feature set, Management and member account statuses, root, OUs, parent relationships, and account placements. |
| Organizations controls | Enabled policy types, direct SCP and RCP attachments and inherited scope, trusted service access, and delegated administrators. |
| IAM Identity Center | Instance and region, permission sets, and existing account assignments for the accounts in scope. |
| Cross-account roles and state | Cross-account roles and trust relationships in the existing accounts, and Terraform state ownership. |
| Billing baseline | Current cost and usage by account, read without changing budgets or cost settings. `SecurityAudit` may not include Cost Explorer reads. In that case the operator reads the billing baseline in the console, or it is recorded as a known gap. Do not widen the permission set. |
| Discovery review | Account or access gaps, governance constraints, differences from the proposed OU hierarchy, and implications for sequencing Phase 2A. |

**Notes from the 2026-12-07 run:**
- The AWS CLI v2 on the operator workstation is installed in WSL Ubuntu, not on the Windows
  `PATH`. Run discovery from WSL.
- Use a wrapper that accepts only `describe-*`, `get-*`, `list-*`, and
  `sts get-caller-identity`, and only the three read-only profiles. Log each call's
  operation, profile, and error code.
- Before using each profile, compare the STS account with the profile's `sso_account_id`.
  Parse `~/.aws/config` locally; don't call `aws configure`.
- The Identity Center home region is `us-east-2`.
- Errors such as `NoSuchEntity`, `ResourceNotFoundException`,
  `NoSuchPublicAccessBlockConfiguration`, `AccountNotRegisteredException`, and Security
  Hub's `InvalidAccessException` ("not subscribed") mean the setting or resource doesn't
  exist. They are not permission denials.
- Under `SecurityAudit`, `ce:GetCostAndUsage` is denied, and the member-account root
  credential state can't be read. That needs a privileged root task.
- Keep raw output on the WSL Linux filesystem, such as `~/cloudguard-discovery-raw`.
  `umask 077` is enforced there, but not on an NTFS drive mounted under `/mnt`.
- To confirm a new read-only profile before use, check an allow and a deny. The allow is
  `sts get-caller-identity`, which should return the `AWSReservedSSO_CloudGuardReadOnly`
  role. `ForbiddenException` "No access" means the account assignment is missing. The deny
  is a harmless write, which should return `AccessDeniedException`. The operator's check
  used `ssm put-parameter` under `cloudguard-readonly-lab`.

Record a sanitized summary in [CURRENT_STATE.md](CURRENT_STATE.md). Keep raw inventory
and identity data outside Git. Discovery ends with a review of the inventory and recommended
execution order. Its scope is limited to reads. Subsequent account, OU, policy, identity,
state, security service, or workload changes require separate authorization.

---

## Phase 2A.4 — organization trail

**Status:** steps 0–5 applied and verified by the operator on 2026-12-07/08
([record](CURRENT_STATE.md#phase-2a4-organization-trail-applied-2026-12-0708)). The 4d re-run
over all three accounts passed on 2026-12-09. Step 6 is a separately authorized follow-up. Any
re-run or change still needs explicit operator
authorization. [D-025](DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a)
is the decision. The roots are
[terraform/org-trail/log-bucket/](../terraform/org-trail/log-bucket/README.md) (Security) and
[terraform/org-trail/trail/](../terraform/org-trail/trail/README.md) (Management).

Order: **0** environment → **1** trusted access (Management) → **2** log bucket (Security) →
**3** trail (Management) → **4** verify → **5** deny tests. Step **6** is a design only.
2A.5 (OUs and the SCP policy type) waits until step 4 passes. Step 4 passed on 2026-12-08.

**How to run these blocks.** Run them in bash from the repository root, one block at a time.
- None of them uses top-level `set -e`, because pasted into a terminal that closes the
  session on the first error.
- Each block that changes or checks something runs in a subshell `( ... )` with
  `set -euo pipefail` inside it. An error ends only that subshell.
- Each subshell sets its own profile and `TF_VAR_*` values, so nothing leaks between
  accounts.
- **Run the next block only if the previous one ended without an error.**

### Step 0 — Environment

`.env.local` must hold the three account IDs (see the
[bootstrap README](../terraform/bootstrap/state-backend/README.md#generate-envlocal)) and the
organization ID. The first block adds `CLOUDGUARD_ORG_ID` if it's missing. It's a read-only
call under `cloudguard-readonly-mgmt`, and the ID is shown masked.

```bash
( set -euo pipefail
  if grep -q '^CLOUDGUARD_ORG_ID="o-' .env.local; then echo "CLOUDGUARD_ORG_ID already set"; exit 0; fi
  org="$(aws organizations describe-organization --profile cloudguard-readonly-mgmt --query Organization.Id --output text)"
  [[ "$org" =~ ^o-[a-z0-9]{10,32}$ ]]
  printf 'CLOUDGUARD_ORG_ID="%s"\n' "$org" >> .env.local
  sed -nE 's/^(CLOUDGUARD_ORG_ID="o-)[a-z0-9]+([a-z0-9]{4}")$/\1****\2/p' .env.local
)
```

The second block loads the values into the current shell. It has no subshell, because later
blocks need these values. Its first line clears variables left over from earlier sessions,
because a stray `TF_VAR_*` or `AWS_PROFILE` from another account would otherwise feed a plan
or a CLI call the wrong account's value.

```bash
unset TF_VAR_expected_account_id TF_VAR_management_account_id TF_VAR_organization_id TF_VAR_log_bucket_name AWS_PROFILE
set -a; . ./.env.local; set +a
BOOT="$PWD/terraform/bootstrap/state-backend"   # holds the Git-ignored backend.<account>.hcl files
A=terraform/org-trail/log-bucket
B=terraform/org-trail/trail
TRAIL_ARN="arn:aws:cloudtrail:us-east-2:${CLOUDGUARD_MANAGEMENT_ACCOUNT_ID}:trail/cloudguard-org-trail"
LOG_BUCKET="cloudguard-org-trail-${CLOUDGUARD_SECURITY_ACCOUNT_ID}"
echo "mgmt …${CLOUDGUARD_MANAGEMENT_ACCOUNT_ID: -4}  security …${CLOUDGUARD_SECURITY_ACCOUNT_ID: -4}  lab …${CLOUDGUARD_LAB_ACCOUNT_ID: -4}  org …${CLOUDGUARD_ORG_ID: -4}"
```

**Lock-file check.** It's used in steps 2 and 3. It's the
[HCSEC-2026-64](CURRENT_STATE.md#hcsec-2026-64-response-2026-12-07) check, with two parts:
- After `init`, the root's `.terraform.lock.hcl` must still match the committed copy.
- Every hash in it must already be present in the four Phase 1 lock files, read from Git
  (`HEAD`) rather than the working tree. That reference set is the September hashes plus the
  `darwin_arm64` `h1:` added by reviewed PR (see
  [CURRENT_STATE](CURRENT_STATE.md#hcsec-2026-64-response-2026-12-07)). It prints the count
  of new hashes, which must be `0`.

It ends with `lockcheck PASS: <root>`, or with one `lockcheck FAIL:` line per failed part:
`new hashes` (listing them) or `lock file differs from the committed copy`. On failure it
returns non-zero, so the `set -e` subshells below stop there.

```bash
lockcheck() {
  local lock="$1/.terraform.lock.hcl" new n fail=0
  new="$(comm -23 \
        <(grep -ohE '"(h1|zh):[^"]+"' "$lock" | sort -u) \
        <(for r in packer-build wazuh-artifacts wazuh-runtime-identity wazuh-project; do
            git show "HEAD:terraform/$r/.terraform.lock.hcl"; done | grep -oE '"(h1|zh):[^"]+"' | sort -u))"
  n="$(printf '%s' "$new" | grep -c . || true)"
  echo "new hashes in $1: $n"
  if [ "$n" -ne 0 ]; then
    echo "lockcheck FAIL: new hashes: $n hash(es) in $lock are not in the Phase 1 reference set (HEAD):"
    printf '%s\n' "$new" | sed 's/^/  /'
    fail=1
  fi
  if ! git diff --quiet -- "$lock"; then
    echo "lockcheck FAIL: lock file differs from the committed copy: see git diff -- $lock"
    fail=1
  fi
  [ "$fail" -eq 0 ] && echo "lockcheck PASS: $1"
}
```

If `lockcheck` prints `lockcheck FAIL`, **stop**. The HCSEC-2026-64 freeze forbids new
provider versions. Don't apply. Record the output, and don't commit the changed lock file.

### Step 1 — CloudTrail trusted access (Management, one-time)

An organization trail created through the API needs CloudTrail trusted access in AWS
Organizations. CloudTrail creates its service-linked role (`AWSServiceRoleForCloudTrail`)
when the trail is created in step 3.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  aws organizations enable-aws-service-access --service-principal cloudtrail.amazonaws.com
)
```

Verify with a read-only call. Expect `cloudtrail.amazonaws.com`, alongside the existing
`iam.amazonaws.com` and `sso.amazonaws.com`.

```bash
aws organizations list-aws-service-access-for-organization --profile cloudguard-readonly-mgmt \
  --query 'EnabledServicePrincipals[].ServicePrincipal' --output text
```

- **Rollback:** `aws organizations disable-aws-service-access --service-principal
  cloudtrail.amazonaws.com`, under `cloudguard-admin`. Do this **only after the trail is
  deleted** (step 3 rollback). Disabling trusted access while an organization trail exists
  stops or removes that trail's member-account copies.
- **Warning for 2A.5.** When `aws_organizations_organization` is later imported into
  Terraform, its `aws_service_access_principals` **must** list `cloudtrail.amazonaws.com`, as
  well as the existing `iam.amazonaws.com` and `sso.amazonaws.com`. Terraform disables any
  principal missing from that list. That would break the organization trail, IAM delegated
  administration (D-024), or IAM Identity Center.

### Step 2 — Log bucket root (Security, `security-admin`)

**2a. Init and lock-file check.** State goes to Security's state bucket under the key
`org-trail/log-bucket/terraform.tfstate`. The block reuses the bootstrap root's Git-ignored
`backend.security.hcl` and overrides the key.

```bash
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  terraform -chdir="$A" init -reconfigure -input=false \
    -backend-config="$BOOT/backend.security.hcl" \
    -backend-config="key=org-trail/log-bucket/terraform.tfstate"
  lockcheck "$A"
)
```

**2b. Plan to a file.**

```bash
( set -euo pipefail
  export AWS_PROFILE=security-admin
  export TF_VAR_expected_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  export TF_VAR_management_account_id="$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  export TF_VAR_organization_id="$CLOUDGUARD_ORG_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"
  terraform -chdir="$A" plan -input=false -out=log-bucket.tfplan
)
```

Review the plan before applying:
- exactly **7 to add, 0 to change, 0 to destroy**
- the bucket name ends with the Security account's last four digits
  (`echo "${CLOUDGUARD_SECURITY_ACCOUNT_ID: -4}"`)
- the policy `aws:SourceArn` is the Management trail ARN in `us-east-2`

**2c. Apply the saved plan** and record the bucket name, masked.

```bash
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  terraform -chdir="$A" apply -input=false log-bucket.tfplan
  terraform -chdir="$A" output -raw log_bucket_name | sed -E 's/[0-9]{8}([0-9]{4})$/********\1/'; echo
  rm "$A/log-bucket.tfplan"
)
```

The output must equal `$LOG_BUCKET` from step 0. Step 3 passes `$LOG_BUCKET` to the trail.

### Step 3 — Trail root (Management, `cloudguard-admin`)

**3a. Init and lock-file check.** The key is `org-trail/trail/terraform.tfstate` in
Management's state bucket.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  terraform -chdir="$B" init -reconfigure -input=false \
    -backend-config="$BOOT/backend.management.hcl" \
    -backend-config="key=org-trail/trail/terraform.tfstate"
  lockcheck "$B"
)
```

**3b. Plan to a file.** The block also confirms that step 1 is in place.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  export TF_VAR_expected_account_id="$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  export TF_VAR_log_bucket_name="$LOG_BUCKET"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"
  test "$(aws organizations list-aws-service-access-for-organization \
          --query "length(EnabledServicePrincipals[?ServicePrincipal=='cloudtrail.amazonaws.com'])" --output text)" = 1
  terraform -chdir="$B" plan -input=false -out=trail.tfplan
)
```

Review the plan before applying:
- exactly **1 to add, 0 to change, 0 to destroy** (`aws_cloudtrail.org`)
- `is_organization_trail = true` and `is_multi_region_trail = true`
- one advanced event selector, `eventCategory = Management`
- no `kms_key_id`, `sns_topic_name`, or `cloud_watch_logs_*`

**3c. Apply the saved plan.**

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  terraform -chdir="$B" apply -input=false trail.tfplan
  rm "$B/trail.tfplan"
  date -u +%Y-%m-%dT%H:%M:%SZ   # record as the apply time for step 4d
)
```

- **If the apply fails** with `InsufficientS3BucketPolicyException`, the log bucket policy
  doesn't match the trail. Check that the trail name, home Region, and Management account ID
  in step 2 match this root, then re-plan.
- **Rollback:** delete the trail with a reviewed `terraform -chdir="$B" plan -destroy` and
  apply, then disable trusted access (step 1 rollback). The log bucket stays, because it has
  `prevent_destroy` and the logs are evidence.

### Step 4 — Verify

Use the read-only profiles first. If one is denied, re-run that single command under the
account's admin profile (`cloudguard-admin` or `security-admin`) and record that the admin
profile was needed.

**4a. The trail is logging.** Expect `True`.

```bash
aws cloudtrail get-trail-status --profile cloudguard-readonly-mgmt --region us-east-2 \
  --name "$TRAIL_ARN" --query IsLogging --output text
```

**4b. Logs arrive for all three accounts.** Wait about 15 minutes after the apply. Expect a
non-zero count for each account.

```bash
for acct in "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID" "$CLOUDGUARD_SECURITY_ACCOUNT_ID" "$CLOUDGUARD_LAB_ACCOUNT_ID"; do
  n="$(aws s3api list-objects-v2 --profile cloudguard-readonly-security --bucket "$LOG_BUCKET" \
        --prefix "AWSLogs/$CLOUDGUARD_ORG_ID/$acct/CloudTrail/" --no-paginate --max-keys 5 \
        --query KeyCount --output text)"
  echo "account …${acct: -4}: $n objects (first page)"
done
```

**4c. Member accounts see the organization trail.** Expect `True True us-east-2` in both
Security and Lab.

```bash
for p in cloudguard-readonly-security cloudguard-readonly-lab; do
  echo "$p: $(aws cloudtrail describe-trails --profile "$p" --region us-east-2 --include-shadow-trails \
    --query "trailList[?Name=='cloudguard-org-trail'].[IsOrganizationTrail,IsMultiRegionTrail,HomeRegion]" \
    --output text)"
done
```

**4d. Log file integrity.** Run this after the first hourly digest file. Reading the digest
and log objects needs `s3:GetObject` in Security, which the read-only profile doesn't have, so
this uses `security-admin`. Run from Security, `validate-logs` resolves the organization
trail by its ARN.

**Recommended form: all three accounts, pinned window, masked output.** Set `APPLY_TIME` to
the UTC time recorded in step 3c and `END_TIME` to a fixed time in the past, so the result is
reproducible. Expect, for each account, `N/N digest files valid` and `N/N log files valid`,
with no invalid or missing files.
- "Results found to" stops at each account's last hourly digest inside the window. That's
  normal.
- On 2026-12-09, the window 2026-12-08T03:39:53Z → 2026-12-09T02:00:00Z gave 23/23 + 24/24
  (Management), 24/24 + 144/144 (Security), and 23/23 + 2/2 (Lab), digest + log files
  ([record](CURRENT_STATE.md#2a4-and-2a5-follow-ups-recorded-2026-12-09)).

```bash
APPLY_TIME=2026-01-01T00:00:00Z   # replace with the time from step 3c
END_TIME=2026-01-01T00:00:00Z     # replace with a fixed end time, for example the last full hour
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  rc=0
  for acct in "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID" "$CLOUDGUARD_SECURITY_ACCOUNT_ID" "$CLOUDGUARD_LAB_ACCOUNT_ID"; do
    echo "== account …${acct: -4}"
    if ! aws cloudtrail validate-logs --region us-east-2 --trail-arn "$TRAIL_ARN" --account-id "$acct" \
           --start-time "$APPLY_TIME" --end-time "$END_TIME" 2>&1 | sed -E 's/[0-9]{8}([0-9]{4})/…\1/g'; then
      echo "validate-logs reported an error for …${acct: -4}"; rc=1
    fi
  done
  exit "$rc"
)
```

The first run, on 2026-12-08, covered only the initial window for Management ("1/1 digest
files valid"), before any hourly log digest existed.

Don't widen any read-only permission set to run this step.

Record the results in [CURRENT_STATE.md](CURRENT_STATE.md): trail status, the three account
prefixes, the shadow-trail checks, validation, and which profile each check used.

### Step 5 — Deny tests

**5a. The read-only profile can't read a log object.** The first block picks one real log key
into the current shell. The second must fail with `403` (Forbidden). This shows the
`SecurityAudit`-based `CloudGuardReadOnly` set has no `s3:GetObject`. It's an IAM-side deny,
not the bucket policy.

```bash
KEY="$(aws s3 ls "s3://$LOG_BUCKET/AWSLogs/$CLOUDGUARD_ORG_ID/$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID/CloudTrail/" --recursive --profile security-admin | awk '/\.json\.gz$/{print $4; exit}')"; echo "KEY=[${KEY##*/}]"
```

- The CLI may print a broken-pipe message. It's harmless: `awk` exits after the first match.
- An earlier form, `list-objects-v2 … --query 'Contents[0].Key' --output text`, returned
  `None` or an empty value under CLI pagination. Don't use it.
- **Continue only if `KEY=[...]` shows a real `.json.gz` name.** With an empty or wrong key,
  the next command returns `404`, which means the key is wrong, not that the test passed.

```bash
aws s3api head-object --profile cloudguard-readonly-security --bucket "$LOG_BUCKET" --key "$KEY"
```

**5b. `DenyLogDeletion` stops an administrator.** This deletes a key that **does not exist**
under `AWSLogs/`. The bucket policy is evaluated before S3 checks whether the object exists,
so a working policy returns `AccessDenied`. No real log is touched even if the test fails: on
this versioned bucket, a failed test only leaves a delete marker for a non-existent key, and
the lifecycle rule removes it. Expect `AccessDenied`.

```bash
aws s3api delete-object --profile security-admin --bucket "$LOG_BUCKET" \
  --key "AWSLogs/deny-test-does-not-exist-$(date -u +%Y%m%dT%H%M%SZ).json"
```

Any error other than `AccessDenied` is not evidence. Fix it and repeat. Lifecycle expiry
(365 days, then 30 days for noncurrent versions) still works, because S3 lifecycle actions
aren't evaluated against the bucket policy.

### Step 6 — Retire the stopped `app-logging` trail (design only)

**Nothing to run yet.** This is a separately authorized task after step 4 passes. These are
the facts from the
[Management inventory](CURRENT_STATE.md#management-workload-inventory-2026-12-07), all in
Management:

| Resource | Facts | Options |
| --- | --- | --- |
| Trail `app-logging` (`us-west-2`) | Stopped since 2024-11-11 | Delete the trail. It holds no data itself. |
| Its S3 bucket | 190 objects, about 0.6 MB, no versioning or lifecycle | Keep the 2024 logs (negligible cost), or delete them after a decision that they're not needed |
| CloudWatch Logs group `app-logging` | No retention (never expires), about 0.36 MB | Set a retention period, or delete the group |
| KMS key `alias/app-logging` | Customer managed, about $1/month, encrypts the bucket's objects | Schedule deletion (7–30 day window) **only after** the logs are deleted or no longer needed, and after checking nothing else uses the key. Deleting the key makes any remaining objects unreadable. |

Suggested order:
1. delete the trail
2. decide about the logs, then delete or keep the bucket
3. set the log group's retention, or delete it
4. last, schedule the KMS key for deletion

Each step needs its own authorization and its own evidence entry in CURRENT_STATE.

---

## Phase 2A.5 — organization structure

**Status:** steps 0–6 applied and verified by the operator on 2026-12-07/08
([record](CURRENT_STATE.md#phase-2a5-organization-structure-applied-2026-12-0708)). The 6e
re-run on 2026-12-09 confirmed the `EnablePolicyType` event, which closed the last follow-up.
Any re-run or change still needs explicit operator authorization.
- Decisions: [D-023](DECISIONS.md#d-023--organization-ou-structure-and-workload-placement)
  (the OU tree) and [D-027](DECISIONS.md#d-027--organization-management-boundary) (what
  Terraform manages).
- Root: [terraform/organization/structure/](../terraform/organization/structure/README.md)
  (Management).
- Precondition: the D-025 organization trail is recording. **Met** on 2026-12-08.

Order: **0** environment → **1** init → **2** plan → **3** apply → **4** verify the structure →
**5** enable the SCP policy type (CLI) → **6** verify. Step **7** is the rollback.

The blocks follow the [2A.4 rules](#phase-2a4--organization-trail): bash from the repository
root, one block at a time, each change in a `( ... )` subshell with `set -euo pipefail`, an
STS account check, and one action. **Run the next block only if the previous one ended
without an error.**

### Step 0 — Environment and account emails

**0a. Account emails, names, and tags (read-only).** The account imports need each account's
current root email. This block reads it with `organizations describe-account` under
`cloudguard-readonly-mgmt`. If `.env.local` lacks a real value, the block writes it there,
replacing any placeholder line. It shows the email masked: first letter and domain only.
It also checks two things:
- each account's current name equals the name in `main.tf` (`Security`, `Lab`)
- the account's existing tag keys, which it prints

```bash
( set -euo pipefail
  set -a; . ./.env.local; set +a
  for acct in SECURITY:Security LAB:Lab; do
    key="${acct%%:*}"; want="${acct#*:}"
    id_var="CLOUDGUARD_${key}_ACCOUNT_ID"; email_var="CLOUDGUARD_${key}_ACCOUNT_EMAIL"
    id="${!id_var}"; [[ "$id" =~ ^[0-9]{12}$ ]]
    IFS=$'\t' read -r name email < <(aws organizations describe-account --profile cloudguard-readonly-mgmt \
      --account-id "$id" --query 'Account.[Name,Email]' --output text)
    [[ "$email" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]]
    if ! grep -q "^${email_var}=\"[^<\"]" .env.local; then
      sed -i "/^${email_var}=/d" .env.local
      printf '%s="%s"\n' "$email_var" "$email" >> .env.local
    fi
    set -a; . ./.env.local; set +a
    [ "${!email_var}" = "$email" ] || { echo "$email_var in .env.local differs from the account's current email. Fix .env.local." >&2; exit 1; }
    tags="$(aws organizations list-tags-for-resource --profile cloudguard-readonly-mgmt --resource-id "$id" \
      --query 'Tags[].Key' --output text)"
    printf '…%s  name=[%s] expected=[%s]  email=%s  existing tag keys=[%s]\n' \
      "${id: -4}" "$name" "$want" "$(printf '%s' "$email" | sed -E 's/^(.)[^@]*(@.*)$/\1…\2/')" "$tags"
    [ "$name" = "$want" ] || { echo "Name differs from main.tf. Stop. Don't rename the account; change main.tf in a reviewed commit." >&2; exit 1; }
  done
)
```

- **A name mismatch** stops the block. Don't rename the account to fit the code. Change the
  `name` in `main.tf` through a reviewed commit, so the plan shows no rename.
- **Existing tag keys.** Since the 2026-12-08 apply, expect `Environment` and the four
  default tags. Before it, both accounts carried a hand-applied, misspelled `Enviornment`
  key, which the first apply deliberately replaced with `Environment`, keeping the same value
  (see step 2). Any **other** key is a warning: the root sets only the four default tags and
  `Environment`, so the plan would show that key being removed. Record it and stop at step 2
  if the plan removes it.

**0b. Load the environment.** This block has no subshell, because later blocks need these
values. Its first line clears variables left over from earlier sessions: a stray `TF_VAR_*`
or `AWS_PROFILE` from another account would otherwise feed a plan or a CLI call the wrong
value.

```bash
unset TF_VAR_expected_account_id TF_VAR_management_account_id TF_VAR_organization_id TF_VAR_log_bucket_name TF_VAR_security_account_id TF_VAR_lab_account_id TF_VAR_security_account_email TF_VAR_lab_account_email AWS_PROFILE
set -a; . ./.env.local; set +a
BOOT="$PWD/terraform/bootstrap/state-backend"   # holds the Git-ignored backend.<account>.hcl files
R=terraform/organization/structure
TRAIL_ARN="arn:aws:cloudtrail:us-east-2:${CLOUDGUARD_MANAGEMENT_ACCOUNT_ID}:trail/cloudguard-org-trail"
ROOT_ID="$(aws organizations list-roots --profile cloudguard-readonly-mgmt --query 'Roots[0].Id' --output text)"
if [[ "$ROOT_ID" =~ ^r-[0-9a-z]{4,32}$ ]]; then echo "root r-…${ROOT_ID: -2}"; else echo "ROOT_ID lookup failed. Stop."; fi
echo "mgmt …${CLOUDGUARD_MANAGEMENT_ACCOUNT_ID: -4}  security …${CLOUDGUARD_SECURITY_ACCOUNT_ID: -4}  lab …${CLOUDGUARD_LAB_ACCOUNT_ID: -4}"
```

**0c. Lock-file check.** This is the same `lockcheck` as
[2A.4 step 0](#step-0--environment), repeated so this section stands alone. It must print
`new hashes in …: 0` and `lockcheck PASS: …`. On any `lockcheck FAIL: …` line, **stop**
(HCSEC-2026-64 freeze).

```bash
lockcheck() {
  local lock="$1/.terraform.lock.hcl" new n fail=0
  new="$(comm -23 \
        <(grep -ohE '"(h1|zh):[^"]+"' "$lock" | sort -u) \
        <(for r in packer-build wazuh-artifacts wazuh-runtime-identity wazuh-project; do
            git show "HEAD:terraform/$r/.terraform.lock.hcl"; done | grep -oE '"(h1|zh):[^"]+"' | sort -u))"
  n="$(printf '%s' "$new" | grep -c . || true)"
  echo "new hashes in $1: $n"
  if [ "$n" -ne 0 ]; then
    echo "lockcheck FAIL: new hashes: $n hash(es) in $lock are not in the Phase 1 reference set (HEAD):"
    printf '%s\n' "$new" | sed 's/^/  /'
    fail=1
  fi
  if ! git diff --quiet -- "$lock"; then
    echo "lockcheck FAIL: lock file differs from the committed copy: see git diff -- $lock"
    fail=1
  fi
  [ "$fail" -eq 0 ] && echo "lockcheck PASS: $1"
}
```

### Step 1 — Init and lock-file check (Management)

State goes to Management's state bucket under the key
`organization/structure/terraform.tfstate`. The block reuses the bootstrap root's Git-ignored
`backend.management.hcl` and overrides the key.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  terraform -chdir="$R" init -reconfigure -input=false \
    -backend-config="$BOOT/backend.management.hcl" \
    -backend-config="key=organization/structure/terraform.tfstate"
  lockcheck "$R"
)
```

### Step 2 — Plan to a file

The saved plan holds the account emails in plain text. `*.tfplan` is Git-ignored, and step 3
deletes the file after the apply.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  export TF_VAR_expected_account_id="$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  export TF_VAR_security_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  export TF_VAR_lab_account_id="$CLOUDGUARD_LAB_ACCOUNT_ID"
  export TF_VAR_security_account_email="$CLOUDGUARD_SECURITY_ACCOUNT_EMAIL"
  export TF_VAR_lab_account_email="$CLOUDGUARD_LAB_ACCOUNT_EMAIL"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"
  terraform -chdir="$R" plan -input=false -out=structure.tfplan
)
```

Review the plan before applying. Expect:
- exactly **`Plan: 2 to import, 5 to add, 2 to change, 0 to destroy.`**
- five OUs created: `Security`, `Sandbox`, and `Workloads` under the root, and
  `NonProduction` and `Production` under Workloads
- `aws_organizations_account.security` and `.lab`, each imported and "updated in-place".
  The only changes per account are:
  - `parent_id`, from the root ID to `(known after apply)`, which is the new OU
  - in `tags` and `tags_all`: `- "Enviornment"` removed and `+ "Environment"` added, with
    the same value (`Security` or `Lab`). This is the deliberate key correction.
  - the four default tags added in `tags_all`
- no change to `name`
- `email` is sensitive. After an import, `~ email = (sensitive value)` appears under a
  warning that the attribute "will be marked as sensitive" and that **"The value is
  unchanged"**. That's a change of sensitivity only, not of the email, and it's expected.
  It's a stop **only** if that line appears without "The value is unchanged".
- no "must be replaced", "forces replacement", or destroy
- no warning from `check "trusted_access_intact"`

One extra is acceptable: `close_on_deletion` and `create_govcloud` shown being set to `false`
on an imported account. These are Terraform-only arguments that make no API call. Observed
2026-12-08: both appeared on both accounts.

**Stop on anything else.** Don't apply. Delete the plan file and record the output.

### Step 3 — Apply the saved plan

The block prints the UTC time **before** the apply. Record it as `START_TIME` for step 6e.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  date -u +%Y-%m-%dT%H:%M:%SZ   # record as START_TIME for step 6e
  terraform -chdir="$R" apply -input=false structure.tfplan
  rm "$R/structure.tfplan"
)
```

If the apply fails part-way, don't retry blindly. Run a new plan (step 2). Terraform records
what it completed, so the new plan shows only what's left.

### Step 4 — Verify the structure (read-only)

Expect `Sandbox Security Workloads` under the root and `NonProduction Production` under
Workloads. The block fails unless Security's parent is the Security OU, Lab's is the Sandbox
OU, and Management's is still the root.

```bash
( set -euo pipefail
  p=cloudguard-readonly-mgmt
  ou_names() { aws organizations list-organizational-units-for-parent --profile "$p" --parent-id "$1" \
                 --query 'sort(OrganizationalUnits[].Name)' --output text; }
  parent_of() { aws organizations list-parents --profile "$p" --child-id "$1" --query 'Parents[0].[Type,Id]' --output text; }
  echo "root: $(ou_names "$ROOT_ID")"
  W="$(aws organizations list-organizational-units-for-parent --profile "$p" --parent-id "$ROOT_ID" \
        --query "OrganizationalUnits[?Name=='Workloads'].Id | [0]" --output text)"
  echo "Workloads: $(ou_names "$W")"
  for pair in "Security:$CLOUDGUARD_SECURITY_ACCOUNT_ID" "Sandbox:$CLOUDGUARD_LAB_ACCOUNT_ID"; do
    want="${pair%%:*}"; id="${pair#*:}"
    read -r type pid < <(parent_of "$id")
    [ "$type" = ORGANIZATIONAL_UNIT ]
    got="$(aws organizations describe-organizational-unit --profile "$p" --organizational-unit-id "$pid" \
            --query OrganizationalUnit.Name --output text)"
    echo "account …${id: -4}: parent OU $got (expect $want)"; [ "$got" = "$want" ]
  done
  read -r type pid < <(parent_of "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID")
  echo "management …${CLOUDGUARD_MANAGEMENT_ACCOUNT_ID: -4}: parent $type (expect ROOT)"; [ "$type" = ROOT ]
)
```

### Step 5 — Enable the SCP policy type (CLI, Management, one-time)

[D-027](DECISIONS.md#d-027--organization-management-boundary) keeps policy types out of
Terraform, so this is a reviewed CLI step.

**Expected effect:** AWS attaches the managed `FullAWSAccess` SCP to the root, every OU, and
every account. Effective permissions don't change. No custom SCP is created or attached here;
that's 2A.7.

**5a. Pre-check (read-only).** Expect no output: no policy type is enabled yet. If
`SERVICE_CONTROL_POLICY ENABLED` appears, skip 5b and record it.

```bash
aws organizations list-roots --profile cloudguard-readonly-mgmt \
  --query 'Roots[0].PolicyTypes[].[Type,Status]' --output text
```

**5b. Enable.** The block re-checks the root ID and that the SCP type isn't enabled. Expect
`SERVICE_CONTROL_POLICY` with `PENDING_ENABLE` or `ENABLED`.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  test "$(aws organizations list-roots --query 'Roots[0].Id' --output text)" = "$ROOT_ID"
  test -z "$(aws organizations list-roots --query "Roots[0].PolicyTypes[?Type=='SERVICE_CONTROL_POLICY'].Status" --output text)"
  aws organizations enable-policy-type --root-id "$ROOT_ID" --policy-type SERVICE_CONTROL_POLICY \
    --query 'Root.PolicyTypes[].[Type,Status]' --output text
)
```

- **Rollback:** `aws organizations disable-policy-type --root-id "$ROOT_ID" --policy-type
  SERVICE_CONTROL_POLICY`, under `cloudguard-admin`. Do this **only while no custom SCP is
  attached**. Disabling the type detaches every SCP, so after 2A.7 it would silently remove
  the guardrails.

### Step 6 — Verify after enablement

Use the read-only profile unless stated. If one is denied, re-run that single command under
`cloudguard-admin` and record that the admin profile was needed.

**6a. The SCP type is enabled.** Expect `SERVICE_CONTROL_POLICY ENABLED`. If it still says
`PENDING_ENABLE`, wait a minute and repeat.

```bash
aws organizations list-roots --profile cloudguard-readonly-mgmt \
  --query 'Roots[0].PolicyTypes[].[Type,Status]' --output text
```

**6b. `FullAWSAccess` is attached everywhere.** The block checks the root, all five OUs, and
the Security and Lab accounts, 8 targets in all. It fails unless each has exactly
`FullAWSAccess`.

```bash
( set -euo pipefail
  p=cloudguard-readonly-mgmt
  W="$(aws organizations list-organizational-units-for-parent --profile "$p" --parent-id "$ROOT_ID" \
        --query "OrganizationalUnits[?Name=='Workloads'].Id | [0]" --output text)"
  targets=("root:$ROOT_ID")
  while IFS=$'\t' read -r name id; do targets+=("OU $name:$id"); done < <(
    aws organizations list-organizational-units-for-parent --profile "$p" --parent-id "$ROOT_ID" \
      --query 'OrganizationalUnits[].[Name,Id]' --output text
    aws organizations list-organizational-units-for-parent --profile "$p" --parent-id "$W" \
      --query 'OrganizationalUnits[].[Name,Id]' --output text)
  targets+=("account Security:$CLOUDGUARD_SECURITY_ACCOUNT_ID" "account Lab:$CLOUDGUARD_LAB_ACCOUNT_ID")
  for t in "${targets[@]}"; do
    s="$(aws organizations list-policies-for-target --profile "$p" --target-id "${t##*:}" \
          --filter SERVICE_CONTROL_POLICY --query 'Policies[].Name' --output text)"
    echo "${t%%:*}: $s"; [ "$s" = FullAWSAccess ]
  done
  echo "targets: ${#targets[@]} (expect 8)"; [ "${#targets[@]}" -eq 8 ]
)
```

Compact form for a quick re-check. It prints one line per target, with IDs masked. Expect 8
lines, each ending in `FullAWSAccess`.

```bash
p=cloudguard-readonly-mgmt
ous() { aws organizations list-organizational-units-for-parent --profile "$p" --parent-id "$1" --query 'OrganizationalUnits[].Id' --output text; }
W="$(aws organizations list-organizational-units-for-parent --profile "$p" --parent-id "$ROOT_ID" --query "OrganizationalUnits[?Name=='Workloads'].Id | [0]" --output text)"
for t in "$ROOT_ID" $(ous "$ROOT_ID") $(ous "$W") "$CLOUDGUARD_SECURITY_ACCOUNT_ID" "$CLOUDGUARD_LAB_ACCOUNT_ID"; do
  case "$t" in r-*|ou-*) l="${t%%-*}-…" ;; *) l="…${t: -4}" ;; esac
  echo "$l $(aws organizations list-policies-for-target --profile "$p" --target-id "$t" --filter SERVICE_CONTROL_POLICY --query 'Policies[].Name' --output text)"
done
```

**6c. Access still works.** Every one of the eight CLI profiles must still return its role.
The block shows the masked account and the role name only. The full ARN ends in the session
name, which can be the operator's sign-in name.

```bash
for p in cloudguard-admin security-admin lab-admin security lab \
         cloudguard-readonly-mgmt cloudguard-readonly-security cloudguard-readonly-lab; do
  if out="$(aws sts get-caller-identity --profile "$p" --query '[Account,Arn]' --output text 2>&1)"; then
    read -r acct arn <<<"$out"
    printf '%-30s …%s %s\n' "$p" "${acct: -4}" "$(printf '%s' "$arn" | sed -E 's#^.*:assumed-role/([^/]+)/.*$#\1#')"
  else
    printf '%-30s FAILED: %s\n' "$p" "$out"
  fi
done
```

Compact form: one line per profile with the masked account and the role name, then the two
harmless reads. Expect eight `…<last4> AWSReservedSSO_<permission set>_…` lines.

```bash
for p in cloudguard-admin security-admin lab-admin security lab cloudguard-readonly-mgmt cloudguard-readonly-security cloudguard-readonly-lab; do
  printf '%-30s %s\n' "$p" "$(aws sts get-caller-identity --profile "$p" --query Arn --output text 2>&1 | sed -E 's#^arn:aws:sts::[0-9]{8}([0-9]{4}):assumed-role/([^/]+)/.*$#…\1 \2#')"
done
echo "lab VPCs: $(aws ec2 describe-vpcs --profile lab-admin --region us-east-2 --query 'length(Vpcs)' --output text)  security buckets: $(aws s3api list-buckets --profile security-admin --query 'length(Buckets)' --output text)"
```

On 2026-12-08 the reads returned 1 VPC and 3 buckets.

Then run one harmless read per account. Expect a number, a number, and `ALL`, with no
`AccessDenied`.

```bash
aws ec2 describe-vpcs --profile lab-admin --region us-east-2 --query 'length(Vpcs)' --output text
aws s3api list-buckets --profile security-admin --query 'length(Buckets)' --output text
aws organizations describe-organization --profile cloudguard-admin --query Organization.FeatureSet --output text
```

**6d. D-024 and D-025 are intact.** The block fails unless Security is still the IAM
delegated administrator and the trail is still logging. It also prints the trusted
principals. Expect `cloudtrail.amazonaws.com iam.amazonaws.com sso.amazonaws.com`.

```bash
( set -euo pipefail
  p=cloudguard-readonly-mgmt
  d="$(aws organizations list-delegated-administrators --profile "$p" --service-principal iam.amazonaws.com \
        --query 'DelegatedAdministrators[].Id' --output text)"
  echo "iam delegated admin: …${d: -4} (expect …${CLOUDGUARD_SECURITY_ACCOUNT_ID: -4})"
  [ "$d" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID" ]
  echo "trusted access: $(aws organizations list-aws-service-access-for-organization --profile "$p" \
        --query 'sort(EnabledServicePrincipals[].ServicePrincipal)' --output text)"
  l="$(aws cloudtrail get-trail-status --profile "$p" --region us-east-2 --name "$TRAIL_ARN" \
        --query IsLogging --output text)"
  echo "trail IsLogging: $l"; [ "$l" = True ]
)
```

**6e. The organization trail recorded the changes.** This reads the trail's own log files,
not the 90-day event history, so it shows what the durable D-025 evidence contains.
- **Where.** Organizations is a global service. Its events are logged in `us-east-1`, under
  the Management account's prefix in the Security log bucket:
  `AWSLogs/<ORG_ID>/<MANAGEMENT_ACCOUNT_ID>/CloudTrail/us-east-1/<YYYY>/<MM>/<DD>/`.
- **Profile.** Reading log objects needs `s3:GetObject`, which the read-only profile doesn't
  have (2A.4 step 5a), so this uses `security-admin`.
- **Lag.** Delivery takes 5–15 minutes after the event. An event missing soon after the
  change isn't a failure. Re-run later.
- **Window.** Set `START_TIME` to the time printed in step 3. The block downloads that UTC
  day's files. If the steps crossed midnight UTC, run it again for the next day.
- **`START_TIME` is the time recorded from step 3. Never re-run step 3 to obtain it.** If
  it's lost, use a time shortly before the recorded apply time.

The block downloads the day's Management `us-east-1` log files into a temporary directory,
lists the matching Organizations events with
[scripts/trail_events.py](../scripts/trail_events.py), and deletes the directory when it exits.
Each line shows the time, event name, `errorCode` or `OK`, the caller's identity type, the OU
name (for `CreateOrganizationalUnit`), and the first 8 characters of the event ID. Account IDs
are masked to their last 4 digits; no OU or root ID is printed.

```bash
START_TIME=2026-01-01T00:00:00Z   # replace with the time from step 3
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  day="${START_TIME:0:10}"; day="${day//-//}"
  tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
  aws s3 cp --recursive --quiet --exclude '*' --include '*.json.gz' \
    "s3://cloudguard-org-trail-${CLOUDGUARD_SECURITY_ACCOUNT_ID}/AWSLogs/${CLOUDGUARD_ORG_ID}/${CLOUDGUARD_MANAGEMENT_ACCOUNT_ID}/CloudTrail/us-east-1/${day}/" "$tmp/"
  python3 scripts/trail_events.py "$tmp" --start "$START_TIME" --source organizations.amazonaws.com \
    --names CreateOrganizationalUnit,MoveAccount,TagResource,UntagResource,EnablePolicyType
)
```

The script also prints `trail_events: read N log file(s)` on stderr. `0` files means the
download found nothing for that day, not that no event happened.

Expect these **OK** counts: `CreateOrganizationalUnit=5`, `MoveAccount=2`,
`TagResource=2`, `UntagResource=2` (the `Environment` tag fix), and `EnablePolicyType=1`.
- **Count only `OK` lines.** Terraform creates the OUs in parallel. Organizations refuses
  some concurrent creates with `ConcurrentModificationException`, and the provider retries
  them. Those refused attempts appear as extra lines with that `errorCode`. They're expected,
  and step 4 confirms no extra OUs exist. On 2026-12-08 there were 3.
- The trail recording refused attempts as well as successes is the intended D-025 property.
- Verified 2026-12-09 (`START_TIME` 2026-12-08T05:50:00Z): exactly the expected counts, each
  refused create followed by an `OK` create of the same OU, and `EnablePolicyType` at
  06:06:24Z ([record](CURRENT_STATE.md#2a4-and-2a5-follow-ups-recorded-2026-12-09)). That run
  used the earlier inline form of this block, before the identity-type column was added.

Record the results in [CURRENT_STATE.md](CURRENT_STATE.md): the plan summary, the structure,
the policy type, the 8 attachments, the access checks, D-024 and D-025, the event counts, and
which profile each check used.

### Step 7 — Rollback

Undo in reverse order. Each step is a separately authorized change with its own evidence.
1. **Disable the SCP policy type** (step 5 rollback), only while no custom SCP is attached.
2. **Move the accounts back to the root.**
   - In a reviewed change, set both accounts' `parent_id` to `local.root_id` in `main.tf`.
   - Plan (step 2). Expect **0 to add, 2 to change, 0 to destroy**.
   - Apply (step 3).
3. **Delete the OUs**, only if needed. Organizations deletes only empty OUs.
   - Remove their `prevent_destroy` in a reviewed change.
   - Plan, expecting **5 to destroy** and nothing else.
   - Apply.

**Never let Terraform destroy an `aws_organizations_account`.** To stop managing an account,
replace its resource with a `removed` block with `lifecycle { destroy = false }` (see the
[root README](../terraform/organization/structure/README.md#rollback)).

### Troubleshooting — orphaned state lock (412 PreconditionFailed)

**Symptom.** `plan` or `apply` fails with "Error acquiring the state lock" and
`PreconditionFailed` (StatusCode 412). The Lock Info `Who` is the operator's own user and
host, and `Created` is the same second the failing command started.

**Cause.** The lock is orphaned, not held by another run. With S3 native locking
(`use_lockfile`, D-026), Terraform creates the lock file with a conditional write. If the
first upload succeeds but its response is lost, the CLI retries. The retry fails the
condition because the file now exists, and Terraform reports the lock it just wrote as held.
This happened once, on 2026-12-08.

**Fix.**
1. Confirm no Terraform process is running: `pgrep -a terraform` must print nothing.
2. Copy the `ID` from the Lock Info and release it under the account's admin profile. For
   this root that's `cloudguard-admin`:

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  test -z "$(pgrep -a terraform || true)"
  LOCK_ID=00000000-0000-0000-0000-000000000000   # replace with the ID from the Lock Info
  terraform -chdir="$R" force-unlock -force "$LOCK_ID"
)
```

3. Re-run the failed step. A plan that failed on the lock wrote no plan file, so start again
   at step 2.

**Don't** force-unlock if `Who` is another user or host, or if `Created` is older than the
command you just ran. That lock may belong to a live run.

---

## Phase 2A.6 — root access and break-glass

**Status:** applied 2026-12-09
([record](CURRENT_STATE.md#phase-2a6-root-access-and-break-glass-applied-2026-12-09)). **Each
re-run still needs explicit operator authorization**, including the read-only blocks that
open a privileged root session (step 1). Every action lands in the D-025 organization trail.
- Decisions: [D-024](DECISIONS.md#d-024--centralized-root-access-and-iam-delegated-administration)
  (centralized root access, Security as IAM delegated administrator, Management root as the
  final break-glass) and
  [D-028](DECISIONS.md#d-028--organizationaccountaccessrole-trust-posture) (the
  `OrganizationAccountAccessRole` trust, **Accepted** 2026-12-09 after step 2).
- No Terraform root and no Terraform command. The HCSEC-2026-64 freeze doesn't affect this
  section.

Order: **0** environment → **1** member root credential audit → **2**
`OrganizationAccountAccessRole` (D-028) → **3** Management IAM user's inactive key → **4**
Management password policy → **5** break-glass test → **6** trail evidence → **7** record.
Steps 1–5 are independent of each other; run them in this order unless the operator decides
otherwise.

The blocks follow the [2A.4 rules](#phase-2a4--organization-trail): bash from the repository
root, one block at a time, no top-level `set -e`, each check or change in a `( ... )` subshell
with `set -euo pipefail`, an STS account check before every AWS change, its own `AWS_PROFILE`,
and one change per block. Deletions are in blocks of their own. **Run the next block only if
the previous one ended without an error.** Output masks account IDs to their last 4 digits;
copy only masked output into CURRENT_STATE.

### Step 0 — Environment

**0a. Clean environment, IDs, evidence directory.** No subshell: later blocks need these
values. It clears every `TF_VAR_*` and any AWS credential or profile left in the shell, loads
`.env.local`, and creates the evidence directory **outside the repository**, mode 700. Saved
trust documents (step 2) go there; they contain account IDs and never go into Git.

`START_2A6` is the earliest time for the step 6 evidence. It's written once to the evidence
directory and read back in later sessions, so re-running 0a keeps the first value.

```bash
for v in $(compgen -v TF_VAR_); do unset "$v"; done
unset AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
set -a; . ./.env.local; set +a
EVID="$HOME/cloudguard-evidence/2a6"
mkdir -p "$EVID"; chmod 700 "$HOME/cloudguard-evidence" "$EVID"
[ -s "$EVID/start-time" ] || date -u +%Y-%m-%dT%H:%M:%SZ > "$EVID/start-time"
START_2A6="$(cat "$EVID/start-time")"
echo "mgmt …${CLOUDGUARD_MANAGEMENT_ACCOUNT_ID: -4}  security …${CLOUDGUARD_SECURITY_ACCOUNT_ID: -4}  lab …${CLOUDGUARD_LAB_ACCOUNT_ID: -4}  org …${CLOUDGUARD_ORG_ID: -4}"
echo "evidence directory: \$HOME/cloudguard-evidence/2a6  START_2A6=$START_2A6"
```

**0b. Helpers.** Define these in the same shell. They're used inside the later subshells.
- `mask` masks every 12-digit run to `…` plus its last 4 digits (the
  [2A.4 step 4d](#step-4--verify) form).
- `root_session` checks the caller account, opens a 15-minute privileged root session for one
  target account with one AWS-managed root-task policy, and checks that the new identity is
  the target's root user. The credentials live only in that subshell's environment and are
  never printed. `AssumeRoot` rejects the global STS endpoint, so it uses `us-east-2`.
- `root_audit` reports the root user's console password, access keys, signing certificates,
  and MFA devices. It prints only counts and, for anything present, the last 4 characters of
  its ID.
- `trail_pull` downloads one account's organization-trail log files for one UTC day and one
  Region folder (or `all` of them) from the Security log bucket.
- `trail_by_region` runs [scripts/trail_events.py](../scripts/trail_events.py) once per
  downloaded Region folder and prints only the folders that hold a matching event.

```bash
mask() { sed -E 's/[0-9]{8}([0-9]{4})/…\1/g'; }

# root_session <caller-profile> <caller-account-id> <target-account-id> <root-task-policy-name>
root_session() {
  local creds ak sk st id acct arn
  [[ "$3" =~ ^[0-9]{12}$ ]] || { echo "root_session: target must be a 12-digit account ID" >&2; return 1; }
  export AWS_PROFILE="$1" AWS_REGION=us-east-2
  [ "$(aws sts get-caller-identity --query Account --output text)" = "$2" ] \
    || { echo "root_session: profile $1 is not account …${2: -4}" >&2; return 1; }
  creds="$(aws sts assume-root --region us-east-2 --endpoint-url https://sts.us-east-2.amazonaws.com \
             --target-principal "$3" --task-policy-arn "arn=arn:aws:iam::aws:policy/root-task/$4" \
             --duration-seconds 900 \
             --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text 2> >(mask >&2))" \
    || return 1
  read -r ak sk st <<<"$creds"; creds=
  [ -n "$st" ] || { echo "root_session: no credentials returned" >&2; return 1; }
  unset AWS_PROFILE
  export AWS_ACCESS_KEY_ID="$ak" AWS_SECRET_ACCESS_KEY="$sk" AWS_SESSION_TOKEN="$st"
  id="$(aws sts get-caller-identity --query '[Account,Arn]' --output text)" || return 1
  read -r acct arn <<<"$id"
  if [ "$acct" != "$3" ] || [[ "$arn" != *":root" ]]; then
    echo "root_session: unexpected identity $(mask <<<"$arn")" >&2; return 1
  fi
  echo "root session: $(mask <<<"$arn")  task $4  (15 minutes)"
}

# root_audit <target-account-id>   (inside a root_session)
root_audit() {
  local out pw keys certs mfa i s
  if out="$(aws iam get-login-profile 2>&1)"; then pw=PRESENT
  elif [[ "$out" == *NoSuchEntity* ]]; then pw=absent
  else echo "get-login-profile failed: $(mask <<<"$out")" >&2; return 1; fi
  keys="$(aws iam list-access-keys --query 'AccessKeyMetadata[].[AccessKeyId,Status]' --output text)" || return 1
  certs="$(aws iam list-signing-certificates --query 'Certificates[].[CertificateId,Status]' --output text)" || return 1
  mfa="$(aws iam list-mfa-devices --query 'MFADevices[].[SerialNumber]' --output text)" || return 1
  printf 'account …%s root: password=%s access_keys=%s signing_certificates=%s mfa_devices=%s\n' \
    "${1: -4}" "$pw" "$(grep -c . <<<"$keys" || true)" "$(grep -c . <<<"$certs" || true)" "$(grep -c . <<<"$mfa" || true)"
  while read -r i s; do if [ -n "$i" ]; then echo "  access key …${i: -4} $s"; fi; done <<<"$keys"
  while read -r i s; do if [ -n "$i" ]; then echo "  signing certificate …${i: -4} $s"; fi; done <<<"$certs"
  while read -r i; do if [ -n "$i" ]; then echo "  MFA device …${i: -4}"; fi; done <<<"$mfa"
  if [ "$pw" = absent ] && [ -z "$keys$certs$mfa" ]; then
    echo "matches D-024: no standing root credentials"
  else
    echo "DIFFERS from D-024: record it; step 1c removes it after separate authorization"
  fi
}

# trail_pull <account-id> <region|all> <YYYY/MM/DD> <dir>   (inside a block that set AWS_PROFILE)
trail_pull() {
  local acct="$1" regions="$2" day="$3" dir="$4" base r
  [[ "$acct" =~ ^[0-9]{12}$ ]] || { echo "trail_pull: account must be a 12-digit ID" >&2; return 1; }
  [[ "$day" =~ ^[0-9]{4}/[0-9]{2}/[0-9]{2}$ ]] || { echo "trail_pull: day must be YYYY/MM/DD" >&2; return 1; }
  [ -d "$dir" ] || { echo "trail_pull: $dir is not a directory" >&2; return 1; }
  base="s3://cloudguard-org-trail-${CLOUDGUARD_SECURITY_ACCOUNT_ID}/AWSLogs/${CLOUDGUARD_ORG_ID}/${acct}/CloudTrail"
  if [ "$regions" = all ]; then
    regions="$(aws s3 ls "$base/" 2> >(mask >&2) | awk '$1 == "PRE" { sub(/\/$/, "", $2); print $2 }')" || return 1
  fi
  for r in $regions; do
    [[ "$r" =~ ^[a-z]{2}(-[a-z]+)+-[0-9]$ ]] || { echo "trail_pull: unexpected Region folder $r" >&2; return 1; }
    aws s3 cp --recursive --quiet --exclude '*' --include '*.json.gz' "$base/$r/$day/" "$dir/$r/" 2> >(mask >&2) \
      || return 1
  done
  echo "trail_pull …${acct: -4} $day: $(find "$dir" -name '*.json.gz' | wc -l) log file(s) from $(wc -w <<<"$regions") Region folder(s)"
}

# trail_by_region <dir> <trail_events.py options…>
trail_by_region() {
  local dir="$1" d out found=0; shift
  for d in "$dir"/*/; do
    [ -d "$d" ] || continue
    out="$(python3 scripts/trail_events.py "$d" "$@" 2>"$dir/.err")" || { cat "$dir/.err" >&2; return 1; }
    if [ "$(wc -l <<<"$out")" -gt 1 ]; then echo "== Region folder $(basename "$d")"; echo "$out"; found=1; fi
  done
  [ "$found" = 1 ] || echo "no matching event in any Region folder"
}
```

### Step 1 — Member-account root credential audit

D-024's intended state is **no standing root credentials** in member accounts. `SecurityAudit`
can't read root credentials (2A.1 gap), so this uses a centralized-root-access privileged
session from Security, the IAM delegated administrator. The session is read-only by its
task policy.

**1a. What the audit session may call (read-only, `cloudguard-readonly-mgmt`).** Prints the
AWS-managed task policy's default version and checks that it allows the four IAM reads that
`root_audit` uses. `sts:GetCallerIdentity` needs no permission. **Stop if any is `MISSING`.**
A wildcard such as `iam:List*` would also show as missing; judge it by the printed document.
Observed 2026-12-09: default version `v1`, deny statements only. Everything except seven IAM
reads is denied, and those reads are denied on any resource other than
`arn:aws:iam::*:root`. The four reads above are allowed; the session can't change anything.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-readonly-mgmt
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  arn=arn:aws:iam::aws:policy/root-task/IAMAuditRootUserCredentials
  v="$(aws iam get-policy --policy-arn "$arn" --query Policy.DefaultVersionId --output text)"
  doc="$(aws iam get-policy-version --policy-arn "$arn" --version-id "$v" --query PolicyVersion.Document --output json)"
  echo "default version $v:"; printf '%s\n' "$doc"
  for a in iam:GetLoginProfile iam:ListAccessKeys iam:ListSigningCertificates iam:ListMFADevices; do
    if grep -q "\"$a\"" <<<"$doc"; then echo "allowed: $a"; else echo "MISSING: $a"; fi
  done
)
```

**1b. Audit, one block per account: Lab first, then Security.** Expect `password=absent
access_keys=0 signing_certificates=0 mfa_devices=0` and `matches D-024`.

Lab:

```bash
( set -euo pipefail
  root_session security-admin "$CLOUDGUARD_SECURITY_ACCOUNT_ID" "$CLOUDGUARD_LAB_ACCOUNT_ID" IAMAuditRootUserCredentials
  root_audit "$CLOUDGUARD_LAB_ACCOUNT_ID"
)
```

Security (the delegated administrator targeting itself):

```bash
( set -euo pipefail
  root_session security-admin "$CLOUDGUARD_SECURITY_ACCOUNT_ID" "$CLOUDGUARD_SECURITY_ACCOUNT_ID" IAMAuditRootUserCredentials
  root_audit "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
)
```

**Fallback, only if `assume-root` refuses the Security-targets-Security session.** On
2026-12-09 the delegated administrator opened a root session on its own account, so this
isn't needed; don't run it when the Security block worked. If it's ever refused, run the
same audit from Management, then record which caller worked.

```bash
( set -euo pipefail
  root_session cloudguard-admin "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID" "$CLOUDGUARD_SECURITY_ACCOUNT_ID" IAMAuditRootUserCredentials
  root_audit "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
)
```

**1c. Conditional and separately authorized: remove a root credential.** Run only for what 1b
reported present, one block per credential, with a session scoped to
`IAMDeleteRootUserCredentials`. Then repeat 1b for that account.
- Each block starts with `TARGET`: set it to `"$CLOUDGUARD_LAB_ACCOUNT_ID"` or
  `"$CLOUDGUARD_SECURITY_ACCOUNT_ID"`. For keys, certificates, and MFA devices, also set
  `LAST4` to the last 4 characters 1b printed.
- If 1b needed the Management fallback for Security, replace the first two `root_session`
  arguments with `cloudguard-admin "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"`.
- **Not reversible.** A deleted key or certificate can't be restored, and a removed password
  can only be recreated through password recovery (step 1d).
- Whether the task policy allows each delete below is unverified. Read it first, the same
  way as 1a, with `root-task/IAMDeleteRootUserCredentials`.

Console password:

```bash
TARGET=REPLACE   # "$CLOUDGUARD_LAB_ACCOUNT_ID" or "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
( set -euo pipefail
  [ "$TARGET" = "$CLOUDGUARD_LAB_ACCOUNT_ID" ] || [ "$TARGET" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID" ]
  root_session security-admin "$CLOUDGUARD_SECURITY_ACCOUNT_ID" "$TARGET" IAMDeleteRootUserCredentials
  aws iam delete-login-profile
  echo "deleted root password …${TARGET: -4} at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
)
```

One access key:

```bash
TARGET=REPLACE   # "$CLOUDGUARD_LAB_ACCOUNT_ID" or "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
LAST4=XXXX       # the last 4 characters printed by 1b
( set -euo pipefail
  [ "$TARGET" = "$CLOUDGUARD_LAB_ACCOUNT_ID" ] || [ "$TARGET" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID" ]
  [[ "$LAST4" =~ ^[A-Za-z0-9]{4}$ ]]
  root_session security-admin "$CLOUDGUARD_SECURITY_ACCOUNT_ID" "$TARGET" IAMDeleteRootUserCredentials
  id="$(aws iam list-access-keys --query 'AccessKeyMetadata[].AccessKeyId' --output text | tr '\t' '\n' | grep -E "${LAST4}\$" || true)"
  [ "$(grep -c . <<<"$id" || true)" -eq 1 ] || { echo "need exactly one access key ending in $LAST4" >&2; exit 1; }
  aws iam delete-access-key --access-key-id "$id"
  echo "deleted root access key …$LAST4 in …${TARGET: -4} at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
)
```

One signing certificate:

```bash
TARGET=REPLACE   # "$CLOUDGUARD_LAB_ACCOUNT_ID" or "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
LAST4=XXXX       # the last 4 characters printed by 1b
( set -euo pipefail
  [ "$TARGET" = "$CLOUDGUARD_LAB_ACCOUNT_ID" ] || [ "$TARGET" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID" ]
  [[ "$LAST4" =~ ^[A-Za-z0-9]{4}$ ]]
  root_session security-admin "$CLOUDGUARD_SECURITY_ACCOUNT_ID" "$TARGET" IAMDeleteRootUserCredentials
  id="$(aws iam list-signing-certificates --query 'Certificates[].CertificateId' --output text | tr '\t' '\n' | grep -E "${LAST4}\$" || true)"
  [ "$(grep -c . <<<"$id" || true)" -eq 1 ] || { echo "need exactly one certificate ending in $LAST4" >&2; exit 1; }
  aws iam delete-signing-certificate --certificate-id "$id"
  echo "deleted root signing certificate …$LAST4 in …${TARGET: -4} at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
)
```

One MFA device (deactivation):

```bash
TARGET=REPLACE   # "$CLOUDGUARD_LAB_ACCOUNT_ID" or "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
LAST4=XXXX       # the last 4 characters printed by 1b
( set -euo pipefail
  [ "$TARGET" = "$CLOUDGUARD_LAB_ACCOUNT_ID" ] || [ "$TARGET" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID" ]
  [[ "$LAST4" =~ ^[A-Za-z0-9]{4}$ ]]
  root_session security-admin "$CLOUDGUARD_SECURITY_ACCOUNT_ID" "$TARGET" IAMDeleteRootUserCredentials
  sn="$(aws iam list-mfa-devices --query 'MFADevices[].SerialNumber' --output text | tr '\t' '\n' | grep -E "${LAST4}\$" || true)"
  [ "$(grep -c . <<<"$sn" || true)" -eq 1 ] || { echo "need exactly one MFA device ending in $LAST4" >&2; exit 1; }
  aws iam deactivate-mfa-device --serial-number "$sn"
  echo "deactivated root MFA device …$LAST4 in …${TARGET: -4} at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
)
```

**1d. Operator note (no command).** Confirm that each member account's root email address
reaches a mailbox the operator controls. Recovering a member root password, after an
`IAMCreateRootUserPassword` session, depends on it. Record **yes or no** per account, never
the address.

### Step 2 — `OrganizationAccountAccessRole` (D-028)

[D-028](DECISIONS.md#d-028--organizationaccountaccessrole-trust-posture) replaces the role's
unconditioned trust of the whole Management account with a trust that only the Management
SSO `AdministratorAccess` role and the reserved `CloudGuardBreakGlass` role can use. The role
and its attached policy stay as they are.

Order within step 2: **2a** pattern check → **2a2** role usage in the last 90 days → **2a3**
deny-test pre-check → **2b** save the trust → **2c** render → **2d** apply (with the 2d
re-check if needed) → **2e** tests. **2f** is the rollback. 2a–2c are read-only or local; 2a2
can stop the step before anything changes.

**2a. The Management SSO administrator role matches the pattern (read-only,
`cloudguard-readonly-mgmt`).** Expect exactly one role, printed masked. **Stop if the block
fails:** the D-028 pattern would lock the administrators out of the role.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-readonly-mgmt
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  arns="$(aws iam list-roles --path-prefix /aws-reserved/ \
            --query "Roles[?starts_with(RoleName, 'AWSReservedSSO_AdministratorAccess_')].Arn" --output text)"
  tr '\t' '\n' <<<"$arns" | mask
  [ "$(wc -w <<<"$arns")" -eq 1 ]
  [[ "$arns" == "arn:aws:iam::${CLOUDGUARD_MANAGEMENT_ACCOUNT_ID}:role/aws-reserved/sso.amazonaws.com/"*"AWSReservedSSO_AdministratorAccess_"* ]]
  echo "matches the D-028 pattern"
)
```

**2a2. Who used the role in the last 90 days (read-only, before 2d, one block per account:
Lab, then Security).** D-028 leaves only two paths into the role. Before applying it, this
proves nothing else depends on it, so the change can't silently break an automation or a
workflow. CloudTrail event history keeps 90 days; the D-025 trail started only on 2026-12-08,
so event history is the longer record here.
- The block queries event history in **both `us-east-1` and `us-east-2`**, by
  `ResourceName` = the role name and, separately, = the role ARN (the documentation doesn't
  say which form event history indexes for IAM roles), and removes duplicates.
- It also reads the Management SSO `AdministratorAccess` role's unique ID under
  `cloudguard-readonly-mgmt`. In the member account, a cross-account `AssumeRole` record
  carries neither `sessionIssuer` nor `arn`, only the caller's `principalId` (observed
  2026-12-09, as identity type `AssumedRole`; `AWSAccount` is possible too). For both types
  without a `sessionIssuer` name, the block takes the role ID from `principalId` (the part
  before `:`) and recognises the administrator by it.
- One line per event: time, event name, `errorCode` or `OK`, identity type, the masked
  principal, the caller's account (last 4), and `expected` or `OTHER`. The principal is the
  issuing role's name for `AssumedRole` with a `sessionIssuer`; `mgmt-sso-admin (role ID)` or
  a masked role ID for `AssumedRole` without one and for `AWSAccount`; the first character of
  the user name for `IAMUser`; the service for `AWSService`; and `-` otherwise. Then a
  summary of distinct principals with counts.
- **`expected`** is the Management SSO administrator, by role name or role ID (any event),
  or one of the member
  account's own `AWSReservedSSO_*` roles reading or changing the role (not assuming it): for
  example the 2A.1 discovery reads, or 2b if it already ran.
- **Expect** no events, or only `expected` lines. **Any `OTHER` line is a stop:** the IAM user,
  a workload role, a service, or anything unrecognised used the role. The block then fails.
  Don't run 2d; the operator decides first, and records the decision.
- **Profile.** `CloudGuardReadOnly` (`SecurityAudit`) allows `cloudtrail:LookupEvents`
  (verified 2026-12-09). If it's ever denied, change the `AWS_PROFILE` line to `lab-admin` /
  `security-admin` (read-only call) and record which profile worked.
- **Limit.** Only the two Regions are searched. An `AssumeRole` through another Region's STS
  endpoint wouldn't show; the step 6 trail (from 2026-12-08) covers all Regions.
- **After 2d it's a positive control, not a gate.** The run itself creates events on the
  role: each member account's own SSO administrator's `UpdateAssumeRolePolicy` (2d) and the
  Management SSO administrator's `AssumeRole` (2e allow test), both `expected`. A re-run then
  shows that the block sees real events. On 2026-12-09 it found exactly these 2 per account.

Lab:

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-readonly-lab   # if LookupEvents is denied: lab-admin, and record it
  acct="$CLOUDGUARD_LAB_ACCOUNT_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$acct"
  admin_id="$(aws iam list-roles --profile cloudguard-readonly-mgmt --path-prefix /aws-reserved/ \
                --query "Roles[?starts_with(RoleName, 'AWSReservedSSO_AdministratorAccess_')].RoleId" --output text)"
  [[ "$admin_id" =~ ^AROA[A-Z0-9]{12,}$ ]]
  since="$(date -u -d '90 days ago' +%Y-%m-%dT%H:%M:%SZ)"; echo "since $since"
  tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
  for r in us-east-1 us-east-2; do
    i=0
    for v in OrganizationAccountAccessRole "arn:aws:iam::${acct}:role/OrganizationAccountAccessRole"; do
      i=$((i + 1))
      aws cloudtrail lookup-events --region "$r" --start-time "$since" \
        --lookup-attributes "AttributeKey=ResourceName,AttributeValue=$v" \
        --query 'Events[].CloudTrailEvent' --output json > "$tmp/$r-$i.json"
    done
  done
  python3 - "$tmp" "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID" "$acct" "$admin_id" <<'PY'
import collections, json, pathlib, re, sys
tmp, mgmt, member, admin_id = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
def mask(t): return re.sub(r"(?<![0-9])[0-9]{8}([0-9]{4})(?![0-9])", r"…\1", t)
seen, rows = set(), []
for f in sorted(tmp.glob("*.json")):
    for raw in json.loads(f.read_text() or "[]") or []:
        e = json.loads(raw)
        if e.get("eventID") in seen:
            continue
        seen.add(e.get("eventID"))
        u = e.get("userIdentity") or {}
        kind, acct = str(u.get("type") or "-"), str(u.get("accountId") or "")
        issuer = str(((u.get("sessionContext") or {}).get("sessionIssuer") or {}).get("userName") or "")
        pid = str(u.get("principalId") or "").split(":")[0]
        if kind == "AssumedRole" and issuer:
            who = issuer
        elif kind in ("AssumedRole", "AWSAccount"):
            who = "mgmt-sso-admin (role ID)" if pid == admin_id else (f"{pid[:4]}…{pid[-4:]}" if pid else "-")
        elif kind == "IAMUser":
            who = str(u.get("userName") or "-")[:1] + "…"
        elif kind == "AWSService":
            who = str(u.get("invokedBy") or "-")
        else:
            who = "-"
        name = str(e.get("eventName"))
        mgmt_admin = who == "mgmt-sso-admin (role ID)" or (acct == mgmt and who.startswith("AWSReservedSSO_AdministratorAccess_"))
        own_sso = acct == member and who.startswith("AWSReservedSSO_") and name != "AssumeRole"
        rows.append((str(e.get("eventTime")), name, str(e.get("errorCode") or "OK"), kind, who,
                     f"…{acct[-4:]}" if acct else "-", "expected" if mgmt_admin or own_sso else "OTHER"))
for r in sorted(rows):
    print(mask("  ".join(r)))
print(f"events: {len(rows)}")
for (name, who, acct, verdict), n in sorted(collections.Counter((r[1], r[4], r[5], r[6]) for r in rows).items()):
    print(mask(f"  {n:4d}  {name} by {who} ({acct}) {verdict}"))
if any(r[6] == "OTHER" for r in rows):
    print("STOP: a principal other than the Management SSO administrator used or changed the role. Decide before 2d.")
    sys.exit(1)
print("no use other than the Management SSO administrator" if rows else "no events in 90 days")
PY
)
```

Security: the same block with two changed lines, shown in full so it can be pasted as is.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-readonly-security   # if LookupEvents is denied: security-admin, and record it
  acct="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$acct"
  admin_id="$(aws iam list-roles --profile cloudguard-readonly-mgmt --path-prefix /aws-reserved/ \
                --query "Roles[?starts_with(RoleName, 'AWSReservedSSO_AdministratorAccess_')].RoleId" --output text)"
  [[ "$admin_id" =~ ^AROA[A-Z0-9]{12,}$ ]]
  since="$(date -u -d '90 days ago' +%Y-%m-%dT%H:%M:%SZ)"; echo "since $since"
  tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
  for r in us-east-1 us-east-2; do
    i=0
    for v in OrganizationAccountAccessRole "arn:aws:iam::${acct}:role/OrganizationAccountAccessRole"; do
      i=$((i + 1))
      aws cloudtrail lookup-events --region "$r" --start-time "$since" \
        --lookup-attributes "AttributeKey=ResourceName,AttributeValue=$v" \
        --query 'Events[].CloudTrailEvent' --output json > "$tmp/$r-$i.json"
    done
  done
  python3 - "$tmp" "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID" "$acct" "$admin_id" <<'PY'
import collections, json, pathlib, re, sys
tmp, mgmt, member, admin_id = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
def mask(t): return re.sub(r"(?<![0-9])[0-9]{8}([0-9]{4})(?![0-9])", r"…\1", t)
seen, rows = set(), []
for f in sorted(tmp.glob("*.json")):
    for raw in json.loads(f.read_text() or "[]") or []:
        e = json.loads(raw)
        if e.get("eventID") in seen:
            continue
        seen.add(e.get("eventID"))
        u = e.get("userIdentity") or {}
        kind, acct = str(u.get("type") or "-"), str(u.get("accountId") or "")
        issuer = str(((u.get("sessionContext") or {}).get("sessionIssuer") or {}).get("userName") or "")
        pid = str(u.get("principalId") or "").split(":")[0]
        if kind == "AssumedRole" and issuer:
            who = issuer
        elif kind in ("AssumedRole", "AWSAccount"):
            who = "mgmt-sso-admin (role ID)" if pid == admin_id else (f"{pid[:4]}…{pid[-4:]}" if pid else "-")
        elif kind == "IAMUser":
            who = str(u.get("userName") or "-")[:1] + "…"
        elif kind == "AWSService":
            who = str(u.get("invokedBy") or "-")
        else:
            who = "-"
        name = str(e.get("eventName"))
        mgmt_admin = who == "mgmt-sso-admin (role ID)" or (acct == mgmt and who.startswith("AWSReservedSSO_AdministratorAccess_"))
        own_sso = acct == member and who.startswith("AWSReservedSSO_") and name != "AssumeRole"
        rows.append((str(e.get("eventTime")), name, str(e.get("errorCode") or "OK"), kind, who,
                     f"…{acct[-4:]}" if acct else "-", "expected" if mgmt_admin or own_sso else "OTHER"))
for r in sorted(rows):
    print(mask("  ".join(r)))
print(f"events: {len(rows)}")
for (name, who, acct, verdict), n in sorted(collections.Counter((r[1], r[4], r[5], r[6]) for r in rows).items()):
    print(mask(f"  {n:4d}  {name} by {who} ({acct}) {verdict}"))
if any(r[6] == "OTHER" for r in rows):
    print("STOP: a principal other than the Management SSO administrator used or changed the role. Decide before 2d.")
    sys.exit(1)
print("no use other than the Management SSO administrator" if rows else "no events in 90 days")
PY
)
```

**2a3. Deny-test pre-check (read-only, before 2d).** The 2e console deny test proves the trust
condition only if the Management IAM user's own policies would allow `sts:AssumeRole` on the
role. This block simulates exactly that for the single Management IAM user (looked up as in
3a), against each member account's `OrganizationAccountAccessRole`, **one role per call**, and
prints `…<last4>  <decision>  <matching policy>`, for example `…1626  allowed
AdministratorAccess`.
- **One role per call.** On 2026-12-09 a single call with both cross-account role ARNs
  returned one row, with the simulator's placeholder resource name
  `arn:aws:iam::${Account}:${RelativeId}`, and the block printed the wrong verdict. Don't
  simulate them together.
- **`allowed` for both:** the deny test after 2d is real evidence of the trust condition.
- **Anything else** (`implicitDeny`, `explicitDeny`): record it. The deny test then can't tell
  the trust condition from a missing permission, so the 2d read-back is the evidence.
- The simulation evaluates the user's identity policies only, not the role's trust, so it's
  the same before and after 2d.
- **Profile.** `SecurityAudit` allows `iam:SimulatePrincipalPolicy` (verified 2026-12-09). If
  it's ever denied under `cloudguard-readonly-mgmt`, change the `AWS_PROFILE` line to
  `cloudguard-admin` (the call is read-only) and record that the admin profile was needed.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-readonly-mgmt   # if simulation is denied: cloudguard-admin, and record it
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  u="$(aws iam list-users --query 'Users[].UserName' --output text)"
  echo "IAM users: $(wc -w <<<"$u") (expect 1)"; [ "$(wc -w <<<"$u")" -eq 1 ]
  arn="$(aws iam get-user --user-name "$u" --query User.Arn --output text)"
  n=0
  for acct in "$CLOUDGUARD_LAB_ACCOUNT_ID" "$CLOUDGUARD_SECURITY_ACCOUNT_ID"; do
    res="$(aws iam simulate-principal-policy --policy-source-arn "$arn" --action-names sts:AssumeRole \
             --resource-arns "arn:aws:iam::${acct}:role/OrganizationAccountAccessRole" \
             --query 'EvaluationResults[0].[EvalDecision,MatchedStatements[0].SourcePolicyId]' --output text)"
    read -r decision policy <<<"$res"
    printf '…%s  %s  %s\n' "${acct: -4}" "$decision" "${policy//"$u"/${u:0:1}…}" | mask
    if [ "$decision" = allowed ]; then n=$((n + 1)); fi
  done
  if [ "$n" -eq 2 ]; then
    echo "user ${u:0:1}…: allowed for both. The 2e deny test is real evidence of the trust condition."
  else
    echo "user ${u:0:1}…: NOT allowed for both. Record it; the 2d read-back is the evidence, not the deny test."
  fi
)
```

**2b. Save the current trust (read-only, one block per account).** The original is saved once,
to `$EVID/oaar-trust-<last4>-original.json`, and never overwritten, so a re-run after step 2d
can't replace the rollback copy. Expect a single statement allowing
`arn:aws:iam::…<mgmt>:root` with no condition, and `AdministratorAccess` attached.

Lab:

```bash
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  acct="$CLOUDGUARD_LAB_ACCOUNT_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$acct"
  f="$EVID/oaar-trust-${acct: -4}-original.json"
  if [ -e "$f" ]; then echo "kept the existing saved original"
  else
    aws iam get-role --role-name OrganizationAccountAccessRole \
      --query Role.AssumeRolePolicyDocument --output json > "$f.tmp"
    mv "$f.tmp" "$f"; chmod 600 "$f"
  fi
  mask < "$f"
  echo "attached: $(aws iam list-attached-role-policies --role-name OrganizationAccountAccessRole --query 'AttachedPolicies[].PolicyName' --output text)"
  echo "inline:   $(aws iam list-role-policies --role-name OrganizationAccountAccessRole --query PolicyNames --output text)"
)
```

Security:

```bash
( set -euo pipefail
  export AWS_PROFILE=security-admin
  acct="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$acct"
  f="$EVID/oaar-trust-${acct: -4}-original.json"
  if [ -e "$f" ]; then echo "kept the existing saved original"
  else
    aws iam get-role --role-name OrganizationAccountAccessRole \
      --query Role.AssumeRolePolicyDocument --output json > "$f.tmp"
    mv "$f.tmp" "$f"; chmod 600 "$f"
  fi
  mask < "$f"
  echo "attached: $(aws iam list-attached-role-policies --role-name OrganizationAccountAccessRole --query 'AttachedPolicies[].PolicyName' --output text)"
  echo "inline:   $(aws iam list-role-policies --role-name OrganizationAccountAccessRole --query PolicyNames --output text)"
)
```

**2c. Render the D-028 trust (local, no AWS call).** Writes `$EVID/oaar-trust-new.json`,
validates it as JSON, and shows a masked diff against each saved original. Expect the diff to
add the `Sid` and the `Condition` block and nothing else.

```bash
( set -euo pipefail
  MGMT="$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"; [[ "$MGMT" =~ ^[0-9]{12}$ ]]
  umask 077
  cat > "$EVID/oaar-trust-new.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "ManagementAdminAndBreakGlassOnly",
    "Effect": "Allow",
    "Principal": { "AWS": "arn:aws:iam::${MGMT}:root" },
    "Action": "sts:AssumeRole",
    "Condition": { "ArnLike": { "aws:PrincipalArn": [
      "arn:aws:iam::${MGMT}:role/aws-reserved/sso.amazonaws.com/*AWSReservedSSO_AdministratorAccess_*",
      "arn:aws:iam::${MGMT}:role/CloudGuardBreakGlass"
    ] } }
  }]
}
EOF
  python3 -m json.tool "$EVID/oaar-trust-new.json" > /dev/null
  for f in "$EVID"/oaar-trust-*-original.json; do
    echo "== ${f##*/} -> oaar-trust-new.json"
    diff <(python3 -m json.tool --sort-keys "$f" | mask) \
         <(python3 -m json.tool --sort-keys "$EVID/oaar-trust-new.json" | mask) || true
  done
)
```

**2d. Apply, one block per account: Lab first, then Security.** Each block checks the account,
requires the saved original, applies the rendered trust, prints the change time, and reads the
trust back. It fails if the read-back differs from the rendered file. IAM is eventually
consistent: if the read-back still shows the original, wait a few seconds and run the
**2d re-check** below before treating it as a failure.

Lab:

```bash
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  acct="$CLOUDGUARD_LAB_ACCOUNT_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$acct"
  test -s "$EVID/oaar-trust-${acct: -4}-original.json"
  aws iam update-assume-role-policy --role-name OrganizationAccountAccessRole \
    --policy-document "file://$EVID/oaar-trust-new.json"
  echo "changed at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  aws iam get-role --role-name OrganizationAccountAccessRole --query Role.AssumeRolePolicyDocument --output json \
    | python3 -m json.tool --sort-keys > "$EVID/oaar-trust-${acct: -4}-applied.json"
  if diff <(python3 -m json.tool --sort-keys "$EVID/oaar-trust-new.json" | mask) <(mask < "$EVID/oaar-trust-${acct: -4}-applied.json"); then
    echo "read-back matches the D-028 trust"
  else echo "read-back DIFFERS from the rendered trust (diff above)"; exit 1; fi
)
```

Security:

```bash
( set -euo pipefail
  export AWS_PROFILE=security-admin
  acct="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$acct"
  test -s "$EVID/oaar-trust-${acct: -4}-original.json"
  aws iam update-assume-role-policy --role-name OrganizationAccountAccessRole \
    --policy-document "file://$EVID/oaar-trust-new.json"
  echo "changed at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  aws iam get-role --role-name OrganizationAccountAccessRole --query Role.AssumeRolePolicyDocument --output json \
    | python3 -m json.tool --sort-keys > "$EVID/oaar-trust-${acct: -4}-applied.json"
  if diff <(python3 -m json.tool --sort-keys "$EVID/oaar-trust-new.json" | mask) <(mask < "$EVID/oaar-trust-${acct: -4}-applied.json"); then
    echo "read-back matches the D-028 trust"
  else echo "read-back DIFFERS from the rendered trust (diff above)"; exit 1; fi
)
```

**2d re-check (read-only, can run on its own).** Re-reads one account's trust under that
account's admin profile and compares it with `oaar-trust-new.json`, the same way 2d does. It
changes nothing in AWS; it overwrites the local `oaar-trust-<last4>-applied.json` with the
latest read-back. Set `RECHECK` to `lab` or `security`.

```bash
RECHECK=lab   # lab or security
( set -euo pipefail
  case "$RECHECK" in
    lab)      export AWS_PROFILE=lab-admin;      acct="$CLOUDGUARD_LAB_ACCOUNT_ID" ;;
    security) export AWS_PROFILE=security-admin; acct="$CLOUDGUARD_SECURITY_ACCOUNT_ID" ;;
    *) echo "RECHECK must be lab or security" >&2; exit 1 ;;
  esac
  test "$(aws sts get-caller-identity --query Account --output text)" = "$acct"
  test -s "$EVID/oaar-trust-new.json"
  aws iam get-role --role-name OrganizationAccountAccessRole --query Role.AssumeRolePolicyDocument --output json \
    | python3 -m json.tool --sort-keys > "$EVID/oaar-trust-${acct: -4}-applied.json"
  if diff <(python3 -m json.tool --sort-keys "$EVID/oaar-trust-new.json" | mask) <(mask < "$EVID/oaar-trust-${acct: -4}-applied.json"); then
    echo "…${acct: -4}: read-back matches the D-028 trust"
  else echo "…${acct: -4}: read-back DIFFERS from the rendered trust (diff above)"; exit 1; fi
)
```

**2e. Tests.**

*Allow.* The Management SSO administrator can still assume the role in both accounts. Expect
`…<last4> OrganizationAccountAccessRole 2a6-oaar-test` for Lab and Security. The temporary
credentials stay in the subshell.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  for acct in "$CLOUDGUARD_LAB_ACCOUNT_ID" "$CLOUDGUARD_SECURITY_ACCOUNT_ID"; do
    creds="$(aws sts assume-role --region us-east-2 --role-arn "arn:aws:iam::${acct}:role/OrganizationAccountAccessRole" \
               --role-session-name 2a6-oaar-test --duration-seconds 900 \
               --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text 2> >(mask >&2))"
    read -r ak sk st <<<"$creds"; creds=
    arn="$(env -u AWS_PROFILE AWS_ACCESS_KEY_ID="$ak" AWS_SECRET_ACCESS_KEY="$sk" AWS_SESSION_TOKEN="$st" \
             aws sts get-caller-identity --region us-east-2 --query Arn --output text)"
    [[ "$arn" == "arn:aws:sts::${acct}:assumed-role/OrganizationAccountAccessRole/2a6-oaar-test" ]]
    sed -E 's#^arn:aws:sts::[0-9]{8}([0-9]{4}):assumed-role/([^/]+)/(.*)$#…\1 \2 \3#' <<<"$arn"
  done
)
```

*Deny (manual, console).* Sign in to the console as the Management IAM user and use **Switch
Role** to `OrganizationAccountAccessRole` in Lab, then in Security. **Expect both to fail.**
Record only the outcome and the UTC time.
- How to read it depends on the **2a3 pre-check**, run before 2d. If 2a3 said `allowed` for
  both accounts, the user's own policies would have let it in, so a failure here is evidence
  of the D-028 trust condition. If 2a3 said anything else, the failure can't tell the trust
  condition from a missing permission: record "denied", and the 2d read-back is the evidence.
- Sign out afterwards.

*Regression.* The member-account administrators are unaffected. Expect
`AWSReservedSSO_AdministratorAccess_…` in Lab and Security.

```bash
for p in lab-admin security-admin; do
  printf '%-15s %s\n' "$p" "$(aws sts get-caller-identity --profile "$p" --query Arn --output text 2>&1 \
    | sed -E 's#^arn:aws:sts::[0-9]{8}([0-9]{4}):assumed-role/([^/]+)/.*$#…\1 \2#')"
done
```

**2f. Rollback (separately authorized).** Restore the saved original, one block per account.
Shown for Lab; for Security use `security-admin` and `$CLOUDGUARD_SECURITY_ACCOUNT_ID`.

```bash
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  acct="$CLOUDGUARD_LAB_ACCOUNT_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$acct"
  test -s "$EVID/oaar-trust-${acct: -4}-original.json"
  aws iam update-assume-role-policy --role-name OrganizationAccountAccessRole \
    --policy-document "file://$EVID/oaar-trust-${acct: -4}-original.json"
  echo "restored at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
)
```

### Step 3 — Management IAM user's inactive access key

D-024 keeps the Management IAM user until the Phase 5 workload migrations and deletes its
inactive access key now.

**3a. Inventory (read-only, `cloudguard-readonly-mgmt`).** The block fails unless there's
exactly one IAM user with exactly one key, and that key is `Inactive`. It prints the user
name masked to its first character, and for the key only its last 4 characters, status,
creation date, and last use. **Write down the last 4 characters** for 3b.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-readonly-mgmt
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  u="$(aws iam list-users --query 'Users[].UserName' --output text)"
  echo "IAM users: $(wc -w <<<"$u") (expect 1)"; [ "$(wc -w <<<"$u")" -eq 1 ]
  keys="$(aws iam list-access-keys --user-name "$u" --query 'AccessKeyMetadata[].[AccessKeyId,Status,CreateDate]' --output text)"
  while read -r id st created; do
    [ -n "$id" ] || continue
    read -r used svc < <(aws iam get-access-key-last-used --access-key-id "$id" \
                           --query 'AccessKeyLastUsed.[LastUsedDate,ServiceName]' --output text </dev/null)
    echo "user ${u:0:1}…  key …${id: -4}  status=$st  created=$created  last_used=$used  service=$svc"
  done <<<"$keys"
  n="$(grep -c . <<<"$keys" || true)"
  echo "keys: $n (expect 1, Inactive)"; [ "$n" -eq 1 ]; [ "$(cut -f2 <<<"$keys")" = Inactive ]
)
```

**3b. Delete the key (`cloudguard-admin`). Not reversible:** a deleted access key can't be
restored, only replaced by a new key. Set `KEY_LAST4` to the value the operator confirmed in
3a. The block re-reads the key and deletes it only if it's still the one `Inactive` key with
those last 4 characters.

```bash
KEY_LAST4=XXXX   # replace with the last 4 characters confirmed in 3a
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  [[ "$KEY_LAST4" =~ ^[A-Z0-9]{4}$ ]]
  u="$(aws iam list-users --query 'Users[].UserName' --output text)"; [ "$(wc -w <<<"$u")" -eq 1 ]
  keys="$(aws iam list-access-keys --user-name "$u" --query 'AccessKeyMetadata[].[AccessKeyId,Status]' --output text)"
  [ "$(grep -c . <<<"$keys" || true)" -eq 1 ]
  read -r id st <<<"$keys"
  [ "$st" = Inactive ]
  [ "${id: -4}" = "$KEY_LAST4" ]
  aws iam delete-access-key --user-name "$u" --access-key-id "$id"
  echo "deleted key …$KEY_LAST4 at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
)
```

**3c. Verify (read-only).** Expect `0`.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-readonly-mgmt
  u="$(aws iam list-users --query 'Users[].UserName' --output text)"; [ "$(wc -w <<<"$u")" -eq 1 ]
  echo "access keys: $(aws iam list-access-keys --user-name "$u" --query 'length(AccessKeyMetadata)' --output text)"
)
```

### Step 4 — Management account password policy

The policy applies to IAM users in Management only: today, the one IAM user. Root and IAM
Identity Center passwords aren't affected.

**4a. Current policy (read-only).** Expect `NoSuchEntity`: no policy is set.

```bash
aws iam get-account-password-policy --profile cloudguard-readonly-mgmt --output json 2>&1 | mask
```

**4b. Set the policy (`cloudguard-admin`).**
- Minimum length 14; uppercase, lowercase, numbers, and symbols required; the last 24
  passwords can't be reused; users may change their own password.
- **No maximum age and no hard expiry.** Omitting `--max-password-age` means passwords never
  expire.
- Rationale: CIS length and reuse settings, and no forced periodic rotation, per NIST
  SP 800-63B. A Security Hub password-policy control may flag the missing maximum age in
  Phase 2B; that's an accepted deviation, to record there.

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  aws iam update-account-password-policy --minimum-password-length 14 \
    --require-uppercase-characters --require-lowercase-characters --require-numbers --require-symbols \
    --password-reuse-prevention 24 --allow-users-to-change-password --no-hard-expiry
  echo "set at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
)
```

**4c. Verify (read-only).** Expect length 14, all four character classes `True`, reuse 24,
`AllowUsersToChangePassword True`, `ExpirePasswords False`, `HardExpiry False`, and no
`MaxPasswordAge`. The IAM user's existing password isn't forced to change; the policy applies
at its next change.

```bash
aws iam get-account-password-policy --profile cloudguard-readonly-mgmt --output json | mask
```

**4d. Rollback (separately authorized).**

```bash
( set -euo pipefail
  export AWS_PROFILE=cloudguard-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"
  aws iam delete-account-password-policy
)
```

### Step 5 — Break-glass test through the Management root user (manual, console)

**Before.** The operator confirms access to the Management root email inbox and to the root
MFA device, then notes the UTC time.

**Test.**
1. Open a private browser window and choose the root user sign-in.
2. Expect an MFA prompt after the password. **If there's no MFA prompt, stop and record it:**
   D-024 assumes root MFA is on.
3. Make one read-only view only, for example the IAM dashboard. **Change nothing.**
4. Sign out, close the window, and note the UTC time.

**After.** Run the step 6 `ConsoleLogin` evidence. Expect one `ConsoleLogin` with identity
type `Root`, `MFAUsed=Yes`, and `OK`. Record the Region folder it landed in.

#### Break-glass procedure

Use the least powerful path that solves the problem. Each path is a declared break-glass: the
operator states the reason and the start time before starting.

| Scenario | Path |
| --- | --- |
| Identity Center down or misconfigured | Management root → repair Identity Center |
| Member-account access lost while Identity Center works | Management SSO admin → `OrganizationAccountAccessRole` |
| Identity Center unavailable and member access needed | Management root creates `CloudGuardBreakGlass` → assume `OrganizationAccountAccessRole` → delete the role afterwards |
| Member root needed (rare) | `security-admin` → `assume-root IAMCreateRootUserPassword` → password recovery via the member root mailbox → delete the credentials again afterwards |
| Management lockout | Management root |

**The `CloudGuardBreakGlass` path in detail.** The root user can't assume roles, so it creates
the role for another Management principal to use:
- **Trust:** one named Management IAM principal, with `aws:MultiFactorAuthPresent` required.
  Today that's the Management IAM user. After its Phase 5 retirement, it's a temporary IAM
  user the root user creates for the incident.
- **Permissions:** only `sts:AssumeRole` on `arn:aws:iam::*:role/OrganizationAccountAccessRole`.
- That principal assumes `CloudGuardBreakGlass`, then the member account's
  `OrganizationAccountAccessRole`, whose D-028 trust allows exactly this role name.
- Afterwards the root user deletes the role, and any temporary user and its credentials.

The role exists only during a declared break-glass. **Creating it at any other time is
forbidden.** Its `CreateRole` event in the trail is a high-signal event; an alert on it is
Phase 2B work.

**After any real use:**
- Record it in [CURRENT_STATE.md](CURRENT_STATE.md): reason, path, times, and what changed.
- Review the trail for the whole window with step 6.
- Rotate whatever was exposed: the root password, a member root password created for the
  incident, temporary users and their credentials.

**Recommendation (an operator decision, not part of this task).** Register a second MFA
device for the Management root user and store it separately from the first, so that losing
one device isn't a lockout.

### Step 6 — Trail evidence

The trail's own log files are the durable evidence. Run these under `security-admin`, because
reading log objects needs `s3:GetObject` (2A.4 step 5a). **Wait at least 15 minutes after the
last change.**
- `START_2A6` comes from step 0.
- Each block starts with `DAY`: set it to the UTC day of that change (`YYYY/MM/DD`). If the
  changes span several days, repeat the block for each day.
- Each block downloads into a temporary directory and deletes it on exit.
- Global services log in `us-east-1`. Where the Region isn't certain, the block downloads
  every Region folder for the day and reports the folders where the event was found. The
  folder is evidence too.

**6a. `AssumeRoot`: Security's prefix, `us-east-2`.** `AssumeRoot` is logged under **both**
the caller's prefix and the target's prefix, as two records with different event IDs
(observed 2026-12-09). A session Security opens on itself shows once.
- To count the sessions a caller opened, read the caller's prefix. To see every session
  opened *against* an account, read the target's prefix.
- Security's prefix therefore holds the sessions Security opened (Lab, and Security itself)
  **plus** any session another account opened against Security. Expect one `OK` per step 1
  session, with the task policy and the masked target in the detail.
- If the 1b fallback ran, repeat with `"$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"` as the first
  `trail_pull` argument. Management's prefix shows the sessions Management opened.
- On 2026-12-09 Security's prefix showed 3 lines: 2 opened by Security and 1 opened by
  Management (the fallback), which Management's prefix also showed. Lab's prefix wasn't
  read; it should hold the target-side record of the Lab session (unverified).

```bash
DAY=2026/01/01   # replace with the UTC day of the change (YYYY/MM/DD)
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
  trail_pull "$CLOUDGUARD_SECURITY_ACCOUNT_ID" us-east-2 "$DAY" "$tmp"
  python3 scripts/trail_events.py "$tmp" --start "$START_2A6" --source sts.amazonaws.com --names AssumeRoot
)
```

**6b. `UpdateAssumeRolePolicy`: Lab and Security, `us-east-1`.** Expect one `OK` with detail
`OrganizationAccountAccessRole` per account (two if 2f rolled back).

```bash
DAY=2026/01/01   # replace with the UTC day of the change (YYYY/MM/DD)
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
  for acct in "$CLOUDGUARD_LAB_ACCOUNT_ID" "$CLOUDGUARD_SECURITY_ACCOUNT_ID"; do
    mkdir "$tmp/${acct: -4}"; echo "== account …${acct: -4}"
    trail_pull "$acct" us-east-1 "$DAY" "$tmp/${acct: -4}"
    python3 scripts/trail_events.py "$tmp/${acct: -4}" --start "$START_2A6" --source iam.amazonaws.com --names UpdateAssumeRolePolicy
  done
)
```

**6c. `AssumeRole` by the allow test: Management, the caller, all Region folders.** Expect two
`OK` lines with identity type `AssumedRole` and detail `…<last4>/OrganizationAccountAccessRole`,
one per member account, in `us-east-2`. Ignore other roles in the detail column. The block
also lists `IAMUser` attempts: the console deny test's refused `AssumeRole` calls appear with
`AccessDenied` in **`us-east-1`**, because console Switch Role uses the global STS endpoint,
and with detail `-`, because a refused call carries no `requestParameters` (observed
2026-12-09, one per account). Record them and their folder.

```bash
DAY=2026/01/01   # replace with the UTC day of the change (YYYY/MM/DD)
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
  trail_pull "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID" all "$DAY" "$tmp"
  for t in AssumedRole IAMUser; do echo "== identity type $t"
    trail_by_region "$tmp" --start "$START_2A6" --source sts.amazonaws.com --names AssumeRole --identity-type "$t"; done
)
```

**6d. `DeleteAccessKey` and `UpdateAccountPasswordPolicy`: Management, `us-east-1`.** Expect
one `OK` each.

```bash
DAY=2026/01/01   # replace with the UTC day of the change (YYYY/MM/DD)
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
  trail_pull "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID" us-east-1 "$DAY" "$tmp"
  python3 scripts/trail_events.py "$tmp" --start "$START_2A6" --source iam.amazonaws.com --names DeleteAccessKey,UpdateAccountPasswordPolicy
)
```

**6e. Root `ConsoleLogin`: Management, all Region folders.** Expect one `OK` with identity type
`Root` and `MFAUsed=Yes`. Record the Region folder: on 2026-12-09 it landed in **`us-east-2`**,
not `us-east-1`. A `Failure` line is a failed sign-in attempt; record it too.

```bash
DAY=2026/01/01   # replace with the UTC day of the change (YYYY/MM/DD)
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
  trail_pull "$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID" all "$DAY" "$tmp"
  trail_by_region "$tmp" --start "$START_2A6" --source signin.amazonaws.com --names ConsoleLogin --identity-type Root
)
```

**6f. The root sessions' own actions: Lab and Security, all Region folders.** 6a shows the
`AssumeRoot` calls from the caller's side; this shows what each root session did in its
target account.
- Expect, per account, one line for each `root_audit` call per 1b session, with identity type
  `Root`: `GetLoginProfile`, `ListAccessKeys`, `ListSigningCertificates`, `ListMFADevices`.
- `GetLoginProfile` shows `NoSuchEntityException`, not `OK`, when there's no password.
  That's the expected D-024 result, so its `OK` count is 0.
- If 1c ran, set `WITH_1C=yes` to add the delete calls, and expect one `OK` line per deletion.
- Record the Region folder. On 2026-12-09 every call was in `us-east-1`, with identity type
  `Root`. If nothing matches, re-run without `--identity-type Root` and record the identity
  type the root sessions were logged with.

```bash
DAY=2026/01/01   # replace with the UTC day of the step 1 sessions (YYYY/MM/DD)
WITH_1C=no       # yes if any 1c deletion ran
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
  names=GetLoginProfile,ListAccessKeys,ListSigningCertificates,ListMFADevices
  if [ "$WITH_1C" = yes ]; then names="$names,DeleteLoginProfile,DeleteAccessKey,DeleteSigningCertificate,DeactivateMFADevice"; fi
  for acct in "$CLOUDGUARD_LAB_ACCOUNT_ID" "$CLOUDGUARD_SECURITY_ACCOUNT_ID"; do
    mkdir "$tmp/${acct: -4}"; echo "== account …${acct: -4}"
    trail_pull "$acct" all "$DAY" "$tmp/${acct: -4}"
    trail_by_region "$tmp/${acct: -4}" --start "$START_2A6" --source iam.amazonaws.com --names "$names" --identity-type Root
  done
)
```

### Step 7 — Record

Record in [CURRENT_STATE.md](CURRENT_STATE.md), masked, with which profile ran each step and
the UTC times:
- **Step 1:** 1a's allowed actions; per account, the audit line and verdict; which caller
  worked for Security (`security-admin` or the Management fallback); any 1c deletion and the
  repeat audit; 1d yes or no per account.
- **Step 2:** the 2a pattern check; the 2a2 role-usage result per account (event count,
  distinct principals, which profile worked, and the operator's decision if anything was
  `OTHER`); the 2a3 simulation result and which profile ran it; the original trust (masked)
  and attached policies; the 2d change times and read-back results (and any re-check); the
  allow, deny, and regression test outcomes, the deny test read according to 2a3. Then
  set [D-028](DECISIONS.md#d-028--organizationaccountaccessrole-trust-posture) to
  **Accepted** with the date.
- **Step 3:** the key's last 4, creation and last-used dates, the deletion time, and the
  0-key verification.
- **Step 4:** the before state, the setting time, and the verified policy.
- **Step 5:** the before and after times, the MFA prompt, and the view used.
- **Step 6:** each block's lines and counts, and the Region folder of each event. For 6f, per
  account: the root session's IAM calls, their status, and the Region folder.
- Any deviation, refusal, or fallback, as found.

Then update the 2A.6 row in [ROADMAP.md](ROADMAP.md) and the Snapshot.

---

## Phase 1 state migration

**Status: complete. All four Phase 1 roots are on the D-026 S3 backends.** Root 1,
`terraform/wazuh-runtime-identity` (Lab), was **migrated and verified on 2026-12-17 (UTC)**
([record](CURRENT_STATE.md#phase-1-state-migration-root-1-migrated-and-verified-2026-12-17)).
Its run showed that Terraform gives the S3 copy a new lineage, so steps 4a and 6d now check
the state's content, not its lineage. Root 2, `terraform/wazuh-project` (Lab), was **migrated
and verified on 2026-12-21 (UTC)**
([record](CURRENT_STATE.md#phase-1-state-migration-root-2-migrated-and-verified-2026-12-21),
[blocks](#root-2--terraformwazuh-project-lab)). Its state was empty, so Terraform copied
nothing and the S3 key has no object yet. Its run showed that bash history expansion can
break a pasted block, so every step 0a now starts with `set +H`. Roots 3 and 4,
`terraform/wazuh-artifacts` and `terraform/packer-build` (Security), were **migrated and
verified on 2026-12-21 PT (2026-12-22 UTC)**, with one PR and one session for both
([record](CURRENT_STATE.md#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21),
[blocks](#roots-3-and-4--the-security-roots-one-pr-and-one-session)). Root 4 first promoted
its `security` workspace state to the default workspace. Their run showed that the `.backup`
Terraform writes carries its own `terraform_version`, so root 4's step 5 no longer expects it
to be byte-identical to a state an older Terraform wrote. This was a 2A.3 follow-up.
[D-026](DECISIONS.md#d-026--per-account-terraform-state-backends) is the decision, and the
[2A.3 design, section 6](designs/2A3-iac-safety-baseline.md#6-state-migration-and-recovery-drill)
is the plan.
- **Each root's run needs its own explicit operator authorization.** It writes state to S3
  or configures the S3 backend. It creates, changes or destroys no AWS resource.
- Success for a root: `terraform plan` on the S3 backend shows **no changes**. Root 2's state
  is empty, so it has its own success check ([its step 4b](#root-2-step-4--verify)). Root
  4's plan runs in the default workspace, with no `TF_WORKSPACE`
  ([its step 4b](#root-4-step-4--verify)).
- The HCSEC-2026-64 freeze allows it: no new Terraform or provider version. `init` runs
  without `-upgrade`, against the committed lock file, and `lockcheck` must print `PASS`.

Order: **1** `wazuh-runtime-identity` (Lab) → **2** `wazuh-project` (Lab) → **3**
`wazuh-artifacts` (Security) → **4** `packer-build` (Security). The architect moved
`wazuh-project` from fourth to second on 2026-12-21, ahead of the order in the 2A.3 design,
section 6. Both Lab roots are on S3 since 2026-12-21, so the 2A.7 apply's precondition that
the Lab Phase 1 roots are migrated is met. Root 3 `wazuh-artifacts` and root 4
`packer-build` (Security) followed in one PR and one session after one fresh backup
(2026-12-21 PT). Next, after their PR merges, is the desktop decommission checklist in
CURRENT_STATE. The recovery drill on `wazuh-project`, possible now that root 2 is on S3, is a
separately authorized follow-up.

### Per-root procedure

**First, a code PR (no AWS), one per root.** Roots 3 and 4 share one (2026-12-21). It adds:
- `backend.tf` with `backend "s3" {}`
- `required_version = ">= 1.10"` for S3 native locking. The `hashicorp/aws ~> 6.57.0`
  constraint stays.
- the account guard: a required `expected_account_id` and the provider's
  `allowed_account_ids`
- `lifecycle { prevent_destroy = true }` on the resources listed in the
  [2A.3 design, section 3](designs/2A3-iac-safety-baseline.md#3-prevent_destroy-on-persistent-resources)
- a root README with init, plan and rollback, and the root's blocks in this section

The PR must leave the plan unchanged: no `default_tags`, renames, `moved` blocks, or new or
changed resource arguments. The lock file doesn't change.

**Then the run, after authorization.** Run it on the workstation that holds the local state,
from the PR branch:

| Step | What | Pass |
| --- | --- | --- |
| 0 | Environment (its first line is `set +H`), helpers, branch and tool checks | `OK` |
| 1 | Pre-flight: a byte-exact copy of the local state into an archive outside the repository (mode 700). Record serial, lineage, resource count and SHA-256. The S3 key must not exist. | `404` |
| 2 | `terraform init -migrate-state` with the account's `backend.<account>.hcl` and a `key=` override | `Successfully configured the backend "s3"!` |
| 3 | `lockcheck` | `lockcheck PASS` |
| 4 | The S3 object's resources and outputs are identical (`jq -S`) to the pre-migration copy's, with the same resource count and SSE-S3. Record its new lineage, serial and version ID. Then `terraform plan -detailed-exitcode`. | exit code `0`, `No changes.` |
| 5 | Move the local leftovers into the archive, never deleting them, and record their SHA-256 | the state list reads from S3 |
| 6 | Rollback, only if step 3 or 4 fails | a plan with exit code `0` on the restored local state |
| 7 | Record, push, CI, merge. Merge only after step 4 passes. | |

**Step 0a starts with `set +H`,** which turns off bash history expansion: with it on, any `!`
in a pasted block can make bash silently drop the block's first lines, `set -euo pipefail`
included, and run the rest at the top level.

**Prerequisite, before step 1:** a **fresh encrypted off-machine backup**, made after the
root's last state change, with the gpg procedure below (D-026). One backup covers a
session, so roots 3 and 4 shared one. It must hold:
- every state file and state backup under `terraform/`, selected with `-name '*.tfstate*'`.
  The pattern used for the 2026-12-21 backup missed
  `terraform/packer-build/terraform.tfstate.pre-management-retirement.backup`.
- `~/cloudguard-state-archive`, if the workstation has one: the archives of the roots
  already migrated. The desktop's was in the decommission backup and was then deleted
  (2026-12-21 PT).

**The gpg procedure.** Use it for every manual backup: state, archives, evidence. Three
blocks, in bash from the repository root, with `set +H` already run:
1. **List** the files into `$LIST`, one absolute path per line. That list is the
   backup's definition and the verify step's expectation.
2. **Make** the backup: `tar` piped straight into `gpg --symmetric --cipher-algo AES256`.
   **Never write a plaintext tarball to disk**, not even temporarily.
3. **Verify** it: decrypt and list it, streamed, and compare the listing with `$LIST`.

`--no-symkey-cache` stops gpg-agent from caching the passphrase. So the verify step asks for
it again, and passing proves the passphrase you stored decrypts the backup. Without it, a
cached passphrase could pass the verify even if the stored copy is wrong.

```bash
# 1. Name the backup and list its files. Not in a subshell: blocks 2 and 3 need the names.
#    Edit the find commands for a backup other than a state migration's.
TS="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP="$HOME/cloudguard-state-backup-$TS.tar.gz.gpg"
LIST="$HOME/cloudguard-state-backup-$TS.files"
( set -euo pipefail; umask 077
  { find "$PWD/terraform" -type f -name '*.tfstate*'
    [ ! -d "$HOME/cloudguard-state-archive" ] || find "$HOME/cloudguard-state-archive" -type f
  } | sort > "$LIST"
  echo "$(wc -l < "$LIST") files to back up:"; cat "$LIST"
)
```

```bash
# 2. Make it: tar streams into gpg. Asks for the passphrase twice. No plaintext on disk.
( set -euo pipefail; umask 077
  [ -s "$LIST" ] || { echo "STOP: the file list is empty" >&2; exit 1; }
  [ ! -e "$BACKUP" ] || { echo "STOP: $BACKUP already exists" >&2; exit 1; }
  while IFS= read -r f; do
    [ -f "$f" ] || { echo "STOP: not a regular file: $f" >&2; exit 1; }
  done < "$LIST"
  tar -czf - -T "$LIST" \
    | gpg --symmetric --cipher-algo AES256 --no-symkey-cache --output "$BACKUP" \
    || { rm -f -- "$BACKUP"; echo "STOP: backup failed; nothing usable was written" >&2; exit 1; }
  echo "$(basename "$BACKUP"): $(stat -c %s "$BACKUP") bytes, sha256 $(sha256sum "$BACKUP" | cut -c1-8)…"
)
```

```bash
# 3. Verify: decrypt and list, streamed, against the list. Asks for the passphrase from the vault.
( set -euo pipefail
  listing="$(gpg --decrypt --no-symkey-cache "$BACKUP" | tar -tzf - | grep -v '/$' | sort)"
  [ -n "$listing" ] || { echo "STOP: decrypt or list failed" >&2; exit 1; }
  if diff <(sed 's#^/##' "$LIST" | sort) <(printf '%s\n' "$listing"); then
    echo "backup verified: all $(wc -l < "$LIST") files present"
  else
    echo "STOP: the listing differs from the list (< missing, > unexpected). Don't upload." >&2; exit 1
  fi
)
```

`tar` drops the leading `/` from member names, so block 3 compares without it.

- **A gpg-agent pinentry timeout cancels the backup.** If the passphrase prompt times out,
  gpg writes nothing usable, and block 2 removes the partial file. Run blocks 2 and 3 again.
- **The passphrase** is kept in the operator's OneDrive Personal Vault, apart from the
  backups. Never record the passphrase itself, and never store it with a backup.
- **The 2026-12-06 backup.** Its passphrase wasn't retained, so its `.gpg` couldn't be
  decrypted. On 2026-12-21 PT its plaintext, `~/cloudguard-state-2026-12-06.tar.gz` (77
  entries, readable), was found on the desktop. That tarball is inside the decommission
  backup `cloudguard-decommission-backup-20261222T034605Z.tar.gz.gpg`, so its contents are
  recovered. The old `.gpg` and the plaintext tarball were deleted after that backup was
  verified and uploaded. The decommission backup is the most complete recovery point: it
  holds the former local state of all four Phase 1 roots
  ([record](CURRENT_STATE.md#desktop-decommission-completed-2026-12-21)).
- **Upload** the verified backup to Security's state bucket, under `manual-backups/`
  ([D-030](DECISIONS.md#d-030--encrypted-manual-state-backups-in-securitys-state-bucket)).
  That is the off-machine copy. Set `BACKUP` to the verified file's path first. The block
  refuses to overwrite an existing key. It uploads with `security-admin` and SSE-S3
  (`AES256`), then streams the object back and compares its SHA-256 and size with the local
  file's.
- **Record** the backup's file name and date, its verification, and its upload: the key and
  the first 8 hex digits of its SHA-256.

```bash
( set -euo pipefail
  mask() { sed -E 's/[0-9]{8}([0-9]{4})/…\1/g'; }
  export AWS_PROFILE=security-admin
  test -s "${BACKUP:?set BACKUP to the verified .tar.gz.gpg file}"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  b="cloudguard-tfstate-${CLOUDGUARD_SECURITY_ACCOUNT_ID}"; k="manual-backups/${BACKUP##*/}"
  if out="$(aws s3api head-object --bucket "$b" --key "$k" 2>&1)"; then
    echo "STOP: $k already exists. Never overwrite a backup." >&2; exit 1
  fi
  [[ "$out" == *"(404)"* ]] || { echo "STOP: head-object: $(mask <<<"$out")" >&2; exit 1; }
  sha="$(sha256sum "$BACKUP" | cut -d' ' -f1)"
  aws s3 cp "$BACKUP" "s3://$b/$k" --sse AES256 --only-show-errors 2> >(mask >&2)
  read -r sse size < <(aws s3api head-object --bucket "$b" --key "$k" \
    --query '[ServerSideEncryption, ContentLength]' --output text 2> >(mask >&2))
  remote="$(aws s3 cp "s3://$b/$k" - 2> >(mask >&2) | sha256sum | cut -d' ' -f1)"
  echo "s3 $k: $sse, $size bytes; sha256 local ${sha:0:8}…, streamed back ${remote:0:8}…"
  [ "$sse" = AES256 ] && [ "$size" -eq "$(stat -c %s "$BACKUP")" ] && [ "$remote" = "$sha" ] \
    || { echo "STOP: the uploaded object doesn't match the local file. Don't record it." >&2; exit 1; }
  echo "upload verified"
)
```

To restore one, download it with `security-admin` (`aws s3 cp s3://<bucket>/manual-backups/<file> .`)
and decrypt it with the passphrase from the vault.

| # | Root | Account and profile | Backend file in `terraform/bootstrap/state-backend/` | Key | Local state today |
| --- | --- | --- | --- | --- | --- |
| 1 | `terraform/wazuh-runtime-identity` | Lab, `lab-admin` | `backend.lab.hcl` | `wazuh-runtime-identity/terraform.tfstate` | **Migrated 2026-12-17 (UTC).** It was `terraform.tfstate`, `default` workspace, 5 resources. [Blocks below.](#root-1--terraformwazuh-runtime-identity-lab) |
| 2 | `terraform/wazuh-project` | Lab, `lab-admin` | `backend.lab.hcl` | `wazuh-project/terraform.tfstate` | **Migrated 2026-12-21 (UTC).** It was `terraform.tfstate`, `default`, serial 28, 0 resources and 0 outputs, plus `terraform.tfstate.backup`, the 2026-12-03 pre-teardown state. Both are archived. Terraform copied nothing, so the key has no object yet. The success check was step 4b, with no plan. [Blocks below.](#root-2--terraformwazuh-project-lab) |
| 3 | `terraform/wazuh-artifacts` | Security, `security-admin` | `backend.security.hcl` | `wazuh-artifacts/terraform.tfstate` | **Migrated 2026-12-21 PT (2026-12-22 UTC).** It was `terraform.tfstate`, `default`, serial 11: 7 entries, 11 instances, 10 of them managed, 5 outputs. It is archived. The plan after the migration showed no changes. [Blocks below.](#root-3--terraformwazuh-artifacts-security) |
| 4 | `terraform/packer-build` | Security, `security-admin` | `backend.security.hcl` | `packer-build/terraform.tfstate` | **Migrated 2026-12-21 PT (2026-12-22 UTC).** It was `terraform.tfstate.d/security/terraform.tfstate` (workspace `security`), serial 13, 12 managed resources, which step 1b promoted to `default`. The `default` workspace's empty Management state (serial 29), `terraform.tfstate.backup` and `terraform.tfstate.pre-management-retirement.backup` are archived, not migrated (D-026). The plan in the default workspace showed no changes. [Blocks below.](#root-4--terraformpacker-build-security) |

**What `init -migrate-state` does to the local files.** After the copy, Terraform empties the
local `terraform.tfstate` (0 bytes) and writes the state it read to
`terraform.tfstate.backup`, stamped with its own `terraform_version`. So the backup is
byte-identical to the pre-migration copy only if the same Terraform version wrote the local
state, as for roots 1 and 3 (1.17.2). Root 4's state was written by 1.16.2: its backup
differed from the original in `terraform_version` only, and so did its SHA-256 (2026-12-21).
Step 1 keeps the byte-exact copy, and the rollback restores from it. Step 5 records what is
actually left. Keep the root's
`.terraform/` directory: it holds the backend setting that steps 4 and 6 read. A local state
with no resources and no outputs (root 2) is a different case: Terraform copies nothing and
leaves the local files alone, as root 2's run showed on 2026-12-21
([root 2](#root-2--terraformwazuh-project-lab)).

**What it does to the S3 copy: a new lineage.** Terraform 1.17.2 copies the resources and
outputs, but the S3 state starts a **new lineage at serial 1** (observed 2026-12-17, root 1).
So step 4a doesn't compare lineage or serial. It requires the resources and outputs to be
identical to the pre-migration copy's, and records the new lineage, serial and version ID in
`$ARCHIVE/postmigration.env`. Step 6d uses that record to decide whether the S3 object is
this run's.

**Reading the `-migrate-state` prompt.** The question is always `Do you want to copy existing
state to the new backend?`. The text above it tells the cases apart:
- `No existing state was found in the newly configured "s3" backend.` This is step 2's
  expected case. Type exactly `yes`. `no` starts the root on an empty S3 state. If that
  happens, roll back (step 6).
- `An existing non-empty state already exists in the new backend.` Don't answer. Press
  Ctrl-C: nothing is copied, and the root stays on its local state. Stop and record it.

### Root 1 — `terraform/wazuh-runtime-identity` (Lab)

The blocks follow the [2A.4 rules](#phase-2a4--organization-trail): bash (WSL) from the
repository root, one block at a time, no top-level `set -e`, and each check or change in a
`( ... )` subshell with `set -euo pipefail`. Every block that calls AWS checks the account
with STS first. Output masks account IDs to their last 4 digits. **Run the next block only if
the previous one ended without an error.**
- The `-migrate-state` blocks end with that command, because it waits for your answer.
- If an STS check fails with an expired token, run `aws sso login --profile lab-admin` and
  repeat the block.
- Keep this section open from the PR while you run it. The rollback switches the checkout
  to `main`, which doesn't have this section until the merge.

#### Step 0 — Environment and branch

**0a. Environment.** No subshell: later blocks need these values. In a new shell, run 0a and
0b again. The block clears `TF_VAR_*`, the Terraform settings that could redirect a command
(`TF_WORKSPACE`, `TF_DATA_DIR`, `TF_CLI_ARGS*`), and any AWS profile or credential, then
loads `.env.local`. `ARCHIVE` is outside the repository. Step 1 creates it. Its first line,
`set +H`, turns off bash history expansion: with it on, any `!` in a pasted block can make
bash silently drop the block's first lines, `set -euo pipefail` included.

```bash
set +H   # turn off history expansion (see above)
for v in $(compgen -v TF_VAR_) $(compgen -v TF_CLI_ARGS); do unset "$v"; done
unset TF_WORKSPACE TF_DATA_DIR AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
set -a; . ./.env.local; set +a
BRANCH=feat/2a3-migrate-wazuh-runtime-identity
R=terraform/wazuh-runtime-identity
KEY=wazuh-runtime-identity/terraform.tfstate
BOOT="$PWD/terraform/bootstrap/state-backend"   # holds the Git-ignored backend.<account>.hcl files
BUCKET="cloudguard-tfstate-${CLOUDGUARD_LAB_ACCOUNT_ID}"
ARCHIVE="$HOME/cloudguard-state-archive/wazuh-runtime-identity"
echo "lab …${CLOUDGUARD_LAB_ACCOUNT_ID: -4}  security …${CLOUDGUARD_SECURITY_ACCOUNT_ID: -4}  key $KEY  archive \$HOME/cloudguard-state-archive/wazuh-runtime-identity"
```

**0b. Helpers.** `mask` is the 2A.6 form: every 12-digit run becomes `…` plus its last 4
digits. `lockcheck` is the current form from [2A.4 step 0](#step-0--environment). It ends
with `lockcheck PASS: <root>`, or with one `lockcheck FAIL:` line per failed part, and then
returns non-zero.

```bash
mask() { sed -E 's/[0-9]{8}([0-9]{4})/…\1/g'; }

lockcheck() {
  local lock="$1/.terraform.lock.hcl" new n fail=0
  new="$(comm -23 \
        <(grep -ohE '"(h1|zh):[^"]+"' "$lock" | sort -u) \
        <(for r in packer-build wazuh-artifacts wazuh-runtime-identity wazuh-project; do
            git show "HEAD:terraform/$r/.terraform.lock.hcl"; done | grep -oE '"(h1|zh):[^"]+"' | sort -u))"
  n="$(printf '%s' "$new" | grep -c . || true)"
  echo "new hashes in $1: $n"
  if [ "$n" -ne 0 ]; then
    echo "lockcheck FAIL: new hashes: $n hash(es) in $lock are not in the Phase 1 reference set (HEAD):"
    printf '%s\n' "$new" | sed 's/^/  /'
    fail=1
  fi
  if ! git diff --quiet -- "$lock"; then
    echo "lockcheck FAIL: lock file differs from the committed copy: see git diff -- $lock"
    fail=1
  fi
  [ "$fail" -eq 0 ] && echo "lockcheck PASS: $1"
}
```

**0c. Checks (no AWS call).** **Run from the PR branch, not `main`.** The block stops unless:
- the checkout is on `$BRANCH`, with no uncommitted change in the root and its `backend.tf`
  present
- Terraform is `1.17.2` (`/.terraform-version`), and `jq` and `sha256sum` are installed.
  Use HashiCorp's release binary, never a snap or another auto-updating channel. On
  2026-12-11 the desktop's snap updated itself to 1.17.3, and this check stopped root 1's
  run (CURRENT_STATE, HCSEC-2026-64 section).
- the root's selected workspace is `default`
- `backend.lab.hcl` is Git-ignored and names the Lab bucket, `us-east-2`,
  `use_lockfile = true`, and `encrypt = true`

```bash
( set -euo pipefail
  b="$(git branch --show-current)"
  [ "$b" = "$BRANCH" ] || { echo "STOP: on branch '$b'. Run from $BRANCH, not main." >&2; exit 1; }
  [ -z "$(git status --porcelain -- "$R")" ] || { echo "STOP: uncommitted changes in $R" >&2; exit 1; }
  test -f "$R/backend.tf"
  command -v jq >/dev/null; command -v sha256sum >/dev/null
  test "$(terraform version -json | jq -r .terraform_version)" = "$(cat .terraform-version)"
  test "$(terraform -chdir="$R" workspace show)" = default
  git check-ignore -q "$BOOT/backend.lab.hcl"
  grep -qxE "bucket[[:space:]]*=[[:space:]]*\"$BUCKET\"" "$BOOT/backend.lab.hcl"
  grep -qxE 'region[[:space:]]*=[[:space:]]*"us-east-2"' "$BOOT/backend.lab.hcl"
  grep -qxE 'use_lockfile[[:space:]]*=[[:space:]]*true' "$BOOT/backend.lab.hcl"
  grep -qxE 'encrypt[[:space:]]*=[[:space:]]*true' "$BOOT/backend.lab.hcl"
  echo "OK: $b at $(git rev-parse --short HEAD), Terraform $(cat .terraform-version), workspace default, backend.lab.hcl for cloudguard-tfstate-…${CLOUDGUARD_LAB_ACCOUNT_ID: -4}"
)
```

#### Step 1 — Pre-flight

**Before this step:** the fresh encrypted off-machine backup (see the prerequisite above).

The block:
- stops if a `terraform` process is running, if the root has a workspace directory, or if
  `$ARCHIVE` holds an earlier attempt (see [6e](#step-6--rollback-only-if-step-3-or-4-fails))
- copies the local state byte for byte to `$ARCHIVE/terraform.tfstate.pre-migration`, mode
  600 in a mode 700 directory. This copy is the rollback source.
- records serial, lineage, resource count and SHA-256 in `$ARCHIVE/preflight.env`, for
  steps 2, 4 and 6. It stops unless the count is 5.
- requires `404` from `head-object` on the S3 key, and prints how many object versions and
  delete markers the bucket holds under it

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=lab-admin
  test "$(git branch --show-current)" = "$BRANCH"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  st="$R/terraform.tfstate"
  test -s "$st"
  test ! -e "$R/terraform.tfstate.d"
  [ ! -e "$ARCHIVE/preflight.env" ] || { echo "STOP: the archive holds an earlier attempt. See step 6e." >&2; exit 1; }
  mkdir -p "$ARCHIVE"; chmod 700 "$HOME/cloudguard-state-archive" "$ARCHIVE"
  cp "$st" "$ARCHIVE/terraform.tfstate.pre-migration"; chmod 600 "$ARCHIVE/terraform.tfstate.pre-migration"
  cmp "$st" "$ARCHIVE/terraform.tfstate.pre-migration"
  IFS=$'\t' read -r serial lineage count tfv < <(jq -r '[.serial, .lineage, (.resources | length), .terraform_version] | @tsv' "$st")
  [ "$count" -eq 5 ] || { echo "STOP: $count resources in the local state, expected 5" >&2; exit 1; }
  if out="$(aws s3api head-object --bucket "$BUCKET" --key "$KEY" 2>&1)"; then
    echo "STOP: the S3 key already exists" >&2; exit 1
  fi
  [[ "$out" == *"(404)"* ]] || { echo "STOP: head-object: $(mask <<<"$out")" >&2; exit 1; }
  hist="$(aws s3api list-object-versions --bucket "$BUCKET" --prefix "$KEY" \
            --query '[length(Versions || `[]`), length(DeleteMarkers || `[]`)]' --output text 2> >(mask >&2))"
  sha="$(sha256sum "$st" | cut -d' ' -f1)"
  printf 'PRE_SERIAL=%s\nPRE_LINEAGE=%s\nPRE_COUNT=%s\nPRE_SHA256=%s\nPRE_TIME=%s\n' \
    "$serial" "$lineage" "$count" "$sha" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$ARCHIVE/preflight.env"
  echo "local state: serial=$serial lineage=$lineage resources=$count terraform_version=$tfv"
  jq -r '.resources[] | "  \(.type).\(.name)"' "$st"
  echo "sha256 $sha, copied byte for byte to the archive"
  echo "s3 key: 404 (absent); versions and delete markers under it: $hist"
)
```

Expect:
- the five addresses: `aws_iam_role.wazuh_ec2`, `aws_iam_instance_profile.wazuh_ec2`,
  `aws_iam_role_policy_attachment.wazuh_ssm`, `aws_iam_role_policy.wazuh_ecr_pull`, and
  `aws_iam_role_policy.wazuh_s3_config_read`
- serial 6, as recorded on 2026-11-22, unless a later run changed it. Record what you see.
- a `terraform_version` no newer than `1.17.2`
- `0 0` versions and delete markers on a first attempt

#### Step 2 — Migrate

The block re-checks the branch, the account, and that the local state is still the one step 1
recorded. Its last command is the migration, which waits for your answer.

```bash
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  test "$(git branch --show-current)" = "$BRANCH"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  . "$ARCHIVE/preflight.env"
  [ "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256" ] \
    || { echo "STOP: the local state changed after step 1. Run 6e, then start again at step 1." >&2; exit 1; }
  date -u +%Y-%m-%dT%H:%M:%SZ   # record as the migration time
  terraform -chdir="$R" init -migrate-state -input=true \
    -backend-config="$BOOT/backend.lab.hcl" \
    -backend-config="key=$KEY"
)
```

Expect, in order:
1. `Initializing the backend...`
2. The prompt, with `Pre-existing state was found while migrating the previous "local"
   backend to the newly configured "s3" backend. No existing state was found in the newly
   configured "s3" backend.` **Type `yes`.** Any other text: see
   [Reading the `-migrate-state` prompt](#per-root-procedure).
3. `Successfully configured the backend "s3"! Terraform will automatically use this backend
   unless the backend configuration changes.`
4. `hashicorp/aws v6.57.1` from the lock file, then `Terraform has been successfully
   initialized!`. Any other provider version is a stop at step 3.

- **If the block stops before the prompt,** nothing changed. Fix the cause and run step 2
  again.
- **If it stops after you typed `yes`,** run step 4a. If 4a passes, continue with step 3. If
  not, go to step 6.
- This block's output isn't masked, because a pipe would hide the prompt. Copy only the lines
  above into the record.

#### Step 3 — Lock check

```bash
( set -euo pipefail
  lockcheck "$R"
)
```

It must print `new hashes in terraform/wazuh-runtime-identity: 0` and
`lockcheck PASS: terraform/wazuh-runtime-identity`. On any `lockcheck FAIL` line, **stop**:
don't plan or apply, don't commit the lock file, record the output, and roll back (step 6).

#### Step 4 — Verify

**4a. The S3 state holds the local state's content.** The block checks that the root's
backend setting in `.terraform/` names the Lab bucket and the key. It reads the S3 object into
memory, never to disk, and checks it against the pre-migration copy:
- `{resources, outputs}`, normalized with `jq -S`, byte-identical to the pre-migration
  copy's
- the same resource count
- SSE-S3 (`AES256`) on the object

Lineage and serial are not compared: Terraform 1.17.2 starts a new lineage at serial 1 on a
local→S3 migration (observed 2026-12-17). The block prints both and records them, with the
object's version ID and the time, in `$ARCHIVE/postmigration.env` for step 6d. It writes that
file only when every check passes.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=lab-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  IFS=$'\t' read -r btype bbucket bkey < <(jq -r '[.backend.type, .backend.config.bucket, .backend.config.key] | @tsv' "$R/.terraform/terraform.tfstate")
  echo "backend: $btype $(mask <<<"$bbucket") $bkey"
  [ "$btype" = s3 ]
  [ "$bbucket" = "$BUCKET" ]
  [ "$bkey" = "$KEY" ]
  read -r vid sse size < <(aws s3api head-object --bucket "$BUCKET" --key "$KEY" \
    --query '[VersionId, ServerSideEncryption, ContentLength]' --output text 2> >(mask >&2))
  echo "object: version $vid, $sse, $size bytes"
  [ "$sse" = AES256 ]
  obj="$(aws s3 cp "s3://$BUCKET/$KEY" - 2> >(mask >&2))"
  IFS=$'\t' read -r serial lineage count < <(jq -r '[.serial, .lineage, (.resources | length)] | @tsv' <<<"$obj")
  echo "s3:         serial=$serial lineage=$lineage resources=$count"
  echo "pre-flight: serial=$PRE_SERIAL lineage=$PRE_LINEAGE resources=$PRE_COUNT"
  [ "$count" -eq "$PRE_COUNT" ] || { echo "STOP: $count resources in S3, $PRE_COUNT before" >&2; exit 1; }
  pre="$(jq -S '{resources, outputs}' "$ARCHIVE/terraform.tfstate.pre-migration")"
  post="$(jq -S '{resources, outputs}' <<<"$obj")"
  [ "$pre" = "$post" ] || { echo "STOP: resources or outputs differ from the pre-migration copy" >&2; exit 1; }
  echo "resources and outputs: identical (jq -S), sha256 $(printf '%s\n' "$post" | sha256sum | cut -c1-16)…"
  printf 'POST_LINEAGE=%s\nPOST_SERIAL=%s\nPOST_VERSION_ID=%s\nPOST_TIME=%s\n' \
    "$lineage" "$serial" "$vid" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$ARCHIVE/postmigration.env"
  echo "recorded in postmigration.env: lineage $lineage, serial $serial, version $vid"
  echo "4a PASS"
)
```

Expect `serial=1` and a lineage different from the pre-flight one, `AES256`,
`resources and outputs: identical`, and `4a PASS`. Run 4a again if needed: it rewrites
`postmigration.env` only when the checks pass again.

**4b. Plan.** `-detailed-exitcode` returns 0 for no changes, 2 for changes, and 1 for an
error. The full output goes to the archive, because it contains account IDs. The block prints
only the summary lines, masked, and stops unless the exit code is 0.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=lab-admin
  export TF_VAR_expected_account_id="$CLOUDGUARD_LAB_ACCOUNT_ID"
  export TF_VAR_security_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"
  rc=0
  terraform -chdir="$R" plan -input=false -no-color -detailed-exitcode > "$ARCHIVE/plan-after-migration.txt" 2>&1 || rc=$?
  grep -E '^(No changes\.|Plan: |Error: |Warning: )|^  # ' "$ARCHIVE/plan-after-migration.txt" | mask || true
  echo "plan exit code: $rc (0 = no changes)"
  [ "$rc" -eq 0 ]
)
```

Expect `No changes. Your infrastructure matches the configuration.` and
`plan exit code: 0`. That's the success check for this root.

**If 4a or 4b fails,** don't apply anything. Record the masked output and go to step 6. A plan
with changes usually means drift in AWS that predates the migration. 6c runs the same plan on
the restored local state, which shows whether the changes are there too.

#### Step 5 — Retain the local state

Only after step 4 passes. The block moves the migration's local leftovers into
`$ARCHIVE/after-migration/`, outside the repository, and never deletes them. It writes
`$ARCHIVE/SHA256SUMS` for every retained state file. Then it lists the state from S3 and
stops unless it has the pre-flight resource count: the root no longer needs the local files.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=lab-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  dest="$ARCHIVE/after-migration"
  mkdir "$dest"; chmod 700 "$dest"
  for f in terraform.tfstate terraform.tfstate.backup; do
    if [ -e "$R/$f" ]; then
      mv -n "$R/$f" "$dest/$f"; test ! -e "$R/$f"; chmod 600 "$dest/$f"
      echo "moved $f: $(wc -c < "$dest/$f") bytes"
    else
      echo "$f: not present"
    fi
  done
  if [ -s "$dest/terraform.tfstate.backup" ]; then
    echo "backup: $(jq -r '"serial=\(.serial) lineage=\(.lineage) resources=\(.resources | length)"' "$dest/terraform.tfstate.backup")"
  fi
  ( cd "$ARCHIVE" && find . -type f -name 'terraform.tfstate*' | sort | xargs -r sha256sum > SHA256SUMS && cat SHA256SUMS )
  n="$(terraform -chdir="$R" state list | wc -l)"
  echo "state list from S3: $n resources (expect $PRE_COUNT)"
  [ "$n" -eq "$PRE_COUNT" ]
)
```

Expect `terraform.tfstate` at 0 bytes. Its SHA-256 is `e3b0c442…7852b855`, the hash of an
empty file. Expect `terraform.tfstate.backup` to hold the pre-migration state: the pre-flight
serial, lineage and count. The pre-migration copy's line in `SHA256SUMS` must show the
pre-flight SHA-256.

Keep `$ARCHIVE`, mode 700, and include it in the next encrypted off-machine backup. Deleting
it is a separate, recorded decision.

#### Step 6 — Rollback (only if step 3 or 4 fails)

This puts the root back on local state, restored from the byte-exact pre-flight copy, with a
plan that shows no changes. It removes the S3 object only if this run created it.
- Don't run step 5 first, and don't apply anything.
- If the migration PR has already merged, the code side is a reviewed revert, not
  `git switch main`. See the root README's rollback: the retained copy is valid only until
  the first apply on S3.

**6a. Code and local state.** The checkout moves to `main`, whose root has no `backend.tf`.
The migration's local leftovers move into `$ARCHIVE/rollback-<time>/`. The pre-flight copy
becomes `terraform.tfstate` again, checked by SHA-256. The block also restores the committed
lock file, which matters only if step 3 failed.

```bash
( set -euo pipefail
  umask 077
  . "$ARCHIVE/preflight.env"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  git restore --source=HEAD -- "$R/.terraform.lock.hcl"
  git switch main
  test ! -e "$R/backend.tf"
  rb="$ARCHIVE/rollback-$(date -u +%Y%m%dT%H%M%SZ)"
  mkdir "$rb"; chmod 700 "$rb"
  for f in terraform.tfstate terraform.tfstate.backup; do
    if [ -e "$R/$f" ]; then
      mv -n "$R/$f" "$rb/$f"; test ! -e "$R/$f"; chmod 600 "$rb/$f"
      echo "moved $f to the archive: $(wc -c < "$rb/$f") bytes"
    fi
  done
  cp "$ARCHIVE/terraform.tfstate.pre-migration" "$R/terraform.tfstate"
  test "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256"
  echo "restored terraform.tfstate: serial=$PRE_SERIAL lineage=$PRE_LINEAGE resources=$PRE_COUNT, SHA-256 matches"
)
```

**6b. Unset the S3 backend.** Its last command waits for your answer.

```bash
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  test "$(git branch --show-current)" = main
  test ! -e "$R/backend.tf"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  terraform -chdir="$R" init -migrate-state -input=true
)
```

Expect `Terraform has detected you're unconfiguring your previously set "s3" backend.`, then
`Successfully unset the backend "s3". Terraform will now operate locally.`
- If the S3 object exists, expect a question. Its lineage differs from the restored copy's
  (see 4a), so Terraform doesn't treat the two as the same state, even with identical
  content. The text says `An existing non-empty state already exists in the new backend`,
  and the question means "overwrite the restored local copy?". **Type `no`.** That keeps the
  restored copy.
- There's no question if no S3 object exists.
- If it says `No existing state was found in the newly configured "local" backend`, 6a didn't
  restore the copy. Press Ctrl-C and repeat 6a.
- If it fails because the S3 state can't be read, for example after a bucket-policy lockout
  (D-026 lockout recovery), the restored local state is still intact. Move the backend
  setting (not state) aside with
  `mv -n "$R/.terraform/terraform.tfstate" "$ARCHIVE/dot-terraform-backend.json"`, then run
  `terraform -chdir="$R" init -input=false` and continue with 6c.

**6c. Verify the rollback.** A plan on `main`'s code against the restored local state. The
block also checks that `init` didn't rewrite the restored file.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=lab-admin
  export TF_VAR_security_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  test "$(git branch --show-current)" = main
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  test "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256"
  rc=0
  terraform -chdir="$R" plan -input=false -no-color -detailed-exitcode > "$ARCHIVE/plan-after-rollback.txt" 2>&1 || rc=$?
  grep -E '^(No changes\.|Plan: |Error: |Warning: )|^  # ' "$ARCHIVE/plan-after-rollback.txt" | mask || true
  echo "plan exit code: $rc (0 = no changes)"
  [ "$rc" -eq 0 ]
)
```

If 6c shows the same changes as 4b, they are drift in AWS from before this PR. The rollback is
still complete. Record the drift. Fixing it is a separate, authorized task.

**6d. Remove the S3 object, only if this run created it.** Run it after 6c. The block deletes
nothing unless all of these hold:
- step 1 saw `404` for the key. `preflight.env` only exists if it did.
- an object exists at the key now
- it is this run's object:
  - if 4a passed, its lineage equals `POST_LINEAGE` in `$ARCHIVE/postmigration.env`. The
    lineage can't be compared with the pre-flight one, because the migration starts a new
    lineage (see 4a).
  - if `postmigration.env` doesn't exist (the run failed before 4a passed), its
    `{resources, outputs}` are identical (`jq -S`) to the pre-migration copy's, with the
    pre-flight resource count

In any other case the block stops and deletes nothing. The delete adds a delete marker.
Versioning keeps the migrated version as a noncurrent version: 90 days, and the newest 10 are
always kept (D-026).

```bash
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  if ! out="$(aws s3api head-object --bucket "$BUCKET" --key "$KEY" 2>&1)"; then
    [[ "$out" == *"(404)"* ]] || { echo "STOP: head-object: $(mask <<<"$out")" >&2; exit 1; }
    echo "no S3 object at $KEY: nothing to remove"; exit 0
  fi
  obj="$(aws s3 cp "s3://$BUCKET/$KEY" - 2> >(mask >&2))"
  lineage="$(jq -r .lineage <<<"$obj")"
  if [ -e "$ARCHIVE/postmigration.env" ]; then
    . "$ARCHIVE/postmigration.env"
    [ "$lineage" = "$POST_LINEAGE" ] \
      || { echo "STOP: S3 lineage $lineage isn't the one 4a recorded ($POST_LINEAGE). Don't delete it." >&2; exit 1; }
    echo "this run's object: lineage $lineage matches postmigration.env"
  else
    pre="$(jq -S '{resources, outputs}' "$ARCHIVE/terraform.tfstate.pre-migration")"
    post="$(jq -S '{resources, outputs}' <<<"$obj")"
    count="$(jq '.resources | length' <<<"$obj")"
    [ "$count" -eq "$PRE_COUNT" ] && [ "$pre" = "$post" ] \
      || { echo "STOP: no postmigration.env, and the S3 object's content isn't the pre-migration state. Don't delete it." >&2; exit 1; }
    echo "this run's object: no postmigration.env; resources and outputs identical to the pre-migration copy"
  fi
  aws s3api delete-object --bucket "$BUCKET" --key "$KEY" --query '[DeleteMarker, VersionId]' --output text 2> >(mask >&2)
  echo "current objects under ${KEY%/*}/: $(aws s3api list-objects-v2 --bucket "$BUCKET" --prefix "${KEY%/*}/" \
    --query 'Contents[].Key' --output text 2> >(mask >&2))"
)
```

Expect a `this run's object: …` line, then `True` with the delete marker's version ID, then
`current objects under wazuh-runtime-identity/: None`. A remaining
`wazuh-runtime-identity/terraform.tfstate.tflock` is a lock left by an interrupted run. Once
`pgrep -ax terraform` prints nothing, delete it with the same `delete-object` command and
that key.

**6e. Close the attempt.** This renames the archive so that a later attempt starts with a
fresh pre-flight. Nothing is deleted.

```bash
mv -n "$ARCHIVE" "$ARCHIVE.rolled-back-$(date -u +%Y%m%dT%H%M%SZ)" && ls -d "$ARCHIVE".rolled-back-*
```

Record the rollback in [CURRENT_STATE.md](CURRENT_STATE.md): the failed step and its masked
output, 6b's prompt and answer, 6c's result, and 6d's delete marker. Don't merge the PR.

#### Step 7 — Record and merge

Only after step 4 passed and step 5 ran:
1. Record in [CURRENT_STATE.md](CURRENT_STATE.md), masked: the authorization and backup
   dates; step 1's serial, lineage, count, SHA-256 and `404`; step 2's time and prompt;
   `lockcheck PASS`; 4a's lines, with the new lineage, serial and version ID; 4b's
   `No changes.` and exit code 0;
   step 5's moved files, sizes and `SHA256SUMS`; and which profile ran each step.
2. Update the documents that still call this root's state local:
   - CURRENT_STATE: the state table and the identity entry under "Components in code"
   - [ARCHITECTURE.md](ARCHITECTURE.md): the "Remote state backend" row in section 1.1, and
     section 2.5
   - this section's status and the root README's status
   - D-026's consequences: root 1 migrated, with the date
3. Commit on `feat/2a3-migrate-wazuh-runtime-identity`, push, and open the PR. Merge when all
   eight CI checks pass. **Merge only after step 4 passed.**
4. After the merge, `git switch main && git pull`. This checkout stays on the S3 backend.
   Another checkout runs the init in the
   [root README](../terraform/wazuh-runtime-identity/README.md).

### Root 2 — `terraform/wazuh-project` (Lab)

The rules are [root 1's](#root-1--terraformwazuh-runtime-identity-lab):
- bash (WSL) from the repository root, one block at a time, and no top-level `set -e`
- each check or change in a `( ... )` subshell with `set -euo pipefail`
- STS first in every block that calls AWS, and account IDs masked to their last 4 digits

**Run the next block only if the previous one ended without an error.** Keep this section
open from the PR while you run it. The rollback switches the checkout to `main`.

This root's state is empty, which changes five things compared with root 1:
- **Two files to keep.** The root holds `terraform.tfstate`: serial 28, 0 resources and 0
  outputs since the 2026-12-03 teardown. It also holds `terraform.tfstate.backup`, the
  pre-teardown state. Step 1 copies both byte for byte into the archive before anything else,
  and 6a restores both.
- **Terraform is expected to copy nothing.** When Terraform first configures a backend, it
  skips a local state that has no resources and no outputs. So: no prompt, no S3 object, and
  the local files stay as they are. The 2026-12-21 run confirmed it (`POST_OBJECT=absent`).
  If it copies the state anyway, it writes an empty S3
  object, empties `terraform.tfstate` and overwrites `.backup`, as in root 1. Steps 2 to 6
  accept either outcome. 4a records which one happened: `POST_OBJECT=absent` or
  `POST_OBJECT=present` in `postmigration.env`.
- **No plan.** On an empty state, `terraform plan` proposes the whole runtime (13 to add)
  and needs the four runtime inputs. "No changes." can't happen. The success check (4b) is
  instead: Terraform reads an empty state through the S3 backend, `validate` passes, and
  `lockcheck` passes. The rollback's check (6c) is the same on local state.
- **No object, no `state list`.** With no state object, `terraform state list` exits 1 with
  `No state file was found!` instead of printing nothing. The `emptystate` helper (0b) uses
  `terraform show -json`. That exits 0, and its output has no `values` for a missing or empty
  state. 4b runs `state list` as well when an object exists.
- **The key's own history.** The `keyhist` helper (0b) counts the versions and delete markers
  of exactly `$KEY`. The lock object `$KEY.tflock` shares the prefix and isn't counted. With
  no object, an unchanged history is the evidence that Terraform wrote nothing.

The recovery drill isn't part of this procedure. It is a separately authorized follow-up.

#### Root 2 step 0 — Environment and branch

**0a. Environment.** Root 1's 0a with this root's values. No subshell: later blocks need
them. In a new shell, run 0a and 0b again. The block clears `TF_VAR_*`, `TF_WORKSPACE`,
`TF_DATA_DIR`, `TF_CLI_ARGS*` and any AWS profile or credential, then loads `.env.local`.
This root needs no `TF_VAR_*`, because nothing here plans. Its first line, `set +H`, turns
off bash history expansion: with it on, any `!` in a pasted block can make bash silently drop
the block's first lines, `set -euo pipefail` included. In the 2026-12-21 run, the `!` in
4b's `No state file was found!` did that and printed a false `4b PASS`.

```bash
set +H   # turn off history expansion (see above)
for v in $(compgen -v TF_VAR_) $(compgen -v TF_CLI_ARGS); do unset "$v"; done
unset TF_WORKSPACE TF_DATA_DIR AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
set -a; . ./.env.local; set +a
BRANCH=feat/2a3-migrate-wazuh-project
R=terraform/wazuh-project
KEY=wazuh-project/terraform.tfstate
BOOT="$PWD/terraform/bootstrap/state-backend"   # holds the Git-ignored backend.<account>.hcl files
BUCKET="cloudguard-tfstate-${CLOUDGUARD_LAB_ACCOUNT_ID}"
ARCHIVE="$HOME/cloudguard-state-archive/wazuh-project"
echo "lab …${CLOUDGUARD_LAB_ACCOUNT_ID: -4}  key $KEY  archive \$HOME/cloudguard-state-archive/wazuh-project"
```

**0b. Helpers.** `mask` and `lockcheck` are root 1's, unchanged. Two are new:
- `keyhist` prints `<versions> <delete markers>` for exactly `$KEY`.
- `emptystate <root>` passes when the state that Terraform reads for the root, through its
  configured backend, has no resources and no outputs. A missing state object counts as
  empty. It doesn't configure the AWS provider, and it needs no inputs.

```bash
mask() { sed -E 's/[0-9]{8}([0-9]{4})/…\1/g'; }

lockcheck() {
  local lock="$1/.terraform.lock.hcl" new n fail=0
  new="$(comm -23 \
        <(grep -ohE '"(h1|zh):[^"]+"' "$lock" | sort -u) \
        <(for r in packer-build wazuh-artifacts wazuh-runtime-identity wazuh-project; do
            git show "HEAD:terraform/$r/.terraform.lock.hcl"; done | grep -oE '"(h1|zh):[^"]+"' | sort -u))"
  n="$(printf '%s' "$new" | grep -c . || true)"
  echo "new hashes in $1: $n"
  if [ "$n" -ne 0 ]; then
    echo "lockcheck FAIL: new hashes: $n hash(es) in $lock are not in the Phase 1 reference set (HEAD):"
    printf '%s\n' "$new" | sed 's/^/  /'
    fail=1
  fi
  if ! git diff --quiet -- "$lock"; then
    echo "lockcheck FAIL: lock file differs from the committed copy: see git diff -- $lock"
    fail=1
  fi
  [ "$fail" -eq 0 ] && echo "lockcheck PASS: $1"
}

keyhist() {
  aws s3api list-object-versions --bucket "$BUCKET" --prefix "$KEY" \
    --query "[length(Versions[?Key=='$KEY'] || \`[]\`), length(DeleteMarkers[?Key=='$KEY'] || \`[]\`)]" \
    --output text 2> >(mask >&2)
}

emptystate() {
  local js
  js="$(terraform -chdir="$1" show -json -no-color 2> >(mask >&2))" \
    || { echo "STOP: terraform show failed in $1" >&2; return 1; }
  jq -e 'has("values") | not' <<<"$js" >/dev/null \
    || { echo "STOP: the state Terraform reads for $1 isn't empty" >&2; return 1; }
  echo "terraform show -json: no resources and no outputs in $1"
}
```

**0c. Checks (no AWS call).** Root 1's 0c, unchanged. **Run from the PR branch, not
`main`.** The block stops unless:
- the checkout is on `$BRANCH`, with no uncommitted change in the root and its `backend.tf`
  present
- Terraform is `1.17.2` (`/.terraform-version`, HashiCorp's release binary, never a snap),
  and `jq` and `sha256sum` are installed
- the root's selected workspace is `default`
- `backend.lab.hcl` is Git-ignored and names the Lab bucket, `us-east-2`,
  `use_lockfile = true`, and `encrypt = true`

```bash
( set -euo pipefail
  b="$(git branch --show-current)"
  [ "$b" = "$BRANCH" ] || { echo "STOP: on branch '$b'. Run from $BRANCH, not main." >&2; exit 1; }
  [ -z "$(git status --porcelain -- "$R")" ] || { echo "STOP: uncommitted changes in $R" >&2; exit 1; }
  test -f "$R/backend.tf"
  command -v jq >/dev/null; command -v sha256sum >/dev/null
  test "$(terraform version -json | jq -r .terraform_version)" = "$(cat .terraform-version)"
  test "$(terraform -chdir="$R" workspace show)" = default
  git check-ignore -q "$BOOT/backend.lab.hcl"
  grep -qxE "bucket[[:space:]]*=[[:space:]]*\"$BUCKET\"" "$BOOT/backend.lab.hcl"
  grep -qxE 'region[[:space:]]*=[[:space:]]*"us-east-2"' "$BOOT/backend.lab.hcl"
  grep -qxE 'use_lockfile[[:space:]]*=[[:space:]]*true' "$BOOT/backend.lab.hcl"
  grep -qxE 'encrypt[[:space:]]*=[[:space:]]*true' "$BOOT/backend.lab.hcl"
  echo "OK: $b at $(git rev-parse --short HEAD), Terraform $(cat .terraform-version), workspace default, backend.lab.hcl for cloudguard-tfstate-…${CLOUDGUARD_LAB_ACCOUNT_ID: -4}"
)
```

#### Root 2 step 1 — Pre-flight

**Before this step:** the fresh encrypted off-machine backup (the
[prerequisite](#per-root-procedure)), which includes `~/cloudguard-state-archive` and so
root 1's archive, `$HOME/cloudguard-state-archive/wazuh-runtime-identity`.

The block:
- stops if a `terraform` process is running, if the root has a workspace directory, if
  `$ARCHIVE` holds an earlier attempt (see
  [6e](#root-2-step-6--rollback-only-if-step-3-or-4-fails)), or if the root's
  `terraform.tfstate*` files aren't exactly `terraform.tfstate` and
  `terraform.tfstate.backup`
- **first** copies both files byte for byte to `$ARCHIVE/<file>.pre-migration`, mode 600 in
  a mode 700 directory, and compares each copy with `cmp`. These copies are the rollback
  source. If Terraform overwrites `.backup`, its copy is the only one left of the 2026-12-03
  file.
- reads both copies with `jq`. It stops unless `terraform.tfstate` has 0 resources **and** 0
  outputs. With any output, Terraform would migrate it as a non-empty state, which this
  procedure doesn't cover.
- requires `404` from `head-object` on the S3 key, and records the key's history (`keyhist`)
- records serial, lineage, counts and SHA-256 of both files in `$ARCHIVE/preflight.env`, for
  steps 2 to 6

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=lab-admin
  test "$(git branch --show-current)" = "$BRANCH"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  test ! -e "$R/terraform.tfstate.d"
  [ ! -e "$ARCHIVE/preflight.env" ] || { echo "STOP: the archive holds an earlier attempt. See step 6e." >&2; exit 1; }
  found="$(cd "$R" && ls -1d terraform.tfstate* 2>/dev/null | tr '\n' ' ' || true)"
  [ "$found" = "terraform.tfstate terraform.tfstate.backup " ] \
    || { echo "STOP: expected terraform.tfstate and terraform.tfstate.backup in $R, found: ${found:-none}" >&2; exit 1; }
  mkdir -p "$ARCHIVE"; chmod 700 "$HOME/cloudguard-state-archive" "$ARCHIVE"
  for f in terraform.tfstate terraform.tfstate.backup; do
    cp "$R/$f" "$ARCHIVE/$f.pre-migration"; chmod 600 "$ARCHIVE/$f.pre-migration"
    cmp "$R/$f" "$ARCHIVE/$f.pre-migration"
  done
  st="$ARCHIVE/terraform.tfstate.pre-migration"; bk="$ARCHIVE/terraform.tfstate.backup.pre-migration"
  IFS=$'\t' read -r serial lineage count outs tfv < <(jq -r \
    '[.serial, .lineage, (.resources | length), (.outputs | length), .terraform_version] | @tsv' "$st")
  IFS=$'\t' read -r bserial blineage bcount binst bouts < <(jq -r \
    '[.serial, .lineage, (.resources | length), ([.resources[].instances[]] | length), (.outputs | length)] | @tsv' "$bk")
  [ "$count" -eq 0 ] || { echo "STOP: $count resources in the local state, expected 0" >&2; exit 1; }
  [ "$outs" -eq 0 ] || { echo "STOP: $outs outputs in the local state, expected 0" >&2; exit 1; }
  if out="$(aws s3api head-object --bucket "$BUCKET" --key "$KEY" 2>&1)"; then
    echo "STOP: the S3 key already exists" >&2; exit 1
  fi
  [[ "$out" == *"(404)"* ]] || { echo "STOP: head-object: $(mask <<<"$out")" >&2; exit 1; }
  hist="$(keyhist)"; read -r nv nd <<<"$hist"
  sha="$(sha256sum "$st" | cut -d' ' -f1)"; bsha="$(sha256sum "$bk" | cut -d' ' -f1)"
  printf '%s=%s\n' PRE_SERIAL "$serial" PRE_LINEAGE "$lineage" PRE_COUNT "$count" PRE_OUTPUTS "$outs" \
    PRE_SHA256 "$sha" PRE_BACKUP_SERIAL "$bserial" PRE_BACKUP_LINEAGE "$blineage" \
    PRE_BACKUP_INSTANCES "$binst" PRE_BACKUP_SHA256 "$bsha" PRE_VERSIONS "$nv" PRE_MARKERS "$nd" \
    PRE_TIME "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$ARCHIVE/preflight.env"
  echo "terraform.tfstate:        serial=$serial lineage=$lineage resources=$count outputs=$outs terraform_version=$tfv"
  echo "terraform.tfstate.backup: serial=$bserial lineage=$blineage resources=$bcount instances=$binst outputs=$bouts"
  jq -r '.resources[] | "  \(.type).\(.name) (\(.instances | length))"' "$bk"
  echo "sha256 $sha (terraform.tfstate) and $bsha (.backup), both copied byte for byte to the archive"
  echo "s3 key: 404 (absent); its versions and delete markers: $nv $nd"
)
```

Expect:
- `terraform.tfstate`: serial 28, lineage `80e6fa78-…`, `resources=0 outputs=0`, and a
  `terraform_version` no newer than `1.17.2`. It was 319 bytes on 2026-12-21.
- `terraform.tfstate.backup`: the pre-teardown state. Expect the same lineage, a serial below
  28, 9 resources with 13 instances, and 3 outputs. The list shows the nine addresses, with
  `aws_vpc_endpoint.interface_endpoints (5)`. It was 43515 bytes on 2026-12-21. Record what
  you see. Only the main file's counts can stop the block.
- `0 0` versions and delete markers on a first attempt

#### Root 2 step 2 — Migrate

The block re-checks the branch, the account, and that both local files are still the ones
step 1 recorded. Its last command is the migration, which waits for your answer if it asks.

```bash
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  test "$(git branch --show-current)" = "$BRANCH"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  . "$ARCHIVE/preflight.env"
  [ "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256" ] \
    && [ "$(sha256sum "$R/terraform.tfstate.backup" | cut -d' ' -f1)" = "$PRE_BACKUP_SHA256" ] \
    || { echo "STOP: a local state file changed after step 1. Run 6e, then start again at step 1." >&2; exit 1; }
  date -u +%Y-%m-%dT%H:%M:%SZ   # record as the migration time
  terraform -chdir="$R" init -migrate-state -input=true \
    -backend-config="$BOOT/backend.lab.hcl" \
    -backend-config="key=$KEY"
)
```

Expect, in order:
1. `Initializing the backend...`
2. **Expected: no prompt.** Terraform skips the empty local state.
   - If a prompt appears anyway with `Pre-existing state was found while migrating the
     previous "local" backend to the newly configured "s3" backend. No existing state was
     found in the newly configured "s3" backend.`, **type `yes`**. It copies the empty state,
     and 4a checks that object.
   - Any other text: press Ctrl-C (see
     [Reading the `-migrate-state` prompt](#per-root-procedure)).
3. `Successfully configured the backend "s3"! Terraform will automatically use this backend
   unless the backend configuration changes.`
4. `hashicorp/aws v6.57.1` from the lock file, then `Terraform has been successfully
   initialized!`. Any other provider version is a stop at step 3.

- **If the block stops before the backend line,** nothing changed. Fix the cause and run
  step 2 again.
- **If it stops after it,** run step 4a. If 4a passes, continue with step 3. If not, go to
  step 6.
- This block's output isn't masked, because a pipe would hide a prompt. Copy only the lines
  above into the record, and record whether a prompt appeared.

#### Root 2 step 3 — Lock check

```bash
( set -euo pipefail
  lockcheck "$R"
)
```

It must print `new hashes in terraform/wazuh-project: 0` and
`lockcheck PASS: terraform/wazuh-project`. On any `lockcheck FAIL` line, **stop**: don't plan
or apply, don't commit the lock file, record the output, and roll back (step 6).

#### Root 2 step 4 — Verify

**4a. Where the state is now.** As root 1's 4a, the block checks that the root's backend
setting in `.terraform/` names the Lab bucket and the key. Then it takes one of two branches:
- **No object (`404`), the expected case.** It passes only if the key's history is the same
  as at step 1 and both local files still have their step 1 SHA-256. Together they show that
  Terraform wrote nothing to S3 and changed nothing locally. It writes `POST_OBJECT=absent`.
- **An object.** Root 1's corrected check: `{resources, outputs}` normalized with `jq -S`
  and byte-identical to the pre-migration copy's, the same resource count (0), and SSE-S3
  (`AES256`). It reads the object into memory, never to disk. It writes
  `POST_OBJECT=present` with the new lineage, serial and version ID. Lineage and serial are
  not compared with the pre-flight ones, because Terraform starts a new lineage at serial 1.

It writes `$ARCHIVE/postmigration.env` only when every check passes. Step 6d reads it.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=lab-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  IFS=$'\t' read -r btype bbucket bkey < <(jq -r '[.backend.type, .backend.config.bucket, .backend.config.key] | @tsv' "$R/.terraform/terraform.tfstate")
  echo "backend: $btype $(mask <<<"$bbucket") $bkey"
  [ "$btype" = s3 ]
  [ "$bbucket" = "$BUCKET" ]
  [ "$bkey" = "$KEY" ]
  hist="$(keyhist)"; read -r nv nd <<<"$hist"
  echo "versions and delete markers of the key: $nv $nd (step 1: $PRE_VERSIONS $PRE_MARKERS)"
  now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  if ! out="$(aws s3api head-object --bucket "$BUCKET" --key "$KEY" 2>&1)"; then
    [[ "$out" == *"(404)"* ]] || { echo "STOP: head-object: $(mask <<<"$out")" >&2; exit 1; }
    [ "$nv" -eq "$PRE_VERSIONS" ] && [ "$nd" -eq "$PRE_MARKERS" ] \
      || { echo "STOP: no object, but the key's history changed after step 1" >&2; exit 1; }
    [ "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256" ] \
      || { echo "STOP: no S3 object, but the local terraform.tfstate changed" >&2; exit 1; }
    [ "$(sha256sum "$R/terraform.tfstate.backup" | cut -d' ' -f1)" = "$PRE_BACKUP_SHA256" ] \
      || { echo "STOP: no S3 object, but the local terraform.tfstate.backup changed" >&2; exit 1; }
    echo "s3 key: 404 and no new version. Terraform copied nothing; both local files are unchanged."
    printf 'POST_OBJECT=absent\nPOST_TIME=%s\n' "$now" > "$ARCHIVE/postmigration.env"
  else
    read -r vid sse size < <(aws s3api head-object --bucket "$BUCKET" --key "$KEY" \
      --query '[VersionId, ServerSideEncryption, ContentLength]' --output text 2> >(mask >&2))
    echo "object: version $vid, $sse, $size bytes"
    [ "$sse" = AES256 ]
    obj="$(aws s3 cp "s3://$BUCKET/$KEY" - 2> >(mask >&2))"
    IFS=$'\t' read -r serial lineage count < <(jq -r '[.serial, .lineage, (.resources | length)] | @tsv' <<<"$obj")
    echo "s3:         serial=$serial lineage=$lineage resources=$count"
    echo "pre-flight: serial=$PRE_SERIAL lineage=$PRE_LINEAGE resources=$PRE_COUNT"
    [ "$count" -eq "$PRE_COUNT" ] || { echo "STOP: $count resources in S3, $PRE_COUNT before" >&2; exit 1; }
    pre="$(jq -S '{resources, outputs}' "$ARCHIVE/terraform.tfstate.pre-migration")"
    post="$(jq -S '{resources, outputs}' <<<"$obj")"
    [ "$pre" = "$post" ] || { echo "STOP: resources or outputs differ from the pre-migration copy" >&2; exit 1; }
    echo "resources and outputs: identical (jq -S), sha256 $(printf '%s\n' "$post" | sha256sum | cut -c1-16)…"
    printf 'POST_OBJECT=present\nPOST_LINEAGE=%s\nPOST_SERIAL=%s\nPOST_VERSION_ID=%s\nPOST_TIME=%s\n' \
      "$lineage" "$serial" "$vid" "$now" > "$ARCHIVE/postmigration.env"
  fi
  echo "recorded in postmigration.env: $(tr '\n' ' ' < "$ARCHIVE/postmigration.env")"
  echo "4a PASS"
)
```

Expect `backend: s3 cloudguard-tfstate-…NNNN wazuh-project/terraform.tfstate`, then most
likely `0 0` versions and delete markers, `s3 key: 404 and no new version`,
`POST_OBJECT=absent`, and `4a PASS`. If Terraform did copy the state: one version,
`AES256`, `serial=1` with a new lineage, `resources=0`, `resources and outputs: identical`,
`POST_OBJECT=present`, and `4a PASS`. Run 4a again if needed: it rewrites
`postmigration.env` only when the checks pass again.

**4b. The success check for an empty state.** Root 1's success check, `terraform plan`
showing "No changes.", doesn't apply here:
- On an empty state, a plan proposes the whole runtime: 13 to add, exit code 2 with
  `-detailed-exitcode`. "No changes." can't happen, so a plan proves nothing about the
  migration.
- A plan also needs the four runtime inputs, two of them from the Security root, and it
  configures the provider.

There's no plan in this procedure. The account guard first acts at the next deploy's plan
([section 5a](#5a-prepare-and-review-the-lab-plan)). Instead, the block checks three things:
- `emptystate`: through the S3 backend, Terraform reads a state with no resources and no
  outputs. With an object (`POST_OBJECT=present`), `terraform state list` must also print
  nothing. With no object, `state list` would exit 1 with `No state file was found!`, so the
  block doesn't run it.
- `terraform validate` passes.
- `lockcheck` passes.

```bash
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  . "$ARCHIVE/postmigration.env"
  emptystate "$R"
  if [ "$POST_OBJECT" = present ]; then
    out="$(terraform -chdir="$R" state list 2> >(mask >&2))"
    [ -z "$out" ] || { echo "STOP: state list from S3 isn't empty:" >&2; mask <<<"$out" >&2; exit 1; }
    echo "state list from S3: prints nothing"
  else
    echo "state list: not run (no object; it would exit 1 with \"No state file was found!\")"
  fi
  terraform -chdir="$R" validate -no-color
  lockcheck "$R"
  echo "4b PASS"
)
```

Expect `terraform show -json: no resources and no outputs in terraform/wazuh-project`, the
`state list` line for the 4a case, `Success! The configuration is valid.`,
`lockcheck PASS: terraform/wazuh-project`, and `4b PASS`. That's the success check for this
root.

**If 4a or 4b fails,** don't apply anything. Record the masked output and go to step 6.

#### Root 2 step 5 — Retain the local state

Only after step 4 passes. As root 1's step 5, the block moves every `terraform.tfstate*` file
left in the root into `$ARCHIVE/after-migration/`, outside the repository, and never deletes
them. It writes `$ARCHIVE/SHA256SUMS` for every retained state file. Then `emptystate` shows
that Terraform still reads an empty state from S3 without the local files.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=lab-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  dest="$ARCHIVE/after-migration"
  mkdir "$dest"; chmod 700 "$dest"
  for f in "$R"/terraform.tfstate*; do
    [ -e "$f" ] || continue
    b="${f##*/}"
    mv -n "$f" "$dest/$b"; test ! -e "$f"; chmod 600 "$dest/$b"
    echo "moved $b: $(wc -c < "$dest/$b") bytes"
  done
  for b in terraform.tfstate terraform.tfstate.backup; do
    if [ -s "$dest/$b" ]; then
      echo "$b: $(jq -r '"serial=\(.serial) lineage=\(.lineage) resources=\(.resources | length) outputs=\(.outputs | length)"' "$dest/$b")"
    fi
  done
  ( cd "$ARCHIVE" && find . -type f -name 'terraform.tfstate*' | sort | xargs -r sha256sum > SHA256SUMS && cat SHA256SUMS )
  emptystate "$R"
)
```

Expect, with `POST_OBJECT=absent`: both files moved unchanged. `terraform.tfstate` is serial
28 with 0 resources, and `terraform.tfstate.backup` is the 2026-12-03 state. In
`SHA256SUMS`, each `after-migration/` line shows the same SHA-256 as its `.pre-migration`
copy.

With `POST_OBJECT=present`: `terraform.tfstate` at 0 bytes (`e3b0c442…7852b855`, the hash of
an empty file). `terraform.tfstate.backup` then holds the pre-migration `terraform.tfstate`
(serial 28), so its line shows `PRE_SHA256`. The 2026-12-03 file survives only as
`terraform.tfstate.backup.pre-migration`.

Then the `emptystate` line.

Keep `$ARCHIVE`, mode 700, and include it in the next encrypted off-machine backup. Deleting
it is a separate, recorded decision.

#### Root 2 step 6 — Rollback (only if step 3 or 4 fails)

This puts the root back on local state, with both files restored from the byte-exact
pre-flight copies. It removes the S3 object only if this run created one.
- Don't run step 5 first, and don't apply anything.
- If the migration PR has already merged, the code side is a reviewed revert, not
  `git switch main`. See the root README's rollback: the retained copies are valid only until
  the first apply on S3.

**6a. Code and local state.** The checkout moves to `main`, whose root has no `backend.tf`.
Every `terraform.tfstate*` file left in the root moves into `$ARCHIVE/rollback-<time>/`. Both
pre-flight copies become `terraform.tfstate` and `terraform.tfstate.backup` again, each
checked by SHA-256. The block also restores the committed lock file, which matters only if
step 3 failed.

```bash
( set -euo pipefail
  umask 077
  . "$ARCHIVE/preflight.env"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  git restore --source=HEAD -- "$R/.terraform.lock.hcl"
  git switch main
  test ! -e "$R/backend.tf"
  rb="$ARCHIVE/rollback-$(date -u +%Y%m%dT%H%M%SZ)"
  mkdir "$rb"; chmod 700 "$rb"
  for f in "$R"/terraform.tfstate*; do
    [ -e "$f" ] || continue
    b="${f##*/}"
    mv -n "$f" "$rb/$b"; test ! -e "$f"; chmod 600 "$rb/$b"
    echo "moved $b to the archive: $(wc -c < "$rb/$b") bytes"
  done
  cp "$ARCHIVE/terraform.tfstate.pre-migration" "$R/terraform.tfstate"
  cp "$ARCHIVE/terraform.tfstate.backup.pre-migration" "$R/terraform.tfstate.backup"
  test "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256"
  test "$(sha256sum "$R/terraform.tfstate.backup" | cut -d' ' -f1)" = "$PRE_BACKUP_SHA256"
  echo "restored terraform.tfstate: serial=$PRE_SERIAL lineage=$PRE_LINEAGE resources=$PRE_COUNT outputs=$PRE_OUTPUTS, SHA-256 matches"
  echo "restored terraform.tfstate.backup: serial=$PRE_BACKUP_SERIAL instances=$PRE_BACKUP_INSTANCES, SHA-256 matches"
)
```

**6b. Unset the S3 backend.** Root 1's 6b block, unchanged. Its last command waits for your
answer if Terraform asks.

```bash
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  test "$(git branch --show-current)" = main
  test ! -e "$R/backend.tf"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  terraform -chdir="$R" init -migrate-state -input=true
)
```

Expect `Terraform has detected you're unconfiguring your previously set "s3" backend.`, then
`Successfully unset the backend "s3". Terraform will now operate locally.`
- **Expect no question.** The S3 state is either missing or empty, and the restored local
  state is empty. Terraform migrates nothing between two empty states.
- If any question appears, don't answer it. Press Ctrl-C, stop, and record it.
- If it fails because the S3 state can't be read, for example after a bucket-policy lockout
  (D-026 lockout recovery), the restored local state is still intact. Move the backend
  setting (not state) aside with
  `mv -n "$R/.terraform/terraform.tfstate" "$ARCHIVE/dot-terraform-backend.json"`, then run
  `terraform -chdir="$R" init -input=false` and continue with 6c.

**6c. Verify the rollback.** Not a plan, for the reasons in 4b. On `main`, the block checks
the following. It makes no AWS call.
- the backend setting is gone
- `init` didn't rewrite either restored file
- `state list` on the local state prints nothing
- `validate` passes

```bash
( set -euo pipefail
  test "$(git branch --show-current)" = main
  . "$ARCHIVE/preflight.env"
  bt=none
  if [ -e "$R/.terraform/terraform.tfstate" ]; then
    bt="$(jq -r '.backend.type // "none"' "$R/.terraform/terraform.tfstate")"
  fi
  case "$bt" in none|local) ;; *) echo "STOP: the backend setting is still $bt" >&2; exit 1 ;; esac
  test "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256"
  test "$(sha256sum "$R/terraform.tfstate.backup" | cut -d' ' -f1)" = "$PRE_BACKUP_SHA256"
  out="$(terraform -chdir="$R" state list)"
  [ -z "$out" ] || { echo "STOP: state list on the restored local state isn't empty" >&2; exit 1; }
  terraform -chdir="$R" validate -no-color
  echo "backend: $bt; both restored files match their pre-flight SHA-256; state list prints nothing"
  echo "6c PASS"
)
```

**6d. Remove the S3 object, only if this run created it.** Run it after 6c. With no object
at the key, the expected case, there is nothing to remove. If an object exists, the block
deletes it only if it is this run's:
- if 4a passed with `POST_OBJECT=present`, the object's lineage equals `POST_LINEAGE`
- if 4a recorded `POST_OBJECT=absent`, the object appeared after 4a. It isn't this run's,
  and the block stops.
- if `postmigration.env` doesn't exist (the run failed before 4a passed): its
  `{resources, outputs}` are identical (`jq -S`) to the pre-migration copy's, it has 0
  resources, **and** the key has exactly one version more than at step 1, with no new delete
  marker. Every empty state looks the same, so for this root the content alone doesn't prove
  it's this run's object. The version count does.

In any other case the block stops and deletes nothing. The delete adds a delete marker.
Versioning keeps the version as a noncurrent version: 90 days, and the newest 10 are always
kept (D-026).

```bash
( set -euo pipefail
  export AWS_PROFILE=lab-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  if ! out="$(aws s3api head-object --bucket "$BUCKET" --key "$KEY" 2>&1)"; then
    [[ "$out" == *"(404)"* ]] || { echo "STOP: head-object: $(mask <<<"$out")" >&2; exit 1; }
    echo "no S3 object at $KEY: nothing to remove"; exit 0
  fi
  obj="$(aws s3 cp "s3://$BUCKET/$KEY" - 2> >(mask >&2))"
  lineage="$(jq -r .lineage <<<"$obj")"
  if [ -e "$ARCHIVE/postmigration.env" ]; then
    . "$ARCHIVE/postmigration.env"
    [ "$POST_OBJECT" = present ] \
      || { echo "STOP: 4a found no object, so this one isn't this run's. Don't delete it." >&2; exit 1; }
    [ "$lineage" = "$POST_LINEAGE" ] \
      || { echo "STOP: S3 lineage $lineage isn't the one 4a recorded ($POST_LINEAGE). Don't delete it." >&2; exit 1; }
    echo "this run's object: lineage $lineage matches postmigration.env"
  else
    pre="$(jq -S '{resources, outputs}' "$ARCHIVE/terraform.tfstate.pre-migration")"
    post="$(jq -S '{resources, outputs}' <<<"$obj")"
    count="$(jq '.resources | length' <<<"$obj")"
    hist="$(keyhist)"; read -r nv nd <<<"$hist"
    [ "$count" -eq "$PRE_COUNT" ] && [ "$pre" = "$post" ] \
      && [ "$nv" -eq $((PRE_VERSIONS + 1)) ] && [ "$nd" -eq "$PRE_MARKERS" ] \
      || { echo "STOP: no postmigration.env, and the S3 object isn't provably this run's (content or history differs). Don't delete it." >&2; exit 1; }
    echo "this run's object: no postmigration.env; empty like the pre-migration copy, and the only version written since step 1"
  fi
  aws s3api delete-object --bucket "$BUCKET" --key "$KEY" --query '[DeleteMarker, VersionId]' --output text 2> >(mask >&2)
  echo "current objects under ${KEY%/*}/: $(aws s3api list-objects-v2 --bucket "$BUCKET" --prefix "${KEY%/*}/" \
    --query 'Contents[].Key' --output text 2> >(mask >&2))"
)
```

Expect `no S3 object at wazuh-project/terraform.tfstate: nothing to remove`. If there was an
object: a `this run's object: …` line, then `True` with the delete marker's version ID, then
`current objects under wazuh-project/: None`. A remaining
`wazuh-project/terraform.tfstate.tflock` is a lock left by an interrupted run. Once
`pgrep -ax terraform` prints nothing, delete it with the same `delete-object` command and
that key.

**6e. Close the attempt.** This renames the archive so that a later attempt starts with a
fresh pre-flight. Nothing is deleted.

```bash
mv -n "$ARCHIVE" "$ARCHIVE.rolled-back-$(date -u +%Y%m%dT%H%M%SZ)" && ls -d "$ARCHIVE".rolled-back-*
```

Record the rollback in [CURRENT_STATE.md](CURRENT_STATE.md): the failed step and its masked
output, 6b's output (and any question), 6c's result, and 6d's result. Don't merge the PR.

#### Root 2 step 7 — Record and merge

Only after step 4 passed and step 5 ran:
1. Record in [CURRENT_STATE.md](CURRENT_STATE.md), masked:
   - the authorization and backup dates, and which profile ran each step
   - step 1: both files' serial, lineage, counts, sizes and SHA-256, the `404`, and the key's
     history
   - step 2: the time, and whether a prompt appeared and the answer
   - `lockcheck PASS`
   - 4a's lines with its `POST_OBJECT` outcome, plus the lineage, serial and version ID if
     an object exists
   - 4b's lines. With the S3 backend, they are this root's 2A.7 evidence for R-6 and the 7.1
     precondition
     ([design](designs/2A7-scp-baseline.md#62-phase-1-regression-read-only-cli)), in place
     of a no-change plan.
   - step 5's moved files, sizes and `SHA256SUMS`
2. Update the documents that still call this root's state local:
   - CURRENT_STATE: the state table and the runtime entry under "Components in code"
   - [ARCHITECTURE.md](ARCHITECTURE.md): the "Remote state backend" and "Runtime lifecycle"
     rows in section 1.1, and section 2.5
   - this section's status, the table of roots, and section 5b's state note
   - the root README's status, and its "State object" row with the outcome
   - D-026's consequences: root 2 migrated, with the date
   - the ROADMAP 2A.3 follow-ups
3. Commit on `feat/2a3-migrate-wazuh-project`, push, and open the PR. Merge when all eight
   CI checks pass. **Merge only after step 4 passed.**
4. After the merge, `git switch main && git pull`. This checkout stays on the S3 backend.
   Another checkout runs the init in the
   [root README](../terraform/wazuh-project/README.md).

The recovery drill
([2A.3 design, section 6, step 4](designs/2A3-iac-safety-baseline.md#6-state-migration-and-recovery-drill))
is possible now that this root is on S3 (2026-12-21). It is the next follow-up, separately
authorized, and not part of this procedure. The run recorded `POST_OBJECT=absent`: no state
version exists yet, so the drill has to write the first one itself.

### Roots 3 and 4 — the Security roots, one PR and one session

**Status: run on 2026-12-21 PT (2026-12-22 UTC).** Both roots passed step 4 and ran step 5,
with no rollback
([record](CURRENT_STATE.md#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)).
The blocks below stay as the record of the procedure.

`terraform/wazuh-artifacts` (root 3) and `terraform/packer-build` (root 4) are both Security
roots: `security-admin`, `backend.security.hcl`, and the Security state bucket. They share
one code PR, `feat/2a3-migrate-security-roots`, and run in one session (2026-12-21
decision):
1. One fresh backup, verified and uploaded to `manual-backups/`
   ([prerequisite](#per-root-procedure)).
2. Root 3, steps 0–5.
3. Root 4, steps 0–5, with its extra steps 1b (promote) before the migration.
4. One record for both: [root 4 step 7](#root-4-step-7--record-and-merge-both-roots).

Start root 4 only after root 3's step 5 ran. The same shell is fine: root 4's 0a resets the
per-root values.
- **If root 3 fails,** roll it back ([its step 6](#root-3-step-6--rollback-only-if-step-3-or-4-fails)),
  don't start root 4, and don't merge.
- **If root 3 passes and root 4 fails,** roll back root 4 only
  ([its step 6](#root-4-step-6--rollback-only-if-step-3-or-4-fails), or
  [1c](#root-4-step-1c--undo-the-promotion) if the migration hadn't started). Root 3 stays on
  S3. Before merging, revert root 4's code on the branch
  ([step 7](#root-4-step-7--record-and-merge-both-roots)).
- **Never merge a `backend.tf` whose state is still local.**

The rules are [root 1's](#root-1--terraformwazuh-runtime-identity-lab): bash (WSL) from the
repository root, one block at a time, no top-level `set -e`, each check or change in a
`( ... )` subshell with `set -euo pipefail`, STS first in every block that calls AWS, and
account IDs masked to their last 4 digits. **Run the next block only if the previous one
ended without an error.** Keep this section open from the PR while you run it: the rollbacks
switch the checkout to `main`. The session needs two SSO sessions: `security-admin` for
everything, and `lab-admin` only to read the Lab role ARN for root 3's plan.

### Root 3 — `terraform/wazuh-artifacts` (Security)

Root 1's procedure with Security's values. What differs:
- **The plan needs `lab_runtime_role_arn`.** The `labrole` helper (0b) reads it from root 1's
  output `wazuh_runtime_role_arn`, on the Lab S3 backend, with `lab-admin`. It stops unless
  the ARN is the Lab account's `cloud-secops-lab-wazuh-ec2-role`.
- **Resource entries aren't instances.** From the code, the state holds 7 entries: 6 managed,
  two of them `for_each` over three repositories, and the data source
  `data.aws_caller_identity.current`. That's 11 instances, 10 of them managed (the "ten
  resources" of 2026-11-22). The pre-flight records entries, instances and managed instances
  separately. It stops on the managed count. Step 5 compares `state list`, which lists every
  instance, with the instance count.
- **The key's own history.** Root 2's `keyhist` counts the versions and delete markers of
  exactly `$KEY`, not of the `.tflock` object that shares the prefix.

#### Root 3 step 0 — Environment and branch

**0a. Environment.** Root 1's 0a with this root's values. No subshell: later blocks need
them. In a new shell, run 0a and 0b again. Its first line, `set +H`, turns off bash history
expansion: with it on, any `!` in a pasted block can make bash silently drop the block's
first lines, `set -euo pipefail` included.

```bash
set +H   # turn off history expansion (see above)
for v in $(compgen -v TF_VAR_) $(compgen -v TF_CLI_ARGS); do unset "$v"; done
unset TF_WORKSPACE TF_DATA_DIR AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
set -a; . ./.env.local; set +a
BRANCH=feat/2a3-migrate-security-roots
R=terraform/wazuh-artifacts
KEY=wazuh-artifacts/terraform.tfstate
BOOT="$PWD/terraform/bootstrap/state-backend"   # holds the Git-ignored backend.<account>.hcl files
BUCKET="cloudguard-tfstate-${CLOUDGUARD_SECURITY_ACCOUNT_ID}"
ARCHIVE="$HOME/cloudguard-state-archive/wazuh-artifacts"
echo "security …${CLOUDGUARD_SECURITY_ACCOUNT_ID: -4}  lab …${CLOUDGUARD_LAB_ACCOUNT_ID: -4}  key $KEY  archive \$HOME/cloudguard-state-archive/wazuh-artifacts"
```

**0b. Helpers, shared by roots 3 and 4.** `mask`, `lockcheck` and `keyhist` are root 1's and
root 2's, unchanged. Three are new:
- `labrole` prints the Lab runtime role ARN from root 1's output, after checking it.
- `stcounts <file>` prints a state file's serial, lineage, resource entries, instances,
  managed instances, outputs and `terraform_version`, tab-separated.
- `staddr <file>` prints one line per resource entry, with its instance count.

```bash
mask() { sed -E 's/[0-9]{8}([0-9]{4})/…\1/g'; }

lockcheck() {
  local lock="$1/.terraform.lock.hcl" new n fail=0
  new="$(comm -23 \
        <(grep -ohE '"(h1|zh):[^"]+"' "$lock" | sort -u) \
        <(for r in packer-build wazuh-artifacts wazuh-runtime-identity wazuh-project; do
            git show "HEAD:terraform/$r/.terraform.lock.hcl"; done | grep -oE '"(h1|zh):[^"]+"' | sort -u))"
  n="$(printf '%s' "$new" | grep -c . || true)"
  echo "new hashes in $1: $n"
  if [ "$n" -ne 0 ]; then
    echo "lockcheck FAIL: new hashes: $n hash(es) in $lock are not in the Phase 1 reference set (HEAD):"
    printf '%s\n' "$new" | sed 's/^/  /'
    fail=1
  fi
  if ! git diff --quiet -- "$lock"; then
    echo "lockcheck FAIL: lock file differs from the committed copy: see git diff -- $lock"
    fail=1
  fi
  [ "$fail" -eq 0 ] && echo "lockcheck PASS: $1"
}

keyhist() {
  aws s3api list-object-versions --bucket "$BUCKET" --prefix "$KEY" \
    --query "[length(Versions[?Key=='$KEY'] || \`[]\`), length(DeleteMarkers[?Key=='$KEY'] || \`[]\`)]" \
    --output text 2> >(mask >&2)
}

labrole() {
  local arn
  arn="$(AWS_PROFILE=lab-admin terraform -chdir=terraform/wazuh-runtime-identity output -raw wazuh_runtime_role_arn 2> >(mask >&2))" \
    || { echo "STOP: can't read wazuh_runtime_role_arn. Log in to lab-admin; root 1 must be initialized on S3." >&2; return 1; }
  [ "$arn" = "arn:aws:iam::${CLOUDGUARD_LAB_ACCOUNT_ID}:role/cloud-secops-lab-wazuh-ec2-role" ] \
    || { echo "STOP: unexpected wazuh_runtime_role_arn: $(mask <<<"$arn")" >&2; return 1; }
  printf '%s\n' "$arn"
}

stcounts() {
  jq -r '[.serial, .lineage, (.resources | length), ([.resources[].instances[]] | length),
          ([.resources[] | select(.mode == "managed") | .instances[]] | length),
          (.outputs | length), .terraform_version] | @tsv' "$1"
}

staddr() {
  jq -r '.resources[] | "  \(if .mode == "data" then "data." else "" end)\(.type).\(.name) (\(.instances | length))"' "$1"
}
```

**0c. Checks (no AWS call).** Root 1's 0c with `backend.security.hcl`. **Run from the PR
branch, not `main`.** The block stops unless:
- the checkout is on `$BRANCH`, with no uncommitted change in the root and its `backend.tf`
  present
- Terraform is `1.17.2` (`/.terraform-version`, HashiCorp's release binary, never a snap),
  and `jq` and `sha256sum` are installed
- the root's selected workspace is `default`
- `backend.security.hcl` is Git-ignored and names the Security bucket, `us-east-2`,
  `use_lockfile = true`, and `encrypt = true`

```bash
( set -euo pipefail
  b="$(git branch --show-current)"
  [ "$b" = "$BRANCH" ] || { echo "STOP: on branch '$b'. Run from $BRANCH, not main." >&2; exit 1; }
  [ -z "$(git status --porcelain -- "$R")" ] || { echo "STOP: uncommitted changes in $R" >&2; exit 1; }
  test -f "$R/backend.tf"
  command -v jq >/dev/null; command -v sha256sum >/dev/null
  test "$(terraform version -json | jq -r .terraform_version)" = "$(cat .terraform-version)"
  test "$(terraform -chdir="$R" workspace show)" = default
  git check-ignore -q "$BOOT/backend.security.hcl"
  grep -qxE "bucket[[:space:]]*=[[:space:]]*\"$BUCKET\"" "$BOOT/backend.security.hcl"
  grep -qxE 'region[[:space:]]*=[[:space:]]*"us-east-2"' "$BOOT/backend.security.hcl"
  grep -qxE 'use_lockfile[[:space:]]*=[[:space:]]*true' "$BOOT/backend.security.hcl"
  grep -qxE 'encrypt[[:space:]]*=[[:space:]]*true' "$BOOT/backend.security.hcl"
  echo "OK: $b at $(git rev-parse --short HEAD), Terraform $(cat .terraform-version), workspace default, backend.security.hcl for cloudguard-tfstate-…${CLOUDGUARD_SECURITY_ACCOUNT_ID: -4}"
)
```

#### Root 3 step 1 — Pre-flight

**Before this step:** the fresh backup of the session (the [prerequisite](#per-root-procedure)),
verified and uploaded.

The block:
- stops if a `terraform` process is running, if `$ARCHIVE` holds an earlier attempt (see
  [6e](#root-3-step-6--rollback-only-if-step-3-or-4-fails)), or if the root's
  `terraform.tfstate*` files aren't exactly `terraform.tfstate`
- copies the local state byte for byte to `$ARCHIVE/terraform.tfstate.pre-migration`, mode
  600 in a mode 700 directory, and compares the copy with `cmp`. This copy is the rollback
  source.
- stops unless the state has 10 managed resource instances
- requires `404` from `head-object` on the S3 key, and records the key's history (`keyhist`)
- records serial, lineage, the three counts, outputs and SHA-256 in `$ARCHIVE/preflight.env`

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=security-admin
  test "$(git branch --show-current)" = "$BRANCH"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  [ ! -e "$ARCHIVE/preflight.env" ] || { echo "STOP: the archive holds an earlier attempt. See step 6e." >&2; exit 1; }
  found="$(cd "$R" && find . -path ./.terraform -prune -o -name '*.tfstate*' -print | sed 's|^\./||' | LC_ALL=C sort | tr '\n' ' ')"
  [ "$found" = "terraform.tfstate " ] \
    || { echo "STOP: expected only terraform.tfstate in $R, found: ${found:-none}" >&2; exit 1; }
  st="$R/terraform.tfstate"
  test -s "$st"
  mkdir -p "$ARCHIVE"; chmod 700 "$HOME/cloudguard-state-archive" "$ARCHIVE"
  cp "$st" "$ARCHIVE/terraform.tfstate.pre-migration"; chmod 600 "$ARCHIVE/terraform.tfstate.pre-migration"
  cmp "$st" "$ARCHIVE/terraform.tfstate.pre-migration"
  IFS=$'\t' read -r serial lineage count inst managed outs tfv < <(stcounts "$st")
  [ "$managed" -eq 10 ] || { echo "STOP: $managed managed resource instances in the local state, expected 10" >&2; exit 1; }
  if out="$(aws s3api head-object --bucket "$BUCKET" --key "$KEY" 2>&1)"; then
    echo "STOP: the S3 key already exists" >&2; exit 1
  fi
  [[ "$out" == *"(404)"* ]] || { echo "STOP: head-object: $(mask <<<"$out")" >&2; exit 1; }
  hist="$(keyhist)"; read -r nv nd <<<"$hist"
  sha="$(sha256sum "$st" | cut -d' ' -f1)"
  printf '%s=%s\n' PRE_SERIAL "$serial" PRE_LINEAGE "$lineage" PRE_COUNT "$count" PRE_INSTANCES "$inst" \
    PRE_MANAGED "$managed" PRE_OUTPUTS "$outs" PRE_SHA256 "$sha" PRE_VERSIONS "$nv" PRE_MARKERS "$nd" \
    PRE_TIME "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$ARCHIVE/preflight.env"
  echo "local state: serial=$serial lineage=$lineage entries=$count instances=$inst managed=$managed outputs=$outs terraform_version=$tfv"
  staddr "$st"
  echo "sha256 $sha, copied byte for byte to the archive"
  echo "s3 key: 404 (absent); its versions and delete markers: $nv $nd"
)
```

Expect:
- `entries=7 instances=11 managed=10 outputs=5`, and a `terraform_version` no newer than
  `1.17.2`. The counts come from the code: this PR didn't read the state. Record what you
  see. Only the managed count stops the block. The 2026-12-21 run confirmed them, at serial
  11 with `terraform_version` 1.17.2.
- seven addresses: `aws_ecr_repository.wazuh (3)`, `aws_ecr_repository_policy.lab_pull (3)`,
  `aws_s3_bucket.wazuh_artifacts`, `aws_s3_bucket_policy.wazuh_artifacts`,
  `aws_s3_bucket_public_access_block.wazuh_artifacts`,
  `aws_s3_bucket_server_side_encryption_configuration.wazuh_artifacts` and
  `data.aws_caller_identity.current`, each `(1)`
- the file was 18664 bytes on 2026-12-21
- `0 0` versions and delete markers on a first attempt

#### Root 3 step 2 — Migrate

Root 1's step 2 with Security's values. The block re-checks the branch, the account, and that
the local state is still the one step 1 recorded. Its last command is the migration, which
waits for your answer.

```bash
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(git branch --show-current)" = "$BRANCH"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  . "$ARCHIVE/preflight.env"
  [ "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256" ] \
    || { echo "STOP: the local state changed after step 1. Run 6e, then start again at step 1." >&2; exit 1; }
  date -u +%Y-%m-%dT%H:%M:%SZ   # record as the migration time
  terraform -chdir="$R" init -migrate-state -input=true \
    -backend-config="$BOOT/backend.security.hcl" \
    -backend-config="key=$KEY"
)
```

Expect root 1's sequence: `Initializing the backend...`, then the prompt with `No existing
state was found in the newly configured "s3" backend.` **Type `yes`.** Then `Successfully
configured the backend "s3"!`, `hashicorp/aws v6.57.1` from the lock file, and `Terraform
has been successfully initialized!`. Any other prompt text: see
[Reading the `-migrate-state` prompt](#per-root-procedure). If the block stops before the
prompt, nothing changed: fix the cause and run it again. If it stops after `yes`, run 4a. If
4a passes, continue with step 3. If not, go to step 6. Copy only these lines into the record:
the output isn't masked, because a pipe would hide the prompt.

#### Root 3 step 3 — Lock check

```bash
( set -euo pipefail
  lockcheck "$R"
)
```

It must print `new hashes in terraform/wazuh-artifacts: 0` and
`lockcheck PASS: terraform/wazuh-artifacts`. On any `lockcheck FAIL` line, **stop**: don't
plan or apply, don't commit the lock file, record the output, and roll back (step 6).

#### Root 3 step 4 — Verify

**4a. The S3 state holds the local state's content.** Root 1's corrected 4a with Security's
values. It checks the backend setting in `.terraform/`, then reads the S3 object into
memory, never to disk:
- `{resources, outputs}`, normalized with `jq -S`, byte-identical to the pre-migration copy's
- the same resource entry count
- SSE-S3 (`AES256`) on the object

Lineage and serial aren't compared: the migration starts a new lineage at serial 1. The block
records them, with the version ID and the time, in `$ARCHIVE/postmigration.env` for step 6d,
and writes that file only when every check passes.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  IFS=$'\t' read -r btype bbucket bkey < <(jq -r '[.backend.type, .backend.config.bucket, .backend.config.key] | @tsv' "$R/.terraform/terraform.tfstate")
  echo "backend: $btype $(mask <<<"$bbucket") $bkey"
  [ "$btype" = s3 ]
  [ "$bbucket" = "$BUCKET" ]
  [ "$bkey" = "$KEY" ]
  read -r vid sse size < <(aws s3api head-object --bucket "$BUCKET" --key "$KEY" \
    --query '[VersionId, ServerSideEncryption, ContentLength]' --output text 2> >(mask >&2))
  echo "object: version $vid, $sse, $size bytes"
  [ "$sse" = AES256 ]
  obj="$(aws s3 cp "s3://$BUCKET/$KEY" - 2> >(mask >&2))"
  IFS=$'\t' read -r serial lineage count < <(jq -r '[.serial, .lineage, (.resources | length)] | @tsv' <<<"$obj")
  echo "s3:         serial=$serial lineage=$lineage resources=$count"
  echo "pre-flight: serial=$PRE_SERIAL lineage=$PRE_LINEAGE resources=$PRE_COUNT"
  [ "$count" -eq "$PRE_COUNT" ] || { echo "STOP: $count resources in S3, $PRE_COUNT before" >&2; exit 1; }
  pre="$(jq -S '{resources, outputs}' "$ARCHIVE/terraform.tfstate.pre-migration")"
  post="$(jq -S '{resources, outputs}' <<<"$obj")"
  [ "$pre" = "$post" ] || { echo "STOP: resources or outputs differ from the pre-migration copy" >&2; exit 1; }
  echo "resources and outputs: identical (jq -S), sha256 $(printf '%s\n' "$post" | sha256sum | cut -c1-16)…"
  printf 'POST_LINEAGE=%s\nPOST_SERIAL=%s\nPOST_VERSION_ID=%s\nPOST_TIME=%s\n' \
    "$lineage" "$serial" "$vid" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$ARCHIVE/postmigration.env"
  echo "recorded in postmigration.env: lineage $lineage, serial $serial, version $vid"
  echo "4a PASS"
)
```

Expect `backend: s3 cloudguard-tfstate-…NNNN wazuh-artifacts/terraform.tfstate`, `AES256`,
`serial=1` with a lineage different from the pre-flight one, `resources=7`,
`resources and outputs: identical`, and `4a PASS`.

**4b. Plan.** Root 1's 4b with this root's inputs: `TF_VAR_expected_account_id` (Security)
and `TF_VAR_lab_runtime_role_arn` from `labrole`. The full output goes to the archive,
because it contains account IDs. The block prints only the summary lines, masked, and stops
unless the exit code is 0.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=security-admin
  export TF_VAR_expected_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  TF_VAR_lab_runtime_role_arn="$(labrole)"
  export TF_VAR_lab_runtime_role_arn
  test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"
  rc=0
  terraform -chdir="$R" plan -input=false -no-color -detailed-exitcode > "$ARCHIVE/plan-after-migration.txt" 2>&1 || rc=$?
  grep -E '^(No changes\.|Plan: |Error: |Warning: )|^  # ' "$ARCHIVE/plan-after-migration.txt" | mask || true
  echo "plan exit code: $rc (0 = no changes)"
  [ "$rc" -eq 0 ]
)
```

Expect `No changes. Your infrastructure matches the configuration.` and
`plan exit code: 0`. That's the success check for this root.

**If 4a or 4b fails,** don't apply anything. Record the masked output and go to step 6. A plan
with changes usually means drift in AWS that predates the migration. 6c runs the same plan on
the restored local state, which shows whether the changes are there too.

#### Root 3 step 5 — Retain the local state

Only after step 4 passes. Root 1's step 5: the migration's local leftovers move into
`$ARCHIVE/after-migration/`, never deleted, and `$ARCHIVE/SHA256SUMS` covers every retained
state file. Then `state list` from S3 must show the pre-flight instance count.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  dest="$ARCHIVE/after-migration"
  mkdir "$dest"; chmod 700 "$dest"
  for f in terraform.tfstate terraform.tfstate.backup; do
    if [ -e "$R/$f" ]; then
      mv -n "$R/$f" "$dest/$f"; test ! -e "$R/$f"; chmod 600 "$dest/$f"
      echo "moved $f: $(wc -c < "$dest/$f") bytes"
    else
      echo "$f: not present"
    fi
  done
  if [ -s "$dest/terraform.tfstate.backup" ]; then
    echo "backup: $(jq -r '"serial=\(.serial) lineage=\(.lineage) resources=\(.resources | length)"' "$dest/terraform.tfstate.backup")"
  fi
  ( cd "$ARCHIVE" && find . -type f -name 'terraform.tfstate*' | LC_ALL=C sort | xargs -r sha256sum > SHA256SUMS && cat SHA256SUMS )
  n="$(terraform -chdir="$R" state list | wc -l)"
  echo "state list from S3: $n addresses (expect $PRE_INSTANCES)"
  [ "$n" -eq "$PRE_INSTANCES" ]
)
```

Expect `terraform.tfstate` at 0 bytes (`e3b0c442…7852b855`, the hash of an empty file), and
`terraform.tfstate.backup` holding the pre-migration state: the pre-flight serial, lineage
and entry count. The pre-migration copy's line in `SHA256SUMS` must show the pre-flight
SHA-256. Then `state list from S3: 11 addresses`. Keep `$ARCHIVE`, mode 700. It goes into
the next backup. Then continue with [root 4](#root-4--terraformpacker-build-security).

#### Root 3 step 6 — Rollback (only if step 3 or 4 fails)

Root 1's rollback with Security's values: back on local state, restored from the byte-exact
pre-flight copy, with a plan that shows no changes. It removes the S3 object only if this run
created it.
- Don't run step 5 first, don't apply anything, and don't start root 4.
- If the PR has already merged, the code side is a reviewed revert, not `git switch main`
  (root README, rollback).

**6a. Code and local state.** The checkout moves to `main`, whose root has no `backend.tf`.
Root 4 hasn't started, so `main` changes nothing for it. The migration's local leftovers move
into `$ARCHIVE/rollback-<time>/`. The pre-flight copy becomes `terraform.tfstate` again,
checked by SHA-256. The block also restores the committed lock file.

```bash
( set -euo pipefail
  umask 077
  . "$ARCHIVE/preflight.env"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  git restore --source=HEAD -- "$R/.terraform.lock.hcl"
  git switch main
  test ! -e "$R/backend.tf"
  rb="$ARCHIVE/rollback-$(date -u +%Y%m%dT%H%M%SZ)"
  mkdir "$rb"; chmod 700 "$rb"
  for f in terraform.tfstate terraform.tfstate.backup; do
    if [ -e "$R/$f" ]; then
      mv -n "$R/$f" "$rb/$f"; test ! -e "$R/$f"; chmod 600 "$rb/$f"
      echo "moved $f to the archive: $(wc -c < "$rb/$f") bytes"
    fi
  done
  cp "$ARCHIVE/terraform.tfstate.pre-migration" "$R/terraform.tfstate"
  test "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256"
  echo "restored terraform.tfstate: serial=$PRE_SERIAL lineage=$PRE_LINEAGE entries=$PRE_COUNT, SHA-256 matches"
)
```

**6b. Unset the S3 backend.** Its last command waits for your answer.

```bash
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(git branch --show-current)" = main
  test ! -e "$R/backend.tf"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  terraform -chdir="$R" init -migrate-state -input=true
)
```

Expect root 1's 6b: `Terraform has detected you're unconfiguring your previously set "s3"
backend.`, then `Successfully unset the backend "s3". Terraform will now operate locally.`
- If the S3 object exists, expect the question with `An existing non-empty state already
  exists in the new backend`. It means "overwrite the restored local copy?". **Type `no`.**
- No question if no S3 object exists.
- `No existing state was found in the newly configured "local" backend` means 6a didn't
  restore the copy. Press Ctrl-C and repeat 6a.
- If the S3 state can't be read (a bucket-policy lockout, D-026), move the backend setting
  aside with `mv -n "$R/.terraform/terraform.tfstate" "$ARCHIVE/dot-terraform-backend.json"`,
  run `terraform -chdir="$R" init -input=false`, and continue with 6c.

**6c. Verify the rollback.** A plan on `main`'s code against the restored local state.
`main` has no account guard, so the plan needs only `lab_runtime_role_arn`.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=security-admin
  test "$(git branch --show-current)" = main
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  TF_VAR_lab_runtime_role_arn="$(labrole)"
  export TF_VAR_lab_runtime_role_arn
  . "$ARCHIVE/preflight.env"
  test "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256"
  rc=0
  terraform -chdir="$R" plan -input=false -no-color -detailed-exitcode > "$ARCHIVE/plan-after-rollback.txt" 2>&1 || rc=$?
  grep -E '^(No changes\.|Plan: |Error: |Warning: )|^  # ' "$ARCHIVE/plan-after-rollback.txt" | mask || true
  echo "plan exit code: $rc (0 = no changes)"
  [ "$rc" -eq 0 ]
)
```

If 6c shows the same changes as 4b, they are drift in AWS from before this PR. The rollback is
still complete. Record the drift. Fixing it is a separate, authorized task.

**6d. Remove the S3 object, only if this run created it.** Root 1's 6d with Security's
values. It deletes nothing unless step 1 saw `404`, an object exists now, and it is this
run's: its lineage equals `POST_LINEAGE` if 4a passed, or, without `postmigration.env`, its
`{resources, outputs}` are identical to the pre-migration copy's with the pre-flight entry
count.

```bash
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  if ! out="$(aws s3api head-object --bucket "$BUCKET" --key "$KEY" 2>&1)"; then
    [[ "$out" == *"(404)"* ]] || { echo "STOP: head-object: $(mask <<<"$out")" >&2; exit 1; }
    echo "no S3 object at $KEY: nothing to remove"; exit 0
  fi
  obj="$(aws s3 cp "s3://$BUCKET/$KEY" - 2> >(mask >&2))"
  lineage="$(jq -r .lineage <<<"$obj")"
  if [ -e "$ARCHIVE/postmigration.env" ]; then
    . "$ARCHIVE/postmigration.env"
    [ "$lineage" = "$POST_LINEAGE" ] \
      || { echo "STOP: S3 lineage $lineage isn't the one 4a recorded ($POST_LINEAGE). Don't delete it." >&2; exit 1; }
    echo "this run's object: lineage $lineage matches postmigration.env"
  else
    pre="$(jq -S '{resources, outputs}' "$ARCHIVE/terraform.tfstate.pre-migration")"
    post="$(jq -S '{resources, outputs}' <<<"$obj")"
    count="$(jq '.resources | length' <<<"$obj")"
    [ "$count" -eq "$PRE_COUNT" ] && [ "$pre" = "$post" ] \
      || { echo "STOP: no postmigration.env, and the S3 object's content isn't the pre-migration state. Don't delete it." >&2; exit 1; }
    echo "this run's object: no postmigration.env; resources and outputs identical to the pre-migration copy"
  fi
  aws s3api delete-object --bucket "$BUCKET" --key "$KEY" --query '[DeleteMarker, VersionId]' --output text 2> >(mask >&2)
  echo "current objects under ${KEY%/*}/: $(aws s3api list-objects-v2 --bucket "$BUCKET" --prefix "${KEY%/*}/" \
    --query 'Contents[].Key' --output text 2> >(mask >&2))"
)
```

Expect a `this run's object: …` line, `True` with the delete marker's version ID, and
`current objects under wazuh-artifacts/: None`. A remaining
`wazuh-artifacts/terraform.tfstate.tflock` is a lock left by an interrupted run. Once
`pgrep -ax terraform` prints nothing, delete it with the same `delete-object` command and
that key.

**6e. Close the attempt.** This renames the archive, so that a later attempt starts with a
fresh pre-flight. Nothing is deleted.

```bash
mv -n "$ARCHIVE" "$ARCHIVE.rolled-back-$(date -u +%Y%m%dT%H%M%SZ)" && ls -d "$ARCHIVE".rolled-back-*
```

Record the rollback in [CURRENT_STATE.md](CURRENT_STATE.md): the failed step and its masked
output, 6b's prompt and answer, 6c's result, and 6d's delete marker. Don't start root 4, and
don't merge the PR.

#### Root 3 step 7 — Record

Root 3 has no record of its own: [root 4's step 7](#root-4-step-7--record-and-merge-both-roots)
records both roots, in one commit on the PR branch.

### Root 4 — `terraform/packer-build` (Security)

Run it after root 3's step 5, in the same session. This root has two local workspaces:
- `security`: the live Security state, `terraform.tfstate.d/security/terraform.tfstate` (12
  managed resources). `.terraform/environment` selects it.
- `default`: the Management copy, retired on 2026-11-22. Its `terraform.tfstate` is empty
  (serial 29). The root also keeps its `terraform.tfstate.backup` and the
  `terraform.tfstate.pre-management-retirement.backup` that the retirement wrote.

D-026 moves only the `security` state, to the plain key in the **default** workspace, and
archives the Management files without migrating them. So root 4 has extra steps **before**
the migration, with their own pre-flight and rollback:
- **Step 1** records and copies all four state files and `.terraform/environment`, byte for
  byte.
- **Step 1b** archives the Management files out of the repository, promotes the `security`
  state to the default workspace's `terraform.tfstate`, and moves the workspace directory and
  the workspace selection into the archive. No AWS change.
- **Step 1c** undoes 1b from the step 1 copies. Use it if 1b fails, or if the session stops
  before step 2.

Steps 2–5 are root 1's, on the promoted layout: one workspace on each side, as for every
other root. 4b plans in the default workspace with **no `TF_WORKSPACE`**, and checks that the
S3 backend has no other workspace. Step 6 undoes the migration on the promoted layout, as
root 1's does, and then the promotion with 1c.

The archive, `$HOME/cloudguard-state-archive/packer-build/`:

| Path | What |
| --- | --- |
| `preflight.env` | step 1's record. `PRE_*` describe the `security` state; `PRE_DEFAULT_*` the Management `terraform.tfstate`. |
| `pre-migration/` | byte-exact copies from step 1, at their paths in the root, with `SHA256SUMS`: the four state files and `.terraform/environment`. The source of every restore. |
| `default-workspace/` | the three Management files, moved there by 1b |
| `terraform.tfstate.d/`, `dot-terraform-environment` | the workspace directory and the workspace selection, moved there by 1b |
| `postmigration.env`, `plan-after-migration.txt`, `after-migration/`, `SHA256SUMS` | as for root 1 |

#### Root 4 step 0 — Environment and branch

**0a. Environment.** This root's values. Run it after root 3's step 5: it resets `R`, `KEY`
and `ARCHIVE`, and clears `TF_WORKSPACE` and every `TF_VAR_*`. Its first line, `set +H`,
turns off bash history expansion: with it on, any `!` in a pasted block can make bash
silently drop the block's first lines, `set -euo pipefail` included.

```bash
set +H   # turn off history expansion (see above)
for v in $(compgen -v TF_VAR_) $(compgen -v TF_CLI_ARGS); do unset "$v"; done
unset TF_WORKSPACE TF_DATA_DIR AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
set -a; . ./.env.local; set +a
BRANCH=feat/2a3-migrate-security-roots
R=terraform/packer-build
KEY=packer-build/terraform.tfstate
BOOT="$PWD/terraform/bootstrap/state-backend"   # holds the Git-ignored backend.<account>.hcl files
BUCKET="cloudguard-tfstate-${CLOUDGUARD_SECURITY_ACCOUNT_ID}"
ARCHIVE="$HOME/cloudguard-state-archive/packer-build"
echo "security …${CLOUDGUARD_SECURITY_ACCOUNT_ID: -4}  key $KEY  archive \$HOME/cloudguard-state-archive/packer-build"
```

**0b. Helpers.** Root 3's 0b, unchanged. In the same shell they are already defined. In a new
shell, run root 3's 0b block after this 0a.

**0c. Checks (no AWS call).** Root 3's 0c, except the workspace: `security` before step 1b,
`default` after it. The block prints which.

```bash
( set -euo pipefail
  b="$(git branch --show-current)"
  [ "$b" = "$BRANCH" ] || { echo "STOP: on branch '$b'. Run from $BRANCH, not main." >&2; exit 1; }
  [ -z "$(git status --porcelain -- "$R")" ] || { echo "STOP: uncommitted changes in $R" >&2; exit 1; }
  test -f "$R/backend.tf"
  command -v jq >/dev/null; command -v sha256sum >/dev/null
  test "$(terraform version -json | jq -r .terraform_version)" = "$(cat .terraform-version)"
  ws="$(terraform -chdir="$R" workspace show)"
  case "$ws" in security|default) ;; *) echo "STOP: workspace $ws" >&2; exit 1 ;; esac
  git check-ignore -q "$BOOT/backend.security.hcl"
  grep -qxE "bucket[[:space:]]*=[[:space:]]*\"$BUCKET\"" "$BOOT/backend.security.hcl"
  grep -qxE 'region[[:space:]]*=[[:space:]]*"us-east-2"' "$BOOT/backend.security.hcl"
  grep -qxE 'use_lockfile[[:space:]]*=[[:space:]]*true' "$BOOT/backend.security.hcl"
  grep -qxE 'encrypt[[:space:]]*=[[:space:]]*true' "$BOOT/backend.security.hcl"
  echo "OK: $b at $(git rev-parse --short HEAD), Terraform $(cat .terraform-version), workspace $ws, backend.security.hcl for cloudguard-tfstate-…${CLOUDGUARD_SECURITY_ACCOUNT_ID: -4}"
)
```

#### Root 4 step 1 — Pre-flight (both workspaces)

The session's backup covers this root (the [prerequisite](#per-root-procedure)). The block:
- stops if a `terraform` process is running, if `$ARCHIVE` holds an earlier attempt (see
  [6f](#root-4-step-6--rollback-only-if-step-3-or-4-fails)), or if a backend is already
  configured
- stops unless the root's state files are exactly the four expected ones, the workspace
  directory holds only `security`, and `.terraform/environment` and `workspace show` both
  say `security`
- **first** copies the four state files and `.terraform/environment` byte for byte into
  `$ARCHIVE/pre-migration/`, at their paths in the root, mode 600 in mode 700 directories. It
  compares each copy with `cmp` and writes `pre-migration/SHA256SUMS`.
- reads the copies with `jq`. It stops unless the Management `terraform.tfstate` has 0
  resources **and** 0 outputs, and the `security` state has 12 managed resource instances.
- requires `404` from `head-object` on the S3 key, and records the key's history (`keyhist`)
- records both states' serial, lineage, counts and SHA-256 in `$ARCHIVE/preflight.env`

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=security-admin
  test "$(git branch --show-current)" = "$BRANCH"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  [ ! -e "$ARCHIVE/preflight.env" ] || { echo "STOP: the archive holds an earlier attempt. See step 6f." >&2; exit 1; }
  test ! -e "$R/.terraform/terraform.tfstate" || { echo "STOP: a backend is already configured in $R" >&2; exit 1; }
  files=(terraform.tfstate terraform.tfstate.backup terraform.tfstate.d/security/terraform.tfstate
         terraform.tfstate.pre-management-retirement.backup)
  found="$(cd "$R" && find . -path ./.terraform -prune -o -type f -name '*.tfstate*' -print | sed 's|^\./||' | LC_ALL=C sort | tr '\n' ' ')"
  [ "$found" = "${files[*]} " ] \
    || { echo "STOP: expected ${files[*]} in $R, found: ${found:-none}" >&2; exit 1; }
  [ "$(ls -A "$R/terraform.tfstate.d")" = security ] || { echo "STOP: terraform.tfstate.d holds more than security/" >&2; exit 1; }
  [ "$(cat "$R/.terraform/environment")" = security ] || { echo "STOP: .terraform/environment doesn't select security" >&2; exit 1; }
  test "$(terraform -chdir="$R" workspace show)" = security
  pm="$ARCHIVE/pre-migration"
  mkdir -p "$pm"; chmod 700 "$HOME/cloudguard-state-archive" "$ARCHIVE" "$pm"
  ( cd "$R" && cp --parents "${files[@]}" .terraform/environment "$pm/" \
      && sha256sum "${files[@]}" .terraform/environment > "$pm/SHA256SUMS" )
  for f in "${files[@]}" .terraform/environment; do cmp "$R/$f" "$pm/$f"; chmod 600 "$pm/$f"; done
  IFS=$'\t' read -r dserial dlineage dcount dinst dmanaged douts dtfv < <(stcounts "$pm/terraform.tfstate")
  IFS=$'\t' read -r serial lineage count inst managed outs tfv < <(stcounts "$pm/terraform.tfstate.d/security/terraform.tfstate")
  [ "$dcount" -eq 0 ] && [ "$douts" -eq 0 ] \
    || { echo "STOP: the Management default state isn't empty: $dcount resources, $douts outputs" >&2; exit 1; }
  [ "$managed" -eq 12 ] || { echo "STOP: $managed managed resource instances in the security state, expected 12" >&2; exit 1; }
  if out="$(aws s3api head-object --bucket "$BUCKET" --key "$KEY" 2>&1)"; then
    echo "STOP: the S3 key already exists" >&2; exit 1
  fi
  [[ "$out" == *"(404)"* ]] || { echo "STOP: head-object: $(mask <<<"$out")" >&2; exit 1; }
  hist="$(keyhist)"; read -r nv nd <<<"$hist"
  sha="$(sha256sum "$pm/terraform.tfstate.d/security/terraform.tfstate" | cut -d' ' -f1)"
  dsha="$(sha256sum "$pm/terraform.tfstate" | cut -d' ' -f1)"
  printf '%s=%s\n' PRE_SERIAL "$serial" PRE_LINEAGE "$lineage" PRE_COUNT "$count" PRE_INSTANCES "$inst" \
    PRE_MANAGED "$managed" PRE_OUTPUTS "$outs" PRE_SHA256 "$sha" \
    PRE_DEFAULT_SERIAL "$dserial" PRE_DEFAULT_LINEAGE "$dlineage" PRE_DEFAULT_SHA256 "$dsha" \
    PRE_VERSIONS "$nv" PRE_MARKERS "$nd" PRE_TIME "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$ARCHIVE/preflight.env"
  echo "default  terraform.tfstate: serial=$dserial lineage=$dlineage resources=$dcount outputs=$douts terraform_version=$dtfv"
  for b in terraform.tfstate.backup terraform.tfstate.pre-management-retirement.backup; do
    IFS=$'\t' read -r bs bl bc bi bm bo bt < <(stcounts "$pm/$b")
    echo "default  $b: serial=$bs lineage=$bl managed=$bm outputs=$bo terraform_version=$bt, $(wc -c < "$pm/$b") bytes"
  done
  echo "security terraform.tfstate.d/security/terraform.tfstate: serial=$serial lineage=$lineage entries=$count instances=$inst managed=$managed outputs=$outs terraform_version=$tfv"
  staddr "$pm/terraform.tfstate.d/security/terraform.tfstate"
  sed -E 's/^([0-9a-f]{16})[0-9a-f]+ +/  sha256 \1… /' "$pm/SHA256SUMS"
  echo "workspace: security; all five files copied byte for byte to the archive"
  echo "s3 key: 404 (absent); its versions and delete markers: $nv $nd"
)
```

Expect:
- `default terraform.tfstate`: serial 29, `resources=0 outputs=0`. It was 182 bytes on
  2026-12-21.
- `default terraform.tfstate.backup`: an older Management state, 24021 bytes, from
  2026-09-07.
- `default terraform.tfstate.pre-management-retirement.backup`: the Management state before
  its retirement, serial 15, `managed=12`, 26657 bytes.
- `security …`: serial 13, `entries=13 instances=13 managed=12 outputs=7`, and a
  `terraform_version` no newer than `1.17.2`. It was 24328 bytes on 2026-12-21. The thirteen
  addresses: `aws_vpc.build`, `aws_subnet.build`, `aws_internet_gateway.build`,
  `aws_route_table.build`, `aws_route.build_default`, `aws_route_table_association.build`,
  `aws_security_group.build`, `aws_iam_role.build_ssm`,
  `aws_iam_role_policy_attachment.build_ssm_core`, `aws_iam_instance_profile.build_ssm`,
  `aws_iam_role.packer_execution`, `aws_iam_role_policy.packer_execution` and
  `data.aws_caller_identity.current`, each `(1)`.
- five `sha256` lines, and `0 0` versions and delete markers on a first attempt

Serial 13 and the counts come from the architect and the code: this PR didn't read the state.
Record what you see. Only the empty Management state and the 12 managed instances stop the
block. The 2026-12-21 run confirmed them. The `security` state's `terraform_version` was
1.16.2, which matters for step 5.

#### Root 4 step 1b — Promote the `security` state to `default`

Before the migration, and with no AWS call. The block re-checks the root's files against
step 1's `SHA256SUMS`, then:
1. **Archives the Management files** out of the repository: `terraform.tfstate`,
   `terraform.tfstate.backup` and `terraform.tfstate.pre-management-retirement.backup` move
   to `$ARCHIVE/default-workspace/`. They're the originals. Step 1's copies stay in
   `pre-migration/`.
2. **Promotes** the `security` state: `terraform.tfstate.d/security/terraform.tfstate` is
   copied to the root's `terraform.tfstate`, and `cmp` checks the copy.
3. **Moves** `terraform.tfstate.d/` and `.terraform/environment` into the archive. Without
   `.terraform/environment`, Terraform selects the default workspace. `terraform workspace
   select default` can't do it here, offline: with `backend.tf` in the code and no backend
   initialized, Terraform asks for `init` first.
4. **Verifies:** `terraform workspace show` prints `default`, and the root's local state has
   the `security` state's lineage, entry count and SHA-256.

```bash
( set -euo pipefail
  umask 077
  test "$(git branch --show-current)" = "$BRANCH"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  . "$ARCHIVE/preflight.env"
  [ ! -e "$ARCHIVE/default-workspace" ] || { echo "STOP: step 1b already ran. See step 1c." >&2; exit 1; }
  test ! -e "$ARCHIVE/terraform.tfstate.d"; test ! -e "$ARCHIVE/dot-terraform-environment"
  test ! -e "$R/.terraform/terraform.tfstate" || { echo "STOP: a backend is already configured in $R" >&2; exit 1; }
  ( cd "$R" && sha256sum --quiet -c "$ARCHIVE/pre-migration/SHA256SUMS" ) \
    || { echo "STOP: a file changed after step 1. Close the attempt (6f), then start again at step 1." >&2; exit 1; }
  dw="$ARCHIVE/default-workspace"
  mkdir "$dw"; chmod 700 "$dw"
  for f in terraform.tfstate terraform.tfstate.backup terraform.tfstate.pre-management-retirement.backup; do
    mv -n "$R/$f" "$dw/$f"; test ! -e "$R/$f"; chmod 600 "$dw/$f"
    echo "archived default-workspace/$f: $(wc -c < "$dw/$f") bytes"
  done
  cp "$R/terraform.tfstate.d/security/terraform.tfstate" "$R/terraform.tfstate"
  cmp "$R/terraform.tfstate.d/security/terraform.tfstate" "$R/terraform.tfstate"
  echo "promoted: terraform.tfstate.d/security/terraform.tfstate -> terraform.tfstate (cmp: identical)"
  mv -n "$R/terraform.tfstate.d" "$ARCHIVE/terraform.tfstate.d"; test ! -e "$R/terraform.tfstate.d"
  mv -n "$R/.terraform/environment" "$ARCHIVE/dot-terraform-environment"; test ! -e "$R/.terraform/environment"
  chmod 700 "$ARCHIVE/terraform.tfstate.d" "$ARCHIVE/terraform.tfstate.d/security"
  chmod 600 "$ARCHIVE/terraform.tfstate.d/security/terraform.tfstate" "$ARCHIVE/dot-terraform-environment"
  echo "archived terraform.tfstate.d/ and .terraform/environment"
  ws="$(terraform -chdir="$R" workspace show)"
  IFS=$'\t' read -r lineage count < <(jq -r '[.lineage, (.resources | length)] | @tsv' "$R/terraform.tfstate")
  echo "workspace: $ws; local state: lineage=$lineage entries=$count (security state: $PRE_LINEAGE, $PRE_COUNT)"
  [ "$ws" = default ]
  [ "$lineage" = "$PRE_LINEAGE" ] && [ "$count" -eq "$PRE_COUNT" ] \
    || { echo "STOP: the promoted state isn't the security state. Run 1c." >&2; exit 1; }
  [ "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256" ]
  echo "1b PASS"
)
```

Expect three `archived default-workspace/…` lines (182, 24021 and 26657 bytes), the
`promoted` line, `workspace: default`, the `security` state's lineage with `entries=13`, and
`1b PASS`. **If the block stops after it moved anything,** run 1c. Before the migration,
nothing in AWS has changed.

#### Root 4 step 1c — Undo the promotion

This puts back the root's original files from step 1's byte-exact copies, with the `security`
workspace selected. Run it:
- if 1b fails, or if the session stops after 1b and before step 2. The checkout stays on
  `$BRANCH`.
- as step 6e, after the migration's rollback (6a–6d). The checkout is then on `main`.

It stops if an S3 backend is still configured. Everything 1b or a rollback left in the root
moves into `$ARCHIVE/promote-undo-<time>/`, never deleted. That includes a leftover
`.terraform/terraform.tfstate` with no backend or the local one, which step 1 didn't find. It
makes no AWS call.

```bash
( set -euo pipefail
  umask 077
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  . "$ARCHIVE/preflight.env"
  bt=none
  if [ -e "$R/.terraform/terraform.tfstate" ]; then
    bt="$(jq -r '.backend.type // "none"' "$R/.terraform/terraform.tfstate")"
  fi
  case "$bt" in none|local) ;; *) echo "STOP: the backend setting is $bt. Undo the migration first (6a-6d)." >&2; exit 1 ;; esac
  root="$PWD/$R"; pm="$ARCHIVE/pre-migration"
  files=(terraform.tfstate terraform.tfstate.backup terraform.tfstate.d/security/terraform.tfstate
         terraform.tfstate.pre-management-retirement.backup)
  ub="$ARCHIVE/promote-undo-$(date -u +%Y%m%dT%H%M%SZ)"
  mkdir "$ub"; chmod 700 "$ub"
  for f in terraform.tfstate terraform.tfstate.backup terraform.tfstate.pre-management-retirement.backup \
           terraform.tfstate.d .terraform/environment .terraform/terraform.tfstate; do
    if [ -e "$R/$f" ]; then
      mkdir -p "$ub/$(dirname "$f")"; mv -n "$R/$f" "$ub/$f"; test ! -e "$R/$f"
      echo "moved aside: $f"
    fi
  done
  ( cd "$pm" && cp --parents "${files[@]}" .terraform/environment "$root/" )
  ( cd "$R" && sha256sum --quiet -c "$pm/SHA256SUMS" )
  test ! -e "$R/.terraform/terraform.tfstate"
  echo "restored ${files[*]} .terraform/environment: SHA-256 matches step 1"
  ws="$(terraform -chdir="$R" workspace show)"
  echo "workspace: $ws"
  [ "$ws" = security ]
  echo "1c PASS: the root is as step 1 found it (backend: $bt)"
)
```

Expect the `moved aside` lines, then the `restored` line, `workspace: security`, and
`1c PASS`. Then close the attempt with [6f](#root-4-step-6--rollback-only-if-step-3-or-4-fails).
The root is back to its pre-session state. Root 3 isn't affected.

#### Root 4 step 2 — Migrate

Root 1's step 2 on the promoted layout. The block re-checks the branch, the account, that 1b
ran, that the promoted state is unchanged, and that the default workspace is selected with
nothing else left locally. Its last command is the migration, which waits for your answer.

```bash
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(git branch --show-current)" = "$BRANCH"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  . "$ARCHIVE/preflight.env"
  [ -d "$ARCHIVE/default-workspace" ] || { echo "STOP: step 1b hasn't run" >&2; exit 1; }
  [ "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256" ] \
    || { echo "STOP: the promoted state changed after step 1b. Run 1c and 6f, then start again at step 1." >&2; exit 1; }
  test ! -e "$R/terraform.tfstate.d"; test ! -e "$R/.terraform/environment"
  test "$(terraform -chdir="$R" workspace show)" = default
  date -u +%Y-%m-%dT%H:%M:%SZ   # record as the migration time
  terraform -chdir="$R" init -migrate-state -input=true \
    -backend-config="$BOOT/backend.security.hcl" \
    -backend-config="key=$KEY"
)
```

Expect root 1's sequence: the prompt with `No existing state was found in the newly
configured "s3" backend.` **Type `yes`.** Then `Successfully configured the backend "s3"!`,
`hashicorp/aws v6.57.1` from the lock file, and `Terraform has been successfully
initialized!`. If the question is about migrating **workspaces**, 1b didn't take effect:
press Ctrl-C, and run 1c. Any other prompt text: see
[Reading the `-migrate-state` prompt](#per-root-procedure). If the block stops before the
prompt, nothing changed. If it stops after `yes`, run 4a. If 4a passes, continue with step 3.
If not, go to step 6.

#### Root 4 step 3 — Lock check

```bash
( set -euo pipefail
  lockcheck "$R"
)
```

It must print `new hashes in terraform/packer-build: 0` and
`lockcheck PASS: terraform/packer-build`. On any `lockcheck FAIL` line, **stop** and roll back
(step 6).

#### Root 4 step 4 — Verify

**4a. The S3 state holds the `security` state's content.** Root 3's 4a, compared against
step 1's copy of the `security` state.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  src="$ARCHIVE/pre-migration/terraform.tfstate.d/security/terraform.tfstate"
  IFS=$'\t' read -r btype bbucket bkey < <(jq -r '[.backend.type, .backend.config.bucket, .backend.config.key] | @tsv' "$R/.terraform/terraform.tfstate")
  echo "backend: $btype $(mask <<<"$bbucket") $bkey"
  [ "$btype" = s3 ]
  [ "$bbucket" = "$BUCKET" ]
  [ "$bkey" = "$KEY" ]
  read -r vid sse size < <(aws s3api head-object --bucket "$BUCKET" --key "$KEY" \
    --query '[VersionId, ServerSideEncryption, ContentLength]' --output text 2> >(mask >&2))
  echo "object: version $vid, $sse, $size bytes"
  [ "$sse" = AES256 ]
  obj="$(aws s3 cp "s3://$BUCKET/$KEY" - 2> >(mask >&2))"
  IFS=$'\t' read -r serial lineage count < <(jq -r '[.serial, .lineage, (.resources | length)] | @tsv' <<<"$obj")
  echo "s3:         serial=$serial lineage=$lineage resources=$count"
  echo "pre-flight: serial=$PRE_SERIAL lineage=$PRE_LINEAGE resources=$PRE_COUNT (security workspace)"
  [ "$count" -eq "$PRE_COUNT" ] || { echo "STOP: $count resources in S3, $PRE_COUNT before" >&2; exit 1; }
  pre="$(jq -S '{resources, outputs}' "$src")"
  post="$(jq -S '{resources, outputs}' <<<"$obj")"
  [ "$pre" = "$post" ] || { echo "STOP: resources or outputs differ from the security state's copy" >&2; exit 1; }
  echo "resources and outputs: identical (jq -S), sha256 $(printf '%s\n' "$post" | sha256sum | cut -c1-16)…"
  printf 'POST_LINEAGE=%s\nPOST_SERIAL=%s\nPOST_VERSION_ID=%s\nPOST_TIME=%s\n' \
    "$lineage" "$serial" "$vid" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$ARCHIVE/postmigration.env"
  echo "recorded in postmigration.env: lineage $lineage, serial $serial, version $vid"
  echo "4a PASS"
)
```

Expect `backend: s3 cloudguard-tfstate-…NNNN packer-build/terraform.tfstate`, `AES256`,
`serial=1` with a new lineage, `resources=13`, `resources and outputs: identical`, and
`4a PASS`.

**4b. Plan, in the default workspace, with no `TF_WORKSPACE`.** The block stops if
`TF_WORKSPACE` is set at all, instead of overriding it: the default workspace must be selected
by the root itself. It also stops unless the S3 backend lists only the `default` workspace.
The plan needs only `TF_VAR_expected_account_id`: every other input has a default.

```bash
( set -euo pipefail
  umask 077
  [ -z "${TF_WORKSPACE+x}" ] || { echo "STOP: TF_WORKSPACE is set. Run 0a again." >&2; exit 1; }
  export AWS_PROFILE=security-admin
  export TF_VAR_expected_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$TF_VAR_expected_account_id"
  [ ! -e "$R/.terraform/environment" ] || [ "$(cat "$R/.terraform/environment")" = default ] \
    || { echo "STOP: .terraform/environment selects $(cat "$R/.terraform/environment")" >&2; exit 1; }
  ws="$(terraform -chdir="$R" workspace show)"
  wl="$(terraform -chdir="$R" workspace list | tr -d ' *' | grep . | LC_ALL=C sort | tr '\n' ' ')"
  echo "workspace: $ws; workspaces on the S3 backend: $wl"
  [ "$ws" = default ] && [ "$wl" = "default " ] \
    || { echo "STOP: expected only the default workspace, selected" >&2; exit 1; }
  rc=0
  terraform -chdir="$R" plan -input=false -no-color -detailed-exitcode > "$ARCHIVE/plan-after-migration.txt" 2>&1 || rc=$?
  grep -E '^(No changes\.|Plan: |Error: |Warning: )|^  # ' "$ARCHIVE/plan-after-migration.txt" | mask || true
  echo "plan exit code: $rc (0 = no changes)"
  [ "$rc" -eq 0 ]
)
```

Expect `workspace: default; workspaces on the S3 backend: default`, then `No changes. Your
infrastructure matches the configuration.` and `plan exit code: 0`. That's the success check
for this root.

**If 4a or 4b fails,** don't apply anything. Record the masked output and go to step 6.

#### Root 4 step 5 — Retain the local state

Only after step 4 passes. Root 3's step 5, plus a check that no state file is left in the
root. `SHA256SUMS` covers every file in the archive except the `.env` and `.txt` records.

```bash
( set -euo pipefail
  umask 077
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  dest="$ARCHIVE/after-migration"
  mkdir "$dest"; chmod 700 "$dest"
  for f in terraform.tfstate terraform.tfstate.backup; do
    if [ -e "$R/$f" ]; then
      mv -n "$R/$f" "$dest/$f"; test ! -e "$R/$f"; chmod 600 "$dest/$f"
      echo "moved $f: $(wc -c < "$dest/$f") bytes"
    else
      echo "$f: not present"
    fi
  done
  left="$(find "$R" -path "$R/.terraform" -prune -o -name '*.tfstate*' -print)"
  [ -z "$left" ] || { echo "STOP: state files still in $R: $left" >&2; exit 1; }
  if [ -s "$dest/terraform.tfstate.backup" ]; then
    echo "backup: $(jq -r '"serial=\(.serial) lineage=\(.lineage) resources=\(.resources | length)"' "$dest/terraform.tfstate.backup")"
  fi
  ( cd "$ARCHIVE" && find . -type f ! -name SHA256SUMS ! -name '*.env' ! -name '*.txt' | LC_ALL=C sort \
      | xargs -r sha256sum > SHA256SUMS && cat SHA256SUMS )
  n="$(terraform -chdir="$R" state list | wc -l)"
  echo "state list from S3: $n addresses (expect $PRE_INSTANCES)"
  [ "$n" -eq "$PRE_INSTANCES" ]
)
```

Expect `terraform.tfstate` at 0 bytes, and `terraform.tfstate.backup` holding the promoted
`security` state: serial 13, its lineage, 13 entries.
- **The `.backup` isn't necessarily byte-identical to the `security` state.** Terraform writes
  it itself and stamps its own `terraform_version`. If an older Terraform wrote the `security`
  state, the `.backup` differs from it in `terraform_version` only, so its SHA-256 differs.
  In the 2026-12-21 run, 1.16.2 became 1.17.2 at the same size, and
  `after-migration/terraform.tfstate.backup` was `2b287f34…`, not `e01cc53b…`.
- **`pre-migration/` is the byte-exact copy.** In `SHA256SUMS`,
  `pre-migration/terraform.tfstate.d/security/terraform.tfstate` and the archived
  `terraform.tfstate.d/security/terraform.tfstate` show step 1's SHA-256, and each
  `default-workspace/` file shows the same SHA-256 as its `pre-migration/` copy.

Then `state list from S3: 13 addresses`. Keep `$ARCHIVE`, mode 700. It goes into the next
backup.

#### Root 4 step 6 — Rollback (only if step 3 or 4 fails)

Two halves. First the migration is undone on the promoted layout (6a–6d): one workspace on
each side, exactly root 1's rollback. Then the promotion is undone (6e, step 1c's block). The
root ends as step 1 found it: `security` selected, every file byte-identical to step 1's
copies. Root 3 isn't touched. If root 3 passed, it stays on S3 and still merges, without root
4's code ([step 7](#root-4-step-7--record-and-merge-both-roots)).
- Don't run step 5 first, and don't apply anything.
- If the PR has already merged, the code side is a reviewed revert (root README, rollback).

**6a. Code and the promoted layout.** The checkout moves to `main`, whose root has no
`backend.tf`. That is safe for root 3 even if it migrated: nothing runs in root 3 during this
rollback, and the checkout returns to the branch at step 7. The migration's leftovers move
into `$ARCHIVE/rollback-<time>/`. Step 1's copy of the `security` state becomes the root's
`terraform.tfstate`, checked by SHA-256. The default workspace stays selected.

```bash
( set -euo pipefail
  umask 077
  . "$ARCHIVE/preflight.env"
  [ -z "$(pgrep -ax terraform || true)" ] || { echo "STOP: a terraform process is running" >&2; exit 1; }
  git restore --source=HEAD -- "$R/.terraform.lock.hcl"
  git switch main
  test ! -e "$R/backend.tf"
  test ! -e "$R/terraform.tfstate.d"
  [ ! -e "$R/.terraform/environment" ] || [ "$(cat "$R/.terraform/environment")" = default ] \
    || { echo "STOP: .terraform/environment selects $(cat "$R/.terraform/environment")" >&2; exit 1; }
  rb="$ARCHIVE/rollback-$(date -u +%Y%m%dT%H%M%SZ)"
  mkdir "$rb"; chmod 700 "$rb"
  for f in terraform.tfstate terraform.tfstate.backup; do
    if [ -e "$R/$f" ]; then
      mv -n "$R/$f" "$rb/$f"; test ! -e "$R/$f"; chmod 600 "$rb/$f"
      echo "moved $f to the archive: $(wc -c < "$rb/$f") bytes"
    fi
  done
  cp "$ARCHIVE/pre-migration/terraform.tfstate.d/security/terraform.tfstate" "$R/terraform.tfstate"
  test "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256"
  echo "restored terraform.tfstate from the security state: serial=$PRE_SERIAL lineage=$PRE_LINEAGE entries=$PRE_COUNT, SHA-256 matches"
)
```

**6b. Unset the S3 backend.** Root 3's 6b. Its last command waits for your answer.

```bash
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(git branch --show-current)" = main
  test ! -e "$R/backend.tf"
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  terraform -chdir="$R" init -migrate-state -input=true
)
```

Expect `Successfully unset the backend "s3". Terraform will now operate locally.` If the S3
object exists, expect the question with `An existing non-empty state already exists in the
new backend`, which means "overwrite the restored local copy?". **Type `no`.** The other cases
are as in root 3's 6b.

**6c. Verify the rollback.** A plan on `main`'s code against the restored state, in the
default workspace, with no `TF_WORKSPACE`. `main` has no account guard and this root has no
required input, so the plan needs no `TF_VAR_*`.

```bash
( set -euo pipefail
  umask 077
  [ -z "${TF_WORKSPACE+x}" ] || { echo "STOP: TF_WORKSPACE is set. Run 0a again." >&2; exit 1; }
  export AWS_PROFILE=security-admin
  test "$(git branch --show-current)" = main
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  test "$(sha256sum "$R/terraform.tfstate" | cut -d' ' -f1)" = "$PRE_SHA256"
  test "$(terraform -chdir="$R" workspace show)" = default
  rc=0
  terraform -chdir="$R" plan -input=false -no-color -detailed-exitcode > "$ARCHIVE/plan-after-rollback.txt" 2>&1 || rc=$?
  grep -E '^(No changes\.|Plan: |Error: |Warning: )|^  # ' "$ARCHIVE/plan-after-rollback.txt" | mask || true
  echo "plan exit code: $rc (0 = no changes)"
  [ "$rc" -eq 0 ]
)
```

If 6c shows the same changes as 4b, they are drift in AWS from before this PR. Record it, and
continue.

**6d. Remove the S3 object, only if this run created it.** Root 3's 6d, compared against
step 1's copy of the `security` state.

```bash
( set -euo pipefail
  export AWS_PROFILE=security-admin
  test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
  . "$ARCHIVE/preflight.env"
  if ! out="$(aws s3api head-object --bucket "$BUCKET" --key "$KEY" 2>&1)"; then
    [[ "$out" == *"(404)"* ]] || { echo "STOP: head-object: $(mask <<<"$out")" >&2; exit 1; }
    echo "no S3 object at $KEY: nothing to remove"; exit 0
  fi
  obj="$(aws s3 cp "s3://$BUCKET/$KEY" - 2> >(mask >&2))"
  lineage="$(jq -r .lineage <<<"$obj")"
  if [ -e "$ARCHIVE/postmigration.env" ]; then
    . "$ARCHIVE/postmigration.env"
    [ "$lineage" = "$POST_LINEAGE" ] \
      || { echo "STOP: S3 lineage $lineage isn't the one 4a recorded ($POST_LINEAGE). Don't delete it." >&2; exit 1; }
    echo "this run's object: lineage $lineage matches postmigration.env"
  else
    pre="$(jq -S '{resources, outputs}' "$ARCHIVE/pre-migration/terraform.tfstate.d/security/terraform.tfstate")"
    post="$(jq -S '{resources, outputs}' <<<"$obj")"
    count="$(jq '.resources | length' <<<"$obj")"
    [ "$count" -eq "$PRE_COUNT" ] && [ "$pre" = "$post" ] \
      || { echo "STOP: no postmigration.env, and the S3 object's content isn't the security state. Don't delete it." >&2; exit 1; }
    echo "this run's object: no postmigration.env; resources and outputs identical to the security state's copy"
  fi
  aws s3api delete-object --bucket "$BUCKET" --key "$KEY" --query '[DeleteMarker, VersionId]' --output text 2> >(mask >&2)
  echo "current objects under ${KEY%/*}/: $(aws s3api list-objects-v2 --bucket "$BUCKET" --prefix "${KEY%/*}/" \
    --query 'Contents[].Key' --output text 2> >(mask >&2))"
)
```

Expect a `this run's object: …` line, `True` with the delete marker's version ID, and
`current objects under packer-build/: None`.

**6e. Undo the promotion.** Run [step 1c's block](#root-4-step-1c--undo-the-promotion), on
`main`. Expect `workspace: security` and `1c PASS`.

**6f. Close the attempt.** Nothing is deleted.

```bash
mv -n "$ARCHIVE" "$ARCHIVE.rolled-back-$(date -u +%Y%m%dT%H%M%SZ)" && ls -d "$ARCHIVE".rolled-back-*
```

Record the rollback (step 7): the failed step and its masked output, 6b's prompt and answer,
6c's result, 6d's delete marker and 1c's result.

#### Root 4 step 7 — Record and merge (both roots)

Only after the session ended in one of these two ways:
- **both roots passed** step 4 and ran step 5
- **root 3 passed and root 4 was rolled back** (6a–6f, or 1c and 6f)

If root 3 failed, there is nothing to merge: record its rollback and stop.
1. Record in [CURRENT_STATE.md](CURRENT_STATE.md), masked:
   - the authorization, and the backup: file name, date, verification, and the
     `manual-backups/` upload with its SHA-256 prefix
   - which profile ran each step
   - per root: step 1's lines (root 4: all four files and the workspace), root 4's 1b lines,
     step 2's time and prompt, `lockcheck PASS`, 4a's lines with the new lineage, serial and
     version ID, 4b's `No changes.` and exit code 0 (root 4: `workspace: default` and the
     S3 workspace list), and step 5's moved files, sizes and `SHA256SUMS`
2. Update the documents that still call these roots' state local:
   - CURRENT_STATE: the state table, both entries under "Components in code", and the
     notes on reading Packer outputs, which say "until root 4's migration"
   - [ARCHITECTURE.md](ARCHITECTURE.md): the "Remote state backend" row in section 1.1, the
     current-state note on the `security` workspace, and section 2.5
   - this section's status and the table of roots, and both root READMEs' status
   - D-026's consequences: roots 3 and 4 migrated, with the date
   - the ROADMAP 2A.3 follow-ups, and `README.md`
3. **If root 4 was rolled back,** revert its code on the branch before you commit, so that no
   `backend.tf` with local state merges. Root 3's changes stay.

   ```bash
   ( set -euo pipefail
     git switch "$BRANCH"
     git rm -q terraform/packer-build/backend.tf
     git restore --source=main --staged --worktree -- terraform/packer-build/providers.tf \
       terraform/packer-build/variables.tf terraform/packer-build/network.tf \
       terraform/packer-build/packer-execution-role.tf
     test ! -e terraform/packer-build/backend.tf
     git diff --cached --stat
   )
   ```

   In the same commit, put back `TF_WORKSPACE=security` and the local state in the lines
   that use `packer-build`: this RUNBOOK's sections 0, M, 1a and 1b and its quick reference,
   and CURRENT_STATE's notes on reading Packer outputs. Mark root 4 "rolled back" in this
   section, in the table of roots and in its README. The README and these blocks stay for
   the next attempt.
4. Commit on `feat/2a3-migrate-security-roots`, push, and open the PR. Merge when all eight CI
   checks pass. **Merge only after step 4 passed for every root whose `backend.tf` is in the
   PR.**
5. After the merge, `git switch main && git pull`. This checkout stays on the S3 backends.
   Another checkout runs the init in each root's README.

Next is the [desktop decommission checklist](CURRENT_STATE.md#desktop-decommission-checklist-follow-up-after-roots-3-and-4-merge),
a follow-up after the merge, and separately the recovery drill on `wazuh-project`.

---

## 0. Prerequisites

| Requirement | Check | Status (operator workstation, 2026-09-06) |
| --- | --- | --- |
| AWS CLI v2 | `aws --version` | **verified — `aws-cli/2.36.37`** |
| AWS Session Manager plugin (required — Packer tunnels the builder over SSM) | `session-manager-plugin --version` | **verified — `1.2.835.0`** |
| Terraform `>= 1.7.0` | `terraform version` | **`1.17.2`** was used for the December 3, 2026 Lab plan, apply, and teardown. `v1.16.1` was the September 2026 workstation version and is historical. |
| Packer `>= 1.9` (Amazon plugin `github.com/hashicorp/amazon v1.8.2`) | `packer version` | **verified — installed; `packer init`/`validate` pass** |
| CLI profiles for the three accounts (IAM Identity Center) | `aws sts get-caller-identity` per profile | `cloudguard-admin` (Management), `security-admin` / `security` (Security), `lab-admin` / `lab` (Lab). See the permission-set mapping below. Phase 2A.1 adds the read-only `cloudguard-readonly-mgmt`, `cloudguard-readonly-security`, and `cloudguard-readonly-lab` profiles. |
| Packer execution-role ARN (PB-4 / [DECISIONS.md](DECISIONS.md) D-013) | `AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/packer-build output -raw packer_execution_role_arn` (required Packer var, no default). The state is on the S3 backend, default workspace, since root 4 of the [Phase 1 state migration](#phase-1-state-migration) (2026-12-21). | created by the Security `terraform apply`; Packer assumes it via `assume_role` |
| Lab account ID (cross-account AMI share — D-015) | `PKR_VAR_lab_account_id` (required Packer var, no default; non-secret account metadata) | operator-supplied at build time |
| Docker (only if publishing Wazuh images locally — blocker B2) | `docker version` | not required for the AMI build |

The Terraform roots default to `us-east-2`. Each root uses its target account's credentials.
Packer requires the Lab account ID for image and snapshot sharing. The Lab identity root
requires the Security account ID to scope its ECR and S3 permissions.

**Account IDs.** The documentation does not contain real AWS account IDs. Prose uses
`<MANAGEMENT_ACCOUNT_ID>`, `<SECURITY_ACCOUNT_ID>`, and `<LAB_ACCOUNT_ID>`. Shell commands use
`CLOUDGUARD_MANAGEMENT_ACCOUNT_ID`, `CLOUDGUARD_SECURITY_ACCOUNT_ID`, and
`CLOUDGUARD_LAB_ACCOUNT_ID`. Before running any command below, copy `.env.example` to the
Git-ignored `.env.local` and fill in the three values. Then load the file into your shell:

```bash
cp .env.example .env.local   # once; then edit .env.local
set -a; . ./.env.local; set +a
```

**Phase 1 identities and account ownership** ([DECISIONS.md](DECISIONS.md) D-014 / D-013):

IAM Identity Center has four permission sets (home region `us-east-2`, verified on
2026-12-07 by read-only discovery):
- `AdministratorAccess` is assigned to a group in all three accounts.
- `CloudGuardOperator` (inline policy: assume the Security Packer execution role) is
  assigned to a group in Security only. The Management assignment that discovery found
  was removed on 2026-12-07 and verified read-only.
- `LabOperator` (`PowerUserAccess`) is assigned to a group in Lab.
- `CloudGuardReadOnly` (`SecurityAudit`) is assigned to the operator's user in all three
  accounts.

None has a permissions boundary.

| Account | Admin CLI profile → permission set | Operator CLI profile → permission set | Runs |
| --- | --- | --- | --- |
| Management | `cloudguard-admin` → `AdministratorAccess` | — | Organizations, SSO, billing and governance |
| Security | `security-admin` → `AdministratorAccess` | `security` → `CloudGuardOperator` | `terraform apply` of `packer-build/` + `wazuh-artifacts/`; routine `packer build` (assumes `cloud-secops-lab-packer-execution-role`) |
| Lab | `lab-admin` → `AdministratorAccess` | `lab` → `LabOperator` | `wazuh-runtime-identity/` (persistent IAM) and `wazuh-project/` (disposable runtime) |

The read-only profiles `cloudguard-readonly-mgmt`, `cloudguard-readonly-security`, and
`cloudguard-readonly-lab` map to `CloudGuardReadOnly` in Management, Security, and Lab.
Use them only for discovery and audit reads.

---

## M. Completed Phase 1 account migration (D-014 / D-018)

Steps 1–9 are complete. The Security build stack, Lab AMI share, Lab IAM identity, and
Security artifact infrastructure were verified in AWS. The earlier Lab launch and SSM smoke
test are operator-reported. Step 8 published and verified the Wazuh 4.14.7 artifacts.

```bash
# 1. Persistent Packer build infrastructure in Security — COMPLETE, live verified.
#    State: Security's S3 state bucket, default workspace, since 2026-12-21 (Phase 1 state
#    migration, root 4). It was the local security workspace until then.
AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/packer-build output

# 2. Security AMI ami-0c65176e77736e736 — available in us-east-2.
#    The bake and earlier smoke test are operator-reported. See section 1b for future builds.

# 3. Confirm the private AMI launch permission to Lab.  — LIVE VERIFIED
AWS_PROFILE=security aws ec2 describe-image-attribute --region us-east-2 \
  --image-id ami-0c65176e77736e736 --attribute launchPermission

# 4. From the Lab account, confirm Lab can see / launch the shared AMI + SSM smoke test:
#    — DONE (operator-reported)
AWS_PROFILE=lab-admin aws ec2 describe-images --region us-east-2 --image-ids ami-0c65176e77736e736

# 5. Management Packer retirement — COMPLETE (2026-11-22).
#    The locked destroy in account <MANAGEMENT_ACCOUNT_ID>, workspace default, removed 12 resources.
#    The default state is empty and the old AMI and snapshot were retained.

# 6. Persistent Lab runtime identity — COMPLETE (2026-11-22).
#    Lab account <LAB_ACCOUNT_ID>, workspace default. Five IAM resources verified.
#    Read the live outputs from its state, on the Lab S3 backend since 2026-12-17.
AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-runtime-identity output -raw wazuh_runtime_role_arn
AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-runtime-identity output -raw wazuh_runtime_instance_profile_name

# 7. Persistent Security artifact layer — COMPLETE (2026-11-22).
#    Security account <SECURITY_ACCOUNT_ID>, workspace default. Ten live resources verified.
#    Read the verified outputs. Step 8 populated the three repositories and bucket.
#    Its state is on Security's S3 backend since 2026-12-21 (Phase 1 state migration, root 3).
AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-artifacts output -raw ecr_registry
AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-artifacts output -json ecr_repository_urls
AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-artifacts output -raw artifact_bucket_name

# 8. Publish the Wazuh 4.14.7 image mirror (B2) and configuration bundle (B3).
#    COMPLETE (2026-11-30). Three ECR digests and 14 S3 object checksums verified.

# 9. Deploy the disposable Wazuh runtime in LAB, supplying step 6's instance-profile name and
#    step 7's registry/bucket outputs (D-017/D-018) — section 5. This is the LAST step; no
#    earlier root needs to be touched again. — DEPLOYED, VALIDATED, AND REMOVED (2026-12-03).
```

> **Terraform state.** Verify the AWS account with STS and pin the workspace independently.
> Every root here uses the `default` workspace on its account's S3 state bucket (D-026): the
> [Phase 1 state migration](#phase-1-state-migration) moved all four, the last two on
> 2026-12-21. Until root 4's migration, the Security Packer root used the local `security`
> workspace; never set `TF_WORKSPACE=security` for it. Both Security roots use
> `security-admin`, and the Lab identity root uses `lab-admin`. The migrations archived the
> roots' local state files and the retired Management state backups outside the repository: keep the archives
> until an encrypted backup in `manual-backups/` holds them (D-030). The historical Management AMI `ami-0b1bf8942dfc0daf1` and snapshot
> `snap-06190f206958fd70a` remain available for rollback. See the
> [state map](CURRENT_STATE.md#aws-accounts-workspaces-and-local-state) for exact paths.
>
> **Dependency order is one-directional (D-018):** `wazuh-runtime-identity` → `wazuh-artifacts`
> → `wazuh-project`. No root here is ever applied twice for a dependency reason — if you find
> yourself re-applying an earlier root to pick up a later root's output, something is wrong;
> see [CURRENT_STATE.md](CURRENT_STATE.md) → *Dependency order*.

---

## 1. Build the Wazuh base AMI (Packer) — Security infrastructure verified

### 1a. Provision the persistent Packer build infrastructure (one-time per account; bootstrap)

```bash
# Bootstrap: run this apply with the security-admin permission set (AdministratorAccess in
# Security — deliberate, one-off). It creates the build VPC/subnet/IGW/route/SG/instance
# profile AND the Packer execution role — the persistent role Packer uses thereafter.
terraform -chdir=terraform/packer-build fmt -check
# init: the S3 backend, as in terraform/packer-build/README.md ("Init after the migration").
# It uses the committed lock file (hashicorp/aws 6.57.1), without -upgrade.
terraform -chdir=terraform/packer-build validate
AWS_PROFILE=security-admin TF_WORKSPACE=default TF_VAR_expected_account_id="$CLOUDGUARD_SECURITY_ACCOUNT_ID" \
  terraform -chdir=terraform/packer-build apply
AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/packer-build output
```

- The persistent stack's state is in Security's S3 state bucket, key
  `packer-build/terraform.tfstate`, default workspace, since root 4 of the
  [Phase 1 state migration](#phase-1-state-migration) (2026-12-21). Before it, the stack was
  applied in the local `security` workspace. The account guard needs `TF_VAR_expected_account_id`: a
  plan or apply in any other account fails. Verify STS resolves to Security before running
  Terraform. Use `security-admin` for any authorized changes to this root.
- The execution role has **no** permission over its own IAM role or the build
  VPC/subnet/IGW/SG/route table (bootstrap boundary, D-013) — which is why the `apply`
  uses `security-admin`, not the execution role. Routine `packer build`s (step 1b) run as
  `security` and do **not** touch this root.
- This root is **persistent supporting infrastructure** — do **not** `terraform destroy` it
  as part of the Wazuh runtime deploy→test→validate→destroy cycle
  ([DECISIONS.md](DECISIONS.md) D-012). `prevent_destroy` on the build VPC, the subnet and
  the Packer execution role makes a destroy, or a change that replaces one of them, fail at
  plan time ([README](../terraform/packer-build/README.md)).
- Cost: VPC, subnet, Internet Gateway, route table, security group and IAM only — **no
  hourly or data-processing charge**. Cost is incurred only by the ephemeral builder Packer
  creates during a build.
- Non-overlapping CIDR: build VPC `10.10.0.0/24` vs. Wazuh runtime `10.0.0.0/16`.

### 1b. Build the AMI

Base credentials are a normal `security` (CloudGuardOperator) SSO session; Packer then
`assume_role`s the execution role for all AWS work. **Both** `PKR_VAR_packer_execution_role_arn`
and `PKR_VAR_lab_account_id` are required (no defaults).

```bash
aws sso login --profile security          # CloudGuardOperator in Security — no admin
cd packer

export PKR_VAR_packer_execution_role_arn="$(AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=../terraform/packer-build output -raw packer_execution_role_arn)"
export PKR_VAR_lab_account_id="${CLOUDGUARD_LAB_ACCOUNT_ID:?Load .env.local first}"

packer fmt -check .
packer init .        # installs github.com/hashicorp/amazon v1.8.2
packer validate .    # fails if either PKR_VAR_* is unset (any 12-digit value validates lab_account_id)
AWS_PROFILE=security packer build .
# resulting AMI name: cloud-secops-wazuh-<timestamp>; shared to the Lab account by launch permission (D-015)
```

The equivalent sequence ran end-to-end **in Management** on 2026-09-07 (before the AMI-share
config existed): assume-role → build-VPC/subnet/SG discovery → temp key pair + builder
launch → Session Manager port-forward tunnel → `install-wazuh-base.sh` → AMI register →
source instance terminated → temp key pair deleted. Evidence AMI: `ami-0b1bf8942dfc0daf1`
(`us-east-2`, **Management**) — historical validation evidence, not a config constant, not
the current Security AMI. The Security build has since exercised `ami_users` /
`snapshot_users`. The bake is operator-reported, and AWS reads on November 22, 2026 verified
the Lab share. No extra IAM action was recorded as needed. If a later build hits
`AccessDenied`, add **only** the denied action to the execution-role policy, per D-013 / D-015.

`packer_execution_role_arn` and `lab_account_id` have **no defaults** and **no AWS account
ID is committed** to the Packer config — the operator supplies the role ARN from the
Terraform output above and the Lab account id via `PKR_VAR_lab_account_id`. No keys or
usernames are embedded; the base credentials come entirely from `AWS_PROFILE=security` / an
active SSO session for the `security` permission set.

**How the builder is placed** ([packer/wazuh-ami.pkr.hcl](../packer/wazuh-ami.pkr.hcl)):
Packer first `assume_role`s `cloud-secops-lab-packer-execution-role` (session name
`cloudguard-packer-build`) from the operator's base credentials, then does all AWS work with
that role. It finds the build VPC / subnet / security group by **deterministic tag
filters** —
`tag:Project = cloud-secops-lab` + `tag:Purpose = packer-build` + a resource-specific
`tag:Name` (`cloud-secops-lab-packer-build-{vpc,subnet,sg}`). `subnet_filter` has **no**
`most_free`/`random`, so if a filter ever matched more than one resource the build
**aborts** instead of guessing. It attaches the
`cloud-secops-lab-packer-build-ssm-profile` instance profile, **explicitly** associates a
public IPv4 (egress only — the subnet does not auto-assign), reaches the builder through
**SSM Session Manager** (`ssh_interface = "session_manager"`; no inbound SSH; the SG has no
ingress) — the tunnel is opened with the **`AWS-StartPortForwardingSession`** document
(confirmed by the validated build) — and requires **IMDSv2**.

**Bake-script status** ([packer/scripts/install-wazuh-base.sh](../packer/scripts/install-wazuh-base.sh)):
a true bake-time provisioner (B1 fixed) — base packages, Docker Engine + Compose plugin,
AWS CLI v2, persisted `vm.max_map_count=262144`, Docker enabled at boot, `ubuntu` in the
`docker` group, SSM agent enable, verification block. **No** Wazuh application state
([DECISIONS.md](DECISIONS.md) D-011).

**Packer prerequisite status — all COMPLETE (2026-09-07):**

- **PB-1 / D-012 — COMPLETE.** Build network implemented, locally validated, `apply`-d, and
  exercised by a successful `packer build`. Tag filters resolve to exactly one resource each.
- **PB-2 — COMPLETE.** `.gitattributes` forces `*.sh` / `*.tftpl` / `*.tf` / `*.hcl` to LF;
  exercised by the build.
- **PB-3 — COMPLETE.** The base build confirmed `amazon-ssm-agent` present, enabled and
  active on Canonical Ubuntu 24.04 (the bake script enables it via
  `snap start --enable amazon-ssm-agent`, deb-unit fallback, hard-fail if absent — D-001).
- **PB-4 / D-013 — COMPLETE.** The least-privilege execution role
  ([terraform/packer-build/packer-execution-role.tf](../terraform/packer-build/packer-execution-role.tf))
  is applied; Packer assumes it via `assume_role` (required `packer_execution_role_arn` var
  from `terraform output`). The first build exposed exactly one missing entry —
  `ssm:StartSession` on `AWS-StartPortForwardingSession` — added narrowly; the subsequent
  build succeeded end-to-end. If the `amazon-ebs` config ever changes, re-derive the policy
  and add only the specific denied action/document one at a time — never `ec2:*` / `ssm:*` /
  all documents. The full action list is in
  [packer-execution-role.tf](../terraform/packer-build/packer-execution-role.tf). The image
  and snapshot attribute permissions are broader than the share requires. The planned fix is
  tracked for Phase 2A.3 (see [DECISIONS.md](DECISIONS.md) D-013).

---

## 2. Validate the AMI (smoke test)  — ✅ Done in Management (2026-09-07) and again in Security (operator-reported)

The Management-account AMI `ami-0b1bf8942dfc0daf1` was smoke-tested via a manual EC2 instance
reached over Session Manager and **validated** on 2026-09-07. Per the operator, this was
**repeated against the new Security-owned AMI** and the Lab-launched instance
(migration section M steps 2 and 4). Those smoke tests are operator-reported. AWS reads on
November 22, 2026 verified AMI availability and the Lab launch and snapshot permissions:

- AMI visible: `aws ec2 describe-images --owners self --filters 'Name=name,Values=cloud-secops-wazuh-*' --region us-east-2`
- On a throwaway instance, confirm: `docker --version`, `docker compose version`,
  `aws --version` (`aws-cli/2.*`); `sysctl -n vm.max_map_count` → `262144`;
  `systemctl is-enabled docker` → `enabled`; `systemctl is-active docker` → `active`;
  `snap services amazon-ssm-agent` enabled + active; `ubuntu` in the `docker` group;
  `/var/log/cloudguard-ami-build.txt` present with the expected build marker.
- Terminate the throwaway instance.

Management-account bake output (2026-09-07): Docker 29.8.0, Docker Compose v5.5.1, AWS CLI
v2.36.40, `vm.max_map_count=262144`. `var.wazuh_ami_id` in the runtime root has no default;
supply the **Security-owned, Lab-shared** AMI id at runtime-deploy time (step 5).

---

## Steps 3–5 — Security artifacts and Lab runtime deployment

> Migration steps 6–8 provide the verified Lab identity, Security grants, and artifacts.
> Use their outputs for the separately authorized Lab runtime deployment. The December 3,
> 2026 first boot verified the cross-account ECR pulls and S3 sync.

### 3. Stage the Wazuh configuration bundle

Run the local commands from the repository root on Linux or WSL. Staging uses Python
3.12+, Bash with GNU utilities, a Linux Docker Engine 29 with its containerd image store,
and Docker Compose 5.4+. GitHub and Docker Hub are used by staging to fetch the pinned tool
sources and generator image. The previews require no AWS profile.

```bash
python3 scripts/wazuh_artifacts.py mirror preview
python3 scripts/prepare_wazuh_bundle.py
python3 scripts/wazuh_artifacts.py bundle preview
python3 -m unittest discover -s scripts -p 'test_*.py' -v
sha256sum .cloudguard-build/bundle/manifest.sha256
```

The [Wazuh source tree](../wazuh/) derives from `wazuh-docker` `v4.14.7` commit
`adcc5b57d2f7edfcbe6c399272dc76fbdf12b623`. Preparation verifies the `linux/amd64`
generator image digest and the `v4.14.7` certificate-tool source and built script checksums.
It validates both Compose files and stages the allowlisted S3 files in
`.cloudguard-build/bundle/wazuh/`. The exact object keys and hashes are in the sibling
`manifest.sha256`. `SHA256SUMS` inside the payload is the checksum file the host uses.
Review and retain the staged bundle for publication. Preparation stops if that directory
already exists. Move it aside and review the new manifest if you intentionally rebuild.

To repeat the certificate test on a Linux filesystem with native ownership and modes,
copy the staged payload to a scratch directory. The test creates disposable private keys
in that directory. Use the exit trap to remove the scratch output.

```bash
scratch=$(mktemp -d)
trap 'sudo rm -rf -- "$scratch"' EXIT
cp -a .cloudguard-build/bundle/wazuh/. "$scratch/"
(
  cd "$scratch" && sha256sum --strict --check SHA256SUMS &&
  docker load --input offline/generator-image.tar.gz &&
  install -d -m 0700 config/wazuh_indexer_ssl_certs &&
  docker compose -f generate-indexer-certs.yml run --rm --pull never generator
)
```

The [runtime bootstrap](../terraform/wazuh-project/scripts/install-wazuh.sh.tftpl) syncs
`wazuh/` to `/opt/wazuh-docker/single-node/`, verifies checksums, pulls the three pinned ECR
images, and loads the generator archive. The Compose generator has no networking and
checks the CA chain, names, key pairs, owners and modes. First boot generates unique
passwords in root-owned `.runtime/` and creates the two required OpenSearch user hashes.
The manager image configures the dashboard API account and replaces the unused built-in
API account password. Cloud-init uses no shell tracing. Validate the saved file ownership
before any manual recovery. Inspect `docker compose config` with `--quiet` when credentials
are installed to avoid printing secret values.

### 4. Publish and verify in Security

The Wazuh `4.14.7` publication is complete. Use the verification commands below to
recheck the reviewed release. Any future publication requires its own authorization.
[Publication evidence](CURRENT_STATE.md#november-30-security-publication-evidence)

Publication uses AWS CLI v2 with conditional S3 `put-object` and SHA-256 checksum support,
plus Skopeo with `copy --preserve-digests`. Run from the same checkout containing the
reviewed bundle. The publisher confirms that `security-admin` resolves to Security
`<SECURITY_ACCOUNT_ID>` in `us-east-2`. Use a Security publisher principal with read and write
access to the three ECR repositories and the artifact prefix. Lab keeps its existing
pull and read grants.

Before requesting publication authorization, renew Security SSO if needed and run the
read-only destination checks. Confirm the caller is `<SECURITY_ACCOUNT_ID>`, each named repository
is `IMMUTABLE`, and the bucket has the expected owner and `us-east-2` location. Review the
listed image tags and S3 keys against the local previews before publication.

```bash
aws sso login --profile security-admin
: "${CLOUDGUARD_SECURITY_ACCOUNT_ID:?Load .env.local first}"
test "$(aws --profile security-admin --region us-east-2 sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
aws --profile security-admin --region us-east-2 ecr describe-repositories --registry-id "$CLOUDGUARD_SECURITY_ACCOUNT_ID" \
  --repository-names cloud-secops-lab/wazuh-manager cloud-secops-lab/wazuh-indexer cloud-secops-lab/wazuh-dashboard
for component in manager indexer dashboard; do
  aws --profile security-admin --region us-east-2 ecr list-images --registry-id "$CLOUDGUARD_SECURITY_ACCOUNT_ID" \
    --repository-name "cloud-secops-lab/wazuh-$component"
done
aws --profile security-admin --region us-east-2 s3api get-bucket-location \
  --bucket "cloud-secops-lab-artifacts-$CLOUDGUARD_SECURITY_ACCOUNT_ID" --expected-bucket-owner "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
aws --profile security-admin --region us-east-2 s3api list-objects-v2 --prefix wazuh/ \
  --bucket "cloud-secops-lab-artifacts-$CLOUDGUARD_SECURITY_ACCOUNT_ID" --expected-bucket-owner "$CLOUDGUARD_SECURITY_ACCOUNT_ID"
```

After explicit publication authorization, run these commands in order.

```bash
aws sso login --profile security-admin
python3 scripts/wazuh_artifacts.py mirror publish --profile security-admin
python3 scripts/wazuh_artifacts.py mirror verify --profile security-admin
python3 scripts/wazuh_artifacts.py bundle publish --profile security-admin
python3 scripts/wazuh_artifacts.py bundle verify --profile security-admin
```

The B2 workflow checks all destination tags before copying. It accepts matching tags,
stops on a conflict, verifies repository immutability before copying, and rehashes the
OCI manifest returned by ECR. The three `4.14.7` tags must match
[`images.json`](../wazuh/images.json). The B3 workflow checks the exact staged file set,
requires the expected bucket owner, uploads only missing objects under `wazuh/`, and
uploads `SHA256SUMS` last. It checks every SHA-256 and the final prefix contents.

If a transfer is interrupted, rerun with the same reviewed files. Matching images and
objects are reused. A guard failure requires investigating the caller, immutable tags,
prefix contents, or staged checksums. Save the failure output for review. The workflows
have no overwrite or delete operation. Record both verification results in the handoff
before requesting separate Lab runtime authorization.

The verified repository policies grant the Lab role `ecr:BatchGetImage`,
`ecr:GetDownloadUrlForLayer`, and `ecr:BatchCheckLayerAvailability`. The Lab role has its
own ECR token permission and uses these repository grants for pulls.

### 5. Review and deploy the Lab runtime

B2 and B3 publication is verified. The authorized December 3 Lab apply created 13
resources with zero changes and zero destructions. Keep the saved plan as deployment
evidence. [Lab deployment evidence](CURRENT_STATE.md#december-3-lab-runtime-deployment)

#### 5a. Prepare and review the Lab plan

Run this block after the plan review is authorized, from a checkout whose Phase 1 roots are
initialized on their S3 backends (each root's README): the outputs come from the S3 state.

```bash
aws sso login --profile lab-admin
(
  set -euo pipefail
  unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_SECURITY_TOKEN
  export AWS_PROFILE=lab-admin TF_WORKSPACE=default
  : "${CLOUDGUARD_LAB_ACCOUNT_ID:?Load .env.local first}"
  test "$(aws sts get-caller-identity --profile lab-admin --region us-east-2 --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"

  TF_VAR_wazuh_runtime_instance_profile_name="$(terraform -chdir=terraform/wazuh-runtime-identity output -raw wazuh_runtime_instance_profile_name)"
  TF_VAR_wazuh_ecr_registry="$(AWS_PROFILE=security-admin terraform -chdir=terraform/wazuh-artifacts output -raw ecr_registry)"
  TF_VAR_wazuh_artifact_bucket_name="$(AWS_PROFILE=security-admin terraform -chdir=terraform/wazuh-artifacts output -raw artifact_bucket_name)"
  export TF_VAR_wazuh_runtime_instance_profile_name TF_VAR_wazuh_ecr_registry TF_VAR_wazuh_artifact_bucket_name
  export TF_VAR_expected_account_id="$CLOUDGUARD_LAB_ACCOUNT_ID"   # provider account guard (2A.3)

  terraform -chdir=terraform/wazuh-project fmt -check
  terraform -chdir=terraform/wazuh-project init -input=false -lockfile=readonly
  terraform -chdir=terraform/wazuh-project validate
  mkdir -p .cloudguard-build
  plan_path="$PWD/.cloudguard-build/lab-runtime-$(date +%Y%m%d-%H%M%S).tfplan"
  terraform -chdir=terraform/wazuh-project plan -input=false -lock=true -lock-timeout=60s \
    -var 'aws_region=us-east-2' -var 'wazuh_ami_id=ami-0c65176e77736e736' -out="$plan_path"
  terraform -chdir=terraform/wazuh-project show -no-color "$plan_path"
  printf 'Saved plan at %s\n' "$plan_path"
)
```

Confirm the plan creates the disposable private VPC and subnet, route table and
association, S3 gateway and five interface endpoints, security groups, and one EC2 instance
with an encrypted `gp3` root volume. Confirm the shared AMI and existing instance profile
and check that the plan leaves the persistent roots and artifacts alone. Review the cost of
the instance, EBS volume, and interface endpoints before requesting apply authorization.
Check that the launch waits for the private route-table association and all interface
endpoints. The instance security group already depends on the S3 gateway endpoint.
Stop after reviewing the plan and keep the saved file outside Git.

#### 5b. Apply after separate authorization

For a future deployment, use its reviewed saved plan after separate apply authorization.
Recheck the Lab caller identity, use the same `default` workspace, and verify the plan
checksum and applicability. The December 3 plan has already been applied.
[December 3 plan path and checksum](CURRENT_STATE.md#december-3-runtime-planning-review)

```bash
# Set plan_path to the absolute saved plan path printed in step 5a.
AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-project apply "$plan_path"
```

This is the last apply in the dependency chain (D-018). Verify image pulls, S3 sync,
certificate generation, and Wazuh health during the runtime validation.

Notes:

- Runs in the **Lab** account (`lab-admin`, or a dedicated runtime execution role later).
- `var.wazuh_ami_id` has **no default** by design. Supply the **Security-owned AMI id that
  was shared to Lab** (section M steps 2–4) via `-var`, a git-ignored `terraform.tfvars`, or
  `TF_VAR_wazuh_ami_id`.
- `var.wazuh_runtime_instance_profile_name` (from `terraform/wazuh-runtime-identity/`) and
  `var.wazuh_ecr_registry` / `var.wazuh_artifact_bucket_name` (from `terraform/wazuh-artifacts/`)
  also have **no defaults** (D-017/D-018) — this root cannot be applied without them; none
  are guessed.
- State: the Lab S3 bucket, key `wazuh-project/terraform.tfstate`, since this root's
  [Phase 1 state migration](#root-2--terraformwazuh-project-lab) on 2026-12-21. The key has
  no object until the first state write, which is the next apply or the recovery drill. The
  former local files are archived outside the repository. A new checkout initializes with the
  [root README](../terraform/wazuh-project/README.md). Do not delete `.terraform/` or any
  state file between plan and destroy. Do not switch this root's Terraform workspace.
- `TF_VAR_expected_account_id` (Lab, from `.env.local`) is required. The provider refuses
  any other account.
- This root **owns none of**: the ECR repos, the S3 bucket (D-017 — `ecr.tf` / `storage.tf`
  removed), or the EC2 IAM role/profile (D-018 — `roles.tf` removed, moved to
  `terraform/wazuh-runtime-identity/`). The `stash@{0}` "preserve ecr comment changes" now
  targets a deleted file; it was left untouched and will conflict if popped, which is
  expected.
- **Hardening done (D-019):** dedicated security group (zero ingress; egress scoped to the
  VPC endpoints), no public IP, IMDSv2 required, encrypted `gp3` root volume (50 GB
  reference), and `instance_id` / `ssm_start_session_command` / `security_group_id` outputs.

---

## 6. Validate EC2 + SSM connectivity — verified on December 3

Use the Lab account (`<LAB_ACCOUNT_ID>`) and the runtime's `default` workspace.

```bash
export AWS_PROFILE=lab-admin
: "${CLOUDGUARD_LAB_ACCOUNT_ID:?Load .env.local first}"
test "$(aws sts get-caller-identity --query Account --output text)" = "$CLOUDGUARD_LAB_ACCOUNT_ID"
INSTANCE_ID=$(TF_WORKSPACE=default terraform -chdir=terraform/wazuh-project output -raw instance_id)
aws ec2 wait instance-status-ok --region us-east-2 --instance-ids "$INSTANCE_ID"

# Record the VPC and attached root volume IDs for teardown verification.
aws ec2 describe-instances --region us-east-2 --instance-ids "$INSTANCE_ID" \
  --query 'Reservations[].Instances[].[VpcId,RootDeviceName,BlockDeviceMappings[].Ebs.VolumeId,PublicIpAddress]'

# Repeat this scoped check until the instance reports Online.
aws ssm describe-instance-information --region us-east-2 \
  --filters "Key=InstanceIds,Values=$INSTANCE_ID" \
  --query 'InstanceInformationList[].[InstanceId,PingStatus,AgentVersion]' --output table
aws ssm start-session --region us-east-2 --target "$INSTANCE_ID"
```

On the instance, enter a root shell (`sudo -i`) and check first boot. Confirm the log
records successful S3 sync, ECR login and pinned pulls, offline certificate verification,
credential provisioning, and Compose startup. Use the recorded stage and attempt numbers
if bootstrap fails. Keep credential values out of the transcript and evidence.

```bash
cloud-init status --wait
grep -E '^(Starting S3 configuration sync|Starting ECR login|Login Succeeded|Verified the Wazuh certificate set and its permissions\.|Provisioned unique Wazuh credentials on this instance\.)$' \
  /var/log/wazuh-user-data.log
cd /opt/wazuh-docker/single-node
# .env.local stays on the workstation. Set CLOUDGUARD_SECURITY_ACCOUNT_ID in this root session first.
export ECR_REGISTRY="${CLOUDGUARD_SECURITY_ACCOUNT_ID:?Set the Security account ID in this session}.dkr.ecr.us-east-2.amazonaws.com" COMPOSE_DISABLE_ENV_FILE=1
sha256sum --strict --check SHA256SUMS
while IFS= read -r image; do
  docker image inspect --format '{{.Os}}/{{.Architecture}} {{.RepoDigests}}' "$image"
done < <(docker compose config --no-env-resolution --images)
stat -c '%a %U:%G %n' config/wazuh_indexer_ssl_certs/* .runtime .runtime/*
docker compose ps
```

---

## 7. SSM port-forward to the Wazuh dashboard

The operator verified browser access through this tunnel on December 3. Lab verified the
dashboard TLS listener on `127.0.0.1:443`. On future deployments, set `INSTANCE_ID` from
the runtime output in step 6. [Operator evidence](CURRENT_STATE.md#december-3-lab-runtime-deployment)

```bash
aws ssm start-session --profile lab-admin --region us-east-2 \
  --target "$INSTANCE_ID" \
  --document-name AWS-StartPortForwardingSession \
  --parameters '{"portNumber":["443"],"localPortNumber":["8443"]}'
# then browse https://localhost:8443  (lab-issued certificate)
```

Log in as `admin` using the instance-generated `INDEXER_PASSWORD` in
`/opt/wazuh-docker/single-node/.runtime/manager.env`. Use an authorized root session
with verified private handling for credential retrieval. Keep the value out of shell
history, transcripts, and evidence. Verify the port forward, sign-in, and Overview.

---

## 8. Wazuh health validation — host-side checks passed on December 3

From the root SSM shell in the Compose directory, check the manager processes, query
indexer health using its local admin certificate, and verify the dashboard's loopback
listener and TLS response.
[December 3 Lab health evidence](CURRENT_STATE.md#december-3-lab-runtime-deployment)

```bash
docker compose exec -T wazuh.manager /var/ossec/bin/wazuh-control status
indexer_ip=$(docker inspect --format '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' \
  "$(docker compose ps -q wazuh.indexer)")
certs=config/wazuh_indexer_ssl_certs
curl --fail --silent --show-error --resolve "wazuh.indexer:9200:$indexer_ip" \
  --cacert "$certs/root-ca.pem" --cert "$certs/admin.pem" --key "$certs/admin-key.pem" \
  'https://wazuh.indexer:9200/_cluster/health?wait_for_status=yellow&timeout=30s'
docker compose port wazuh.dashboard 5601
curl --fail --silent --show-error --resolve wazuh.dashboard:443:127.0.0.1 \
  --cacert "$certs/root-ca.pem" --output /dev/null https://wazuh.dashboard/
```

Confirm the single-node cluster is green or yellow without a timeout. Verify Manager API
connectivity from the Dashboard container using its configured service credential and TLS
certificate verification. Record only whether authentication and `GET /manager/status`
succeeded. The December 3 check returned HTTP `200` for both requests.

Capture screenshots/notes for portfolio evidence (Phase 6).

---

## 9. Platform validation — planned

Phase 2A will validate governance and authorization, Phase 2B will validate source delivery,
and Phases 3–6 will validate hybrid investigation, selective response, and workload release
and recovery. Test production remediation in Lab or QA and obtain explicit authorization
before production use. [Phase exit criteria](ROADMAP.md)

---

## 10. Terraform teardown — the Lab runtime only

The December 3 teardown plan was applied under separate authorization. Keep it as evidence.
Use the steps below to prepare and review a new plan for any future deployment.
[December 3 teardown results](CURRENT_STATE.md#december-3-lab-runtime-teardown-results)

Prepare the saved plan after deployment and validation. Verify `lab-admin` resolves to
`<LAB_ACCOUNT_ID>` and set `TF_WORKSPACE=default`. Export the four `TF_VAR` values from
step 5a: the three output-derived ones and `TF_VAR_expected_account_id`. Capture the runtime state addresses, VPC, instance, volume, endpoint,
and ENI IDs. Confirm the runtime state contains only the expected runtime resources and
record the read-only baseline of persistent states and resources in the handoff.

```bash
# Set destroy_plan to a new absolute path under the Git-ignored .cloudguard-build/.
AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-project \
  plan -destroy -input=false -lock=true -lock-timeout=60s \
  -var 'aws_region=us-east-2' -var 'wazuh_ami_id=ami-0c65176e77736e736' -out="$destroy_plan"
terraform -chdir=terraform/wazuh-project show -no-color "$destroy_plan"
sha256sum "$destroy_plan"
```

Review every proposed address and ID. The first runtime teardown must show 0 additions,
0 changes, and 13 deletions. Preserve the saved file and checksum. After separate
authorization, recheck the Lab caller, `default` workspace, unchanged state and configuration,
saved plan checksum, and applicable scope. Apply only the approved saved teardown plan.

```bash
AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-project \
  apply -input=false -lock=true -lock-timeout=60s "$destroy_plan"
```

> **Destroy the Lab runtime root only.** Keep organization and OU configuration,
> governance and IAM, centralized logging and retained data, required production monitoring,
> and production workloads outside this lifecycle (D-021). With D-016 the persistent artifact layer
> (`terraform/wazuh-artifacts/` — ECR + S3, Security account) is a **separate root/state**
> and is **not** destroyed here — published images and config **persist** between sessions
> by design. The Security Packer build root (`terraform/packer-build/`) also stays up
> (D-012). **Never** `terraform destroy` a Security root as part of the Lab validation
> cycle.
>
> Historical note: `terraform/wazuh-project/` used to define its own ECR repos and S3
> bucket. Those were **removed** (D-017) before this root was ever applied, so a normal
> `terraform destroy` here has nothing Lab-side ECR/S3 to worry about. If an **old** state
> file from before that removal is somehow still in play, check it for stray
> `aws_ecr_repository.*` / `aws_s3_bucket.wazuh_artifacts` entries before destroying and
> remove them from state / the account deliberately rather than relying on this destroy.

The real artifact bucket and ECR repos live in **Security**
(`terraform/wazuh-artifacts/`) and are never touched by this destroy.

---

## 11. Verify cleanup + cost

December 3 Lab cleanup passed. Persistent Lab and Security resources and Management
rollback artifacts were verified after teardown.
[Cleanup evidence](CURRENT_STATE.md#december-3-lab-runtime-teardown-results)

After teardown, recheck the Lab caller and confirm the instance has terminated and
runtime state has no resources. A terminated instance can remain visible temporarily in
EC2 inventory. Verify there are no surviving runtime endpoints, endpoint or instance ENIs,
root volume, EIPs, or Lab snapshots tied to that root volume.

Verify the persistent Lab IAM identity, Security Packer infrastructure, shared AMI and
backing snapshot, and hashes of persistent Terraform state and backups. Rerun `mirror verify`
and `bundle verify` from step 4 to confirm the persistent artifacts. The retired Management
AMI and snapshot are also outside the teardown scope.

```bash
# Set VPC_ID and ROOT_VOLUME_ID from the values recorded in step 6.
aws ec2 describe-vpcs --region us-east-2 --filters "Name=vpc-id,Values=$VPC_ID" \
  --query 'Vpcs[].VpcId' --output text

aws ec2 describe-instances --region us-east-2 \
  --filters 'Name=tag:Name,Values=cloud-secops-lab-wazuh' 'Name=instance-state-name,Values=pending,running,stopping,stopped' \
  --query 'Reservations[].Instances[].[InstanceId,State.Name]' --output text

aws ec2 describe-vpc-endpoints --region us-east-2 \
  --filters "Name=vpc-id,Values=$VPC_ID" \
  --query 'VpcEndpoints[].VpcEndpointId' --output text
aws ec2 describe-network-interfaces --region us-east-2 \
  --filters "Name=vpc-id,Values=$VPC_ID" \
  --query 'NetworkInterfaces[].NetworkInterfaceId' --output text

# Expect InvalidVolume.NotFound after runtime teardown.
aws ec2 describe-volumes --region us-east-2 --volume-ids "$ROOT_VOLUME_ID"
aws ec2 describe-snapshots --region us-east-2 --owner-ids self \
  --filters "Name=volume-id,Values=$ROOT_VOLUME_ID" \
  --query 'Snapshots[].SnapshotId' --output text
TF_WORKSPACE=default terraform -chdir=terraform/wazuh-project state list
```

Verify that EC2, `gp3`, and the five interface endpoints stop accruing runtime charges after
teardown. Allow for metering lag, partial endpoint hours, and previously incurred requests
and PrivateLink data processing. SSM history may retain metadata after the instance is gone.

The **Security and Lab-identity** roots carry **no hourly cost**: `terraform/packer-build/`
is VPC / subnet / IGW / route table / SG / IAM only; `terraform/wazuh-artifacts/` is ECR
repos + an S3 bucket (storage only); `terraform/wazuh-runtime-identity/` is IAM only.
Published ECR images, S3 objects, and retained snapshots continue to incur their own storage
charges and persist across runtime teardowns (D-016). Future FinOps reviews will track member
account and environment costs in Cost Explorer, check AWS Budgets routing, and monitor
telemetry ingestion, retention, and Athena usage. [Cost philosophy](PROJECT_CHARTER.md#9-cost-philosophy)

---

## Quick reference

| What | Where / value |
| --- | --- |
| Terraform root — Packer build network (persistent, **Security**, D-012/D-014) | [terraform/packer-build/](../terraform/packer-build/) — `security-admin` to apply — **live verified**. State: the S3 backend's `default` workspace, since root 4 of the [Phase 1 state migration](#phase-1-state-migration) (2026-12-21). It was the local `security` workspace. |
| Terraform root — Lab runtime IAM identity (persistent, **Lab**, D-018) | [terraform/wazuh-runtime-identity/](../terraform/wazuh-runtime-identity/) — **applied and verified** in Lab workspace `default` |
| Terraform root — ECR + S3 artifact layer + cross-account policies (persistent, **Security**, D-016/D-018) | [terraform/wazuh-artifacts/](../terraform/wazuh-artifacts/) — **applied and verified** in Security's `default` workspace. Three images and 14 objects are published and verified. State: the S3 backend, since root 3 of the [Phase 1 state migration](#phase-1-state-migration) (2026-12-21). |
| Terraform root — Wazuh runtime (disposable, **Lab**, D-006/D-014/D-017/D-019) | [terraform/wazuh-project/](../terraform/wazuh-project/) — **deployed, validated, and removed** in Lab `default`. Consumes the existing IAM instance profile, ECR registry, and S3 bucket via explicit inputs. |
| Packer build (golden AMI, **Security**; shared to Lab per D-015) | [packer/](../packer/) — `security` profile; `PKR_VAR_packer_execution_role_arn` + `PKR_VAR_lab_account_id` required — **AMI availability and Lab share verified**. The bake and Lab smoke test are operator-reported. |
| Runtime bootstrap (user-data) | [terraform/wazuh-project/scripts/install-wazuh.sh.tftpl](../terraform/wazuh-project/scripts/install-wazuh.sh.tftpl) — ECR registry now comes from `${ecr_registry}` (Terraform), not `aws sts get-caller-identity` (D-017) |
| Region | `us-east-2` (all roots) |
| Runtime VPC CIDR | `10.0.0.0/16` · subnet `10.0.1.0/24` (Lab) · build VPC `10.10.0.0/24` (Security) |
| Artifact bucket | `cloud-secops-lab-artifacts-<SECURITY_ACCOUNT_ID>` (from `wazuh-artifacts` output `artifact_bucket_name`) |
| ECR registry hostname | `<SECURITY_ACCOUNT_ID>.dkr.ecr.us-east-2.amazonaws.com` (from `wazuh-artifacts` output `ecr_registry`) |
| Cross-account grant | `wazuh-artifacts` `var.lab_runtime_role_arn` (required) — single apply, see section M steps 6–7 |
| Wazuh version | **4.14.7** (D-009) |
| Migration | section **M** above |
| Hard blockers / gaps / open decisions | [CURRENT_STATE.md](CURRENT_STATE.md) |
