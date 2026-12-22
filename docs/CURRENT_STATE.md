# CloudGuard — Current State (Development Handoff)

> **This is the primary handoff document.** Read it immediately after
> [PROJECT_CHARTER.md](PROJECT_CHARTER.md), then verify it against actual code and
> `git status` before doing anything.
>
> Update rule: anyone who performs a **substantial** development task must update this
> file before finishing. See [../AGENTS.md](../AGENTS.md).

---

## Snapshot

| Field | Value |
| --- | --- |
| Last updated | 2026-12-21 |
| Latest work | [Desktop decommission completed](#desktop-decommission-completed-2026-12-21) (2026-12-21 PT, 2026-12-22 UTC): **no task needs a specific workstation.** The final backup, `cloudguard-decommission-backup-20261222T034605Z.tar.gz.gpg` (365 files, `c7124e81…`), was made by `tar` piped into `gpg` with no plaintext on disk, verified by decrypting and listing it, and uploaded to `manual-backups/` (`upload verified`). It also holds a plaintext copy of the 2026-12-06 backup found on the desktop, so that backup's contents are recovered. The desktop's plaintext state, archives, saved plans, evidence, `.cloudguard-build/`, `stash@{0}` and local `.gpg` copies are deleted; only `.env.local` and `backend.*.hcl` remain there. The same change adds [WORKSTATION_SETUP.md](WORKSTATION_SETUP.md) (macOS arm64 and Ubuntu/WSL, with the B1 and B2 acceptance test) and `scripts/check_workstation.sh`, and makes the RUNBOOK's gpg procedure explicit. The Apple Silicon check found the B2 mirror and the B3 generator image already pinned to `linux/amd64`; no code change. The [acceptance run](#workstation-parity-acceptance-run) passed on the macOS arm64 laptop (2026-12-21 PT): `check_workstation.sh --aws` all passed after Packer and skopeo were installed, four `lockcheck PASS`, and no-change plans on the three Phase 1 roots that have state. Before it, [Phase 1 state migration, roots 3 and 4 migrated and verified](#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21) (2026-12-21 PT, 2026-12-22 UTC): `terraform/wazuh-artifacts` and `terraform/packer-build` (Security) now use Security's S3 state bucket, so **the Phase 1 state migration is complete: all four Phase 1 roots are on S3**, and they no longer need the desktop. Both roots ran in one session after one backup, verified and uploaded to `manual-backups/`. Each plan after the migration shows no changes. Root 4's plan ran in the default workspace, the only one on its S3 backend, after step 1b promoted the `security` workspace state and archived the retired Management files. The run found that Terraform writes the `.backup` with its own `terraform_version`, so root 4's `.backup` isn't byte-identical to its 1.16.2 original; the RUNBOOK's step 5 expectation is fixed. Before it, [roots 3 and 4 prepared](#phase-1-state-migration-roots-3-and-4-prepared-2026-12-21) (2026-12-21, code PR `d0ddf10`): the account guard, `backend.tf`, `required_version >= 1.10`, `prevent_destroy` (the ECR repositories and the artifact bucket; the build VPC, the subnet and the Packer execution role), a README per root and the RUNBOOK blocks. [D-030](DECISIONS.md#d-030--encrypted-manual-state-backups-in-securitys-state-bucket) keeps the encrypted state backups in Security's state bucket under `manual-backups/`. Before it, [Phase 1 state migration, root 2 migrated and verified](#phase-1-state-migration-root-2-migrated-and-verified-2026-12-21) (2026-12-21 UTC): `terraform/wazuh-project` (Lab) now uses the Lab S3 bucket. Its state was empty, so Terraform copied nothing, as predicted, and the key has no object yet. The success check, step 4b (empty state read through S3, `validate`, `lockcheck`), passed. Both Lab roots are on S3, so the 2A.7 apply's precondition "Lab Phase 1 roots migrated" is met. The run found that bash history expansion can break a pasted block: a `!` made bash drop the start of 4b's first run, which printed a false `4b PASS` before the rerun. Every RUNBOOK step 0a now starts with `set +H`. The backup prerequisite now selects `-name '*.tfstate*'` and includes `~/cloudguard-state-archive`. The run's backup is verified and, since D-030, uploaded to `manual-backups/`. The code PR the same day added the account guard, `backend.tf`, `required_version >= 1.10` and a root README, with no `prevent_destroy`, because this is the disposable runtime (D-006). The architect moved the root up to root 2 that day and restated the [2A.7 design](designs/2A7-scp-baseline.md)'s R-6 and its 7.1 precondition for it: the S3 backend and step 4b passed, not a no-change plan. Before it, [Phase 1 state migration, root 1 migrated and verified](#phase-1-state-migration-root-1-migrated-and-verified-2026-12-17) (2026-12-17 UTC): `terraform/wazuh-runtime-identity` (Lab) now keeps its state in the Lab S3 bucket. The plan after the migration shows no changes. The code adds the account guard, `backend.tf`, `required_version >= 1.10`, and `prevent_destroy` on the role and instance profile. The run found that Terraform 1.17.2 gives the S3 copy a new lineage at serial 1, so the [RUNBOOK](RUNBOOK.md#phase-1-state-migration)'s steps 4a and 6d now check content. It also found the desktop's Terraform had been a self-updating snap, at 1.17.3 since 2026-12-11; no state was written by it, and it was replaced with HashiCorp's 1.17.2 ([HCSEC section](#hcsec-2026-64-response-2026-12-07)). Before it, the [Phase 2A.7 SCP design accepted](#phase-2a7-scp-design-accepted-2026-12-16) (2026-12-16, design only, nothing applied): [design](designs/2A7-scp-baseline.md) and [D-029](DECISIONS.md#d-029--baseline-scps-2a7) **Accepted** after the architect's review the same day, which decided all ten review questions. Three deny-only SCPs for the Sandbox OU: baseline, Region `us-east-2`, and member root long-term credentials. They would live in a new Management root, `terraform/organization/scps/`. Before it, the [2A.6 apply](#phase-2a6-root-access-and-break-glass-applied-2026-12-09) (2026-12-09, D-028 Accepted), the macOS workstation test fix (PR #15), and the `darwin_arm64` provider hash (PR #16). |
| Git closeout | `main` is `0b0db4b`, which merged PR #20 (`feat/2a3-migrate-security-roots`: roots 3 and 4's code `d0ddf10` and their run record `c3f19e9`). The branch `chore/workstation-parity` (PR #21), from `0b0db4b`, holds the decommission record and the workstation parity change `b9fa43a` (pushed), and the acceptance run record (local, not pushed). Before PR #20: `43260f4`, which merged PR #19 (`feat/2a3-migrate-wazuh-project`: root 2's code `b952505`, then its run record and RUNBOOK fixes `b554785`). Before it, PR #18 (root 1, `e5b373a`). |
| Phase status | **Phase 0 complete. Phase 1 complete. Phase 2A in progress: 2A.1–2A.6 complete (the 2A.3 gate is met; 2A.4 applied 2026-12-08; 2A.5 applied 2026-12-08; 2A.6 applied 2026-12-09, D-028 Accepted). 2A.7 design accepted (D-029 Accepted, 2026-12-16, architect review); nothing applied. The 2A.3 follow-up Phase 1 state migration is complete (all four roots on S3, 2026-12-21), and so is the desktop decommission (2026-12-21 PT): no task needs a specific workstation. The other 2A.3 follow-ups and the 2A.4 `app-logging` retirement stay open, each separately authorized.** |
| Accounts | Management stays at the organization root. Security is in the Security OU and Lab in the Sandbox OU (D-023, applied 2026-12-08). The Workloads OU, with NonProduction and Production under it, is empty. The SCP policy type is enabled with only `FullAWSAccess` attached; there are no custom SCPs. `OrganizationAccountAccessRole` in Security and Lab is trusted only by the Management SSO administrator and the reserved `CloudGuardBreakGlass` role (D-028, 2026-12-09). Development, QA, and Production are approved target accounts awaiting provisioning (D-020, 2A.8). |
| Phase 1 evidence | December 3 deploy, validation, and runtime-only teardown passed. Lab runtime is removed and its IAM identity persists. Security build resources, AMI and snapshot, three ECR digests, and 14 S3 checksums were reverified. Management rollback AMI and snapshot were retained and reverified. The December 7 discovery reconfirmed the Security and Lab persistent resources and the absence of the runtime. |
| Next task | [The 2A.7 code PR](#exact-next-logical-task), `terraform/organization/scps/`, after its prerequisite, the read-only [operator checks](designs/2A7-scp-baseline.md#8-operator-checks) OC-1 to OC-9, which aren't recorded yet. **Then** the recovery drill on `wazuh-project` (2A.3 follow-up), separately authorized. Both run on any workstation set up per [WORKSTATION_SETUP.md](WORKSTATION_SETUP.md). The desktop decommission is complete ([record](#desktop-decommission-completed-2026-12-21)). The 2A.7 apply's migration precondition is met; the apply still waits for the code PR. See [Do NOT work on yet](#do-not-work-on-yet). |

### Resume on any workstation

Use any workstation set up per [WORKSTATION_SETUP.md](WORKSTATION_SETUP.md): macOS arm64 or
Ubuntu/WSL. Clone the repository, follow [AGENTS.md](../AGENTS.md), and verify the branch and
`git status` before any change. No task needs a specific machine:
- All Terraform state is in the D-026 S3 backends. Init each root from its README.
- The encrypted manual backups are in `manual-backups/` in Security's state bucket (D-030),
  and no workstation keeps a copy. The passphrase is in the operator's vault.
- A workstation holds only the checkout and its Git-ignored local files: `.env.local` and
  `terraform/bootstrap/state-backend/backend.<account>.hcl`. Both are regenerated per
  [WORKSTATION_SETUP section 6](WORKSTATION_SETUP.md#6-local-files-envlocal-and-backendaccounthcl).
- `scripts/check_workstation.sh` checks the setup (read-only, no AWS unless `--aws`).

The Python unit tests pass on macOS too: `test_staged_bundle_rejects_extra_files_and_tampered_payload`
resolves its temp directory, because macOS puts it under `/var`, a symlink to `/private/var`
(2026-12-15).

### Workstation parity acceptance run

**Passed, 2026-12-21 PT, on the macOS arm64 laptop**, from `chore/workstation-parity`. This is
[WORKSTATION_SETUP's B1 and B2](WORKSTATION_SETUP.md#acceptance-test-b1-and-b2). Account IDs
are masked to their last 4 digits. No AWS resource was created, changed or destroyed.

**B1: the workstation, the profiles and the lock files.**
- **First `scripts/check_workstation.sh --aws` run:** 2 FAIL, `packer` and `skopeo` not on
  `PATH`. Fixed:
  - Packer 1.16.0 from HashiCorp's release zip (`packer_1.16.0_darwin_arm64.zip: OK`,
    SHA-256 checked) to `/usr/local/bin`
  - the Amazon plugin v1.8.2 with `packer init` (no `-upgrade`)
  - skopeo 1.25.2 from Homebrew, which also updated `gnupg` 2.5.24_1 to 2.5.24_2 as a
    dependency
- **Rerun:** `check_workstation: all checks passed`:
  - terraform 1.17.2, not a snap or Homebrew install; packer 1.16.0 and plugin 1.8.2
  - python 3.12.16, checkov 3.4.14, tflint 0.66.0, gitleaks 8.30.1
  - aws-cli 2.43.3, session-manager-plugin 1.2.896, jq 1.7.1, gh 2.107.0, git 2.56.1,
    shellcheck 0.12.0, skopeo 1.25.2
  - bash 5.3; GNU `date`, `stat` and `sha256sum`
  - `.env.local` and the three `backend.*.hcl` present and Git-ignored; no `*.tfstate*`
    outside `.terraform/`; Git identity set
  - all 8 profiles resolve to the expected accounts: Management, Security `…1976`, Lab
    `…1626`
- **Init:** all four Phase 1 roots initialized on S3 with `init -reconfigure`. No local state
  file in the checkout. `wazuh-project`'s key is absent, with no versions or delete markers.
- **`lockcheck PASS`** for all four roots; `git status` clean.

**B2: no-change plans.**
- `wazuh-runtime-identity`: `No changes.`, exit code 0.
- `wazuh-project`: `state list` 0 addresses (`No state file was found!`, expected: no S3
  object until the first deploy); `validate`: `Success!`.
- `wazuh-artifacts`: `No changes.`, exit code 0.
- `packer-build`: `No changes.`, exit code 0.
- `B2 PASS: the laptop reads and plans every Phase 1 root`.

**Finding:** a new macOS Terminal window is zsh in the home folder. Every session starts with
`cd ~/code/cloud-secops-lab && bash`, then `set +H` and loading `.env.local`.
WORKSTATION_SETUP now says so at the top.

### Desktop decommission completed (2026-12-21)

**Complete. No task needs a specific workstation.** The operator ran the
[checklist](#desktop-decommission-checklist-follow-up-after-roots-3-and-4-merge) on the
desktop (WSL) on 2026-12-21 PT (2026-12-22 UTC), after PR #20 merged (`0b0db4b`). Account IDs
are masked to their last 4 digits. The upload was the only AWS write. No AWS resource was
created, changed or destroyed.

**Inventory beyond the checklist.**
- `~/cloudguard-evidence` (2026-12-08).
- `~/cloudguard-state-2026-12-06.tar.gz`: an **unencrypted** copy of the 2026-12-06 backup,
  77 entries, readable. It is the plaintext of the 2026-12-06 `.gpg`, whose passphrase
  wasn't retained. So that backup's contents are recovered.

**Final backup.** `cloudguard-decommission-backup-20261222T034605Z.tar.gz.gpg`: 365 files,
297107143 bytes, SHA-256 `c7124e81…`.
- Made by `tar` piped straight into `gpg`, with no plaintext on disk. Decrypting and listing
  it matched all 365 files.
- Contents:
  - `~/cloudguard-state-archive`: the archives of all four Phase 1 roots
  - `~/cloudguard-discovery-raw`: the 2A.1 raw output
  - `~/cloudguard-evidence`
  - the 2026-12-06 plaintext tarball
  - `.cloudguard-build/` (142M): the B3 bundle, and the 2026-12-03 Lab runtime plan and
    destroy records with their `.tfplan` files
  - `terraform/packer-build/packer-build.tfplan` and `security-packer.tfplan`
  - `.env.local` and `backend.{lab,management,security}.hcl`
  - a staging folder: `stash@{0}` as a patch ("preserve ecr comment changes", which modified
    the removed `terraform/wazuh-project/ecr.tf`), the stash list, and the 2026-12-06 listing
- **Off-machine copy:** uploaded to `manual-backups/` in Security's state bucket
  (`cloudguard-tfstate-…1976`) as `security-admin`, SSE-S3 (`AES256`). Size and streamed
  SHA-256 matched: `upload verified`
  ([D-030](DECISIONS.md#d-030--encrypted-manual-state-backups-in-securitys-state-bucket)).

`manual-backups/` now holds four objects:

| Backup (UTC timestamp) | Bytes |
| --- | --- |
| `20261217T050024Z`, the 2026-12-17 baseline | 148517490 |
| `20261221T202613Z`, root 2's | 148518877 |
| `20261222T000244Z`, roots 3 and 4's | 148527978 |
| decommission `20261222T034605Z` | 297107143 |

**Deleted from the desktop,** after a check that nothing had changed since the backup:
- `~/cloudguard-state-archive`, `~/cloudguard-discovery-raw` and `~/cloudguard-evidence`
- the 2026-12-06 `.tar.gz` and `.gpg`
- `.cloudguard-build/`
- both `terraform/packer-build/*.tfplan` files
- `stash@{0}`, dropped: its patch is in the backup
- the four local `.gpg` backups, each re-checked against its S3 copy first

**Kept on the desktop:** `.env.local` and `backend.*.hcl` only. They are Git-ignored, and any
workstation regenerates them.

**Checklist decisions.**
- **`stash@{0}` (item 4):** not committed. It changed only a comment in a file D-017
  removed. Its patch is in the backup.
- **`.cloudguard-build/` (item 5):** deleted after the backup. The B3 bundle can be staged
  again by `scripts/prepare_wazuh_bundle.py` from pinned, checksum-verified inputs, and the
  published copy is the verified `wazuh/` prefix in Security's artifact bucket. The
  2026-12-03 plan and destroy records are evidence that can't be regenerated: their only
  copy is now the decommission backup.

### Phase 1 state migration, roots 3 and 4 migrated and verified (2026-12-21)

**Migrated and verified. The Phase 1 state migration is complete: all four Phase 1 roots are
on the D-026 S3 backends.** `terraform/wazuh-artifacts` (root 3) and `terraform/packer-build`
(root 4), both Security, now use Security's state bucket, keys
`wazuh-artifacts/terraform.tfstate` and `packer-build/terraform.tfstate`. The operator ran the
[RUNBOOK blocks](RUNBOOK.md#roots-3-and-4--the-security-roots-one-pr-and-one-session) in one
session after one backup, from `feat/2a3-migrate-security-roots` at `d0ddf10`, on the desktop
(WSL), with Terraform 1.17.2, on 2026-12-21 PT (2026-12-22 UTC). Every AWS step ran as
`security-admin`. Root 3's 4b also read root 1's output `wazuh_runtime_role_arn` as
`lab-admin`, through the `labrole` helper. After each migration, `terraform plan` shows **no
changes**. Root 4's plan ran in the default workspace, the only one on its S3 backend. No AWS
resource was created, changed or destroyed.

**The Phase 1 roots no longer need the desktop.** Their state is in S3, so any checkout with
`.env.local`, the Git-ignored `backend.<account>.hcl` files, the SSO profiles and Terraform
1.17.2 can init each root from its README. The desktop then still held the former local state in
`~/cloudguard-state-archive`, the saved plans and the other plaintext copies; the
[decommission](#desktop-decommission-completed-2026-12-21) moved them into the final backup
and deleted them.

**Run evidence.** Account IDs are masked to their last 4 digits.
- **Backup.** `cloudguard-state-backup-20261222T000244Z.tar.gz.gpg`, 148527978 bytes, SHA-256
  `e3ec3408…`, made before the run.
  - Decrypting and listing it verified it. It includes
    `terraform/packer-build/terraform.tfstate.pre-management-retirement.backup`, which the
    2026-12-21 backup's file pattern had missed.
  - **Off-machine copy:** uploaded to `manual-backups/` in Security's state bucket
    (`cloudguard-tfstate-…1976`) with SSE-S3 (`AES256`). The block printed `upload verified`
    after comparing the streamed SHA-256 and the size
    ([D-030](DECISIONS.md#d-030--encrypted-manual-state-backups-in-securitys-state-bucket)).
  - A repeat upload was refused by the block's never-overwrite guard, as intended.

**Root 3, `terraform/wazuh-artifacts`** (key `wazuh-artifacts/terraform.tfstate`):
- **Step 0c.** `OK` at `d0ddf10`.
- **Step 1, pre-flight.** `terraform.tfstate`: serial 11, lineage
  `e85d3c4a-bb9a-2332-f560-b6858a12aea9`, 7 entries, 11 instances, 10 managed, 5 outputs,
  `terraform_version` 1.17.2, SHA-256 `414ec80dbab5497d…`.
  - The seven expected addresses: `aws_ecr_repository.wazuh (3)`,
    `aws_ecr_repository_policy.lab_pull (3)`, and `data.aws_caller_identity.current`,
    `aws_s3_bucket.wazuh_artifacts`, `aws_s3_bucket_policy.wazuh_artifacts`,
    `aws_s3_bucket_public_access_block.wazuh_artifacts` and
    `aws_s3_bucket_server_side_encryption_configuration.wazuh_artifacts`, each `(1)`.
  - S3 key: `404`, 0 versions, 0 delete markers.
- **Step 2, migrate,** at 2026-12-22T00:13:05Z. The prompt said
  `No existing state was found in the newly configured "s3" backend`; answered `yes`.
  `hashicorp/aws` 6.57.1 from the lock file.
- **Step 3.** `lockcheck PASS`, 0 new hashes.
- **Step 4a.** The S3 object: version `vngudBYutL3CGiiDfjMznULshPzJsJSh`, `AES256`, 18663
  bytes. Serial 1, new lineage `01e56af3-c451-a885-c327-97dfc9679288`, 7 resources. Resources
  and outputs identical to the pre-migration copy's (`jq -S`), `8a0be944a46a3b78…`. `4a PASS`.
- **Step 4b.** `No changes.`, plan exit code 0. This is the success check.
- **Step 5.** Moved to `$ARCHIVE/after-migration/`:
  - `terraform.tfstate`: 0 bytes, `e3b0c442…`
  - `terraform.tfstate.backup`: 18664 bytes, serial 11, lineage `e85d3c4a…`, SHA-256
    `414ec80d…`. Byte-identical to the pre-migration copy.

  `state list` from S3: 11 of 11.

**Root 4, `terraform/packer-build`** (key `packer-build/terraform.tfstate`):
- **Step 0c.** `OK` at `d0ddf10`, workspace `security`.
- **Step 1, pre-flight, both workspaces.** All five files were copied byte for byte to
  `$ARCHIVE/pre-migration/`.
  - `default` `terraform.tfstate`, the retired Management state: serial 29, lineage
    `71d0413e-1f34-2a2c-3db8-44e2ccb8ae7c`, 0 resources, 0 outputs, `terraform_version`
    1.17.2, 182 bytes, SHA-256 `60df46b5…`.
  - `default` `terraform.tfstate.backup`: serial 13, the same lineage, 12 managed, 7
    outputs, `terraform_version` 1.16.1, 24021 bytes, `08684ce1…`.
  - `terraform.tfstate.pre-management-retirement.backup`: serial 15, the same lineage, 12
    managed, 7 outputs, `terraform_version` 1.17.2, 26657 bytes, `d43dcd00…`.
  - `security` `terraform.tfstate.d/security/terraform.tfstate`: serial 13, lineage
    `002160d4-52b5-1fce-b68c-667d40490885`, 13 entries, 13 instances, 12 managed, 7 outputs,
    `terraform_version` 1.16.2, 24328 bytes, `e01cc53b…`. The thirteen expected addresses,
    each `(1)`.
  - `.terraform/environment` (`security`): `5d2d3ceb…`.
  - S3 key: `404`, 0 versions, 0 delete markers.
- **Step 1b, promote.** The three `default` files moved to `$ARCHIVE/default-workspace/`
  (182, 24021 and 26657 bytes). The `security` state was copied to `terraform.tfstate`, `cmp`
  identical. `terraform.tfstate.d/` and `.terraform/environment` moved into the archive.
  `workspace: default`, lineage `002160d4…`, 13 entries. `1b PASS`.
- **Step 2, migrate,** at 2026-12-22T00:21:35Z. The same
  `No existing state was found in the newly configured "s3" backend` prompt, with no question
  about workspaces; answered `yes`.
- **Step 3.** `lockcheck PASS`, 0 new hashes.
- **Step 4a.** The S3 object: version `nc9HroBs.SiA0d0knagpMd0zdfRgekh9`, `AES256`, 24327
  bytes. Serial 1, new lineage `37694644-68c5-7a68-5bc0-48e25294c6f1`, 13 resources.
  Resources and outputs identical to the `security` state's copy (`jq -S`),
  `5c6afbcd6f933e42…`. `4a PASS`.
- **Step 4b.** `workspace: default`; workspaces on the S3 backend: `default` only.
  `No changes.`, plan exit code 0. This is the success check.
- **Step 5.** Moved to `$ARCHIVE/after-migration/`:
  - `terraform.tfstate`: 0 bytes
  - `terraform.tfstate.backup`: 24328 bytes, serial 13, lineage `002160d4…`, 13 resources

  No state file is left in the root. In `SHA256SUMS`, each `default-workspace/` file equals
  its `pre-migration/` copy, and the archived `terraform.tfstate.d/security/terraform.tfstate`
  equals its `pre-migration/` copy (`e01cc53b…`). `state list` from S3: 13 of 13.

**Step 6** was not run for either root, and wasn't needed.

**Findings.**
- **Root 4's `.backup` isn't byte-identical to the state it replaced.**
  `after-migration/terraform.tfstate.backup` has SHA-256 `2b287f34…`, not `e01cc53b…`.
  - Terraform writes the `.backup` itself and stamps its own `terraform_version`. 1.16.2
    became 1.17.2, the same length, so the size didn't change. The operator's check
    confirmed that the two files are identical apart from `terraform_version`.
  - Root 3's state was already written by 1.17.2, so its `.backup` matched byte for byte, as
    root 1's did.
  - The byte-exact original is `pre-migration/terraform.tfstate.d/security/terraform.tfstate`.
    The archived `terraform.tfstate.d/` holds an identical copy.
  - The RUNBOOK's root 4 step 5 expected the same SHA-256. That expectation is fixed (below).
- **Both S3 objects are 1 byte smaller than the local file:** 18663 against 18664 bytes, and
  24327 against 24328. Step 4a compares content with `jq -S`, not bytes, so the check holds.
  A likely cause, not verified: the serial has one digit fewer (11 and 13 became 1). Root 1's
  serial went from 6 to 1, and its object kept the local size, 7137 bytes.

**RUNBOOK fixes from the run** (in the record commit):
- **Root 4 step 5** now expects `after-migration/terraform.tfstate.backup` to match the
  `security` state apart from `terraform_version` when an older Terraform wrote that state,
  and names `pre-migration/` as the byte-exact copy.
- **The per-root procedure's** note on what `init -migrate-state` does to the local files
  says the same.
- **Status lines:** the migration's status and order, the table of roots, the roots 3 and 4
  section, sections 0, M, 1a and 5a, and the quick reference.

**Documents updated with the record:**
- both root READMEs' status, and `packer-build`'s workspace row
- [ARCHITECTURE](ARCHITECTURE.md): the Phase 1 note on the `security` workspace, the "Remote
  state backend" row in section 1.1, and section 2.5
- D-026's consequences, and D-030's list of uploaded backups
- the ROADMAP 2A.3 follow-ups
- `README.md`
- in this file: the Snapshot, the laptop note, the state table, both entries under
  "Components in code", the notes on reading Packer outputs, the quality gaps, the open
  decisions, the next task, the source-file table and the handoff notes

**Git.** `feat/2a3-migrate-security-roots` (PR #20) holds `d0ddf10` (code and RUNBOOK, pushed)
and this record commit (local, not pushed). Step 4 passed for both roots, so the PR may merge
once all eight CI checks pass
([RUNBOOK root 4 step 7](RUNBOOK.md#root-4-step-7--record-and-merge-both-roots)). After the
merge, `git switch main && git pull` on the desktop: the checkout stays on the S3 backends.

**Next.** After the merge, the
[desktop decommission checklist](#desktop-decommission-checklist-follow-up-after-roots-3-and-4-merge),
with the operator's authorization. The recovery drill on `wazuh-project` is a separately
authorized follow-up. Then the 2A.7 operator checks.

### Phase 1 state migration, roots 3 and 4 prepared (2026-12-21)

**Prepared (PR); run and verified on 2026-12-21 PT**
([record](#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)). This
section is the preparation. One code PR, on `feat/2a3-migrate-security-roots`, prepares the
last two Phase 1 roots for the D-026 S3 backend. Both are in Security and use `security-admin`:
root 3 `terraform/wazuh-artifacts` and root 4 `terraform/packer-build`. They run in **one
session after one backup**, once the operator explicitly authorizes it
([RUNBOOK](RUNBOOK.md#roots-3-and-4--the-security-roots-one-pr-and-one-session)). No AWS,
Terraform, Packer or gpg command ran. No state file, `terraform.tfstate.d/`, `.terraform/` or
lock file was touched.

**Code, both roots.**
- `required_version = ">= 1.10"`. The `hashicorp/aws ~> 6.57.0` constraint and the lock files
  are unchanged.
- The account guard: `allowed_account_ids = [var.expected_account_id]`, with a required
  `expected_account_id` (Security, 12-digit validation, no default).
- `backend.tf` with `backend "s3" {}`. Init uses the Git-ignored `backend.security.hcl` with
  `key=wazuh-artifacts/terraform.tfstate` or `key=packer-build/terraform.tfstate`.
- `prevent_destroy` on what Lab or Packer depends on:
  - `wazuh-artifacts`: the three ECR repositories (one `for_each` resource) and the artifact
    bucket
  - `packer-build`: the build VPC, the subnet and the Packer execution role

  Each root's README explains each choice, including why the other resources have none.
- No `default_tags` and no other resource change: the success check is a no-change plan. The
  checkov empty default security group item ([triage](designs/checkov-baseline.md) #16 for
  `packer-build`) stays out.
- A README per root: purpose, D-numbers, state, guard, inputs and their sources, init after
  the migration, rollback.

**RUNBOOK.**
- **Roots 3 and 4, steps 0–7,** in root 1's style, with `set +H` in step 0a. They reuse root 1's
  4a content check, 4b no-change plan, step 5 and 6a–6e.
- **Root 3's plan** needs `TF_VAR_lab_runtime_role_arn`. It is read from root 1's S3 output with
  `lab-admin` (helper `labrole`), so the session needs a `lab-admin` SSO login too.
- **Root 4 has extra steps before the migration**, with their own pre-flight and rollback:
  - Step 1 records both workspaces' states, `terraform.tfstate.backup` and
    `terraform.tfstate.pre-management-retirement.backup`, with SHA-256s and byte-exact copies.
  - Step 1b archives the Management files and promotes
    `terraform.tfstate.d/security/terraform.tfstate` to `terraform.tfstate`, checked with
    `cmp`. It moves `terraform.tfstate.d/` and `.terraform/environment` into the archive, then
    checks that `workspace show` prints `default` and that the local state has the `security`
    state's lineage and count.
  - Step 1c undoes 1b.
  - Step 4b plans in the default workspace with no `TF_WORKSPACE`, and checks that the S3
    backend lists only `default`.
  - Step 6 rolls back the migration on the promoted layout, then the promotion (1c).
- **Session order:** one backup → root 3 steps 0–5 → root 4 steps 0–5 → record. If root 3 passes
  and root 4 fails, root 4 alone is rolled back, and its code is reverted on the branch before
  the merge ([root 4 step 7](RUNBOOK.md#root-4-step-7--record-and-merge-both-roots)). Never
  merge a `backend.tf` whose state is still local.
- **Every `packer-build` line with `TF_WORKSPACE=security`** (sections 0, M, 1a and 1b, and
  the quick reference) now uses the default workspace on the S3 backend. 1a's apply passes
  `TF_VAR_expected_account_id`.
- **The backup prerequisite** adds the upload to `manual-backups/`, verified by a streamed
  SHA-256 ([D-030](DECISIONS.md#d-030--encrypted-manual-state-backups-in-securitys-state-bucket)).

**Backups (D-030, recorded 2026-12-21).**
- The 2026-12-06 backup can't be decrypted: its passphrase wasn't retained. It is not a
  recovery point.
- The 2026-12-17 backup is the baseline. Its decrypt was verified on 2026-12-21.
- The 2026-12-17 and 2026-12-21 backups were uploaded to `manual-backups/` in Security's state
  bucket on 2026-12-21, each verified by its streamed SHA-256: `ec2a39e3…` and `f951b895…`.
- The passphrase is kept apart from them, in the operator's OneDrive Personal Vault.

**Expectations for the run.** These come from the code, the architect and a directory listing
on 2026-12-21. No state file was opened. Step 1 records the real values. **The run's step 1
confirmed all of them**
([record](#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)).
- Root 3: `terraform.tfstate` only, 18664 bytes. 7 entries (6 managed resources and
  `data.aws_caller_identity.current`), 11 instances, 10 of them managed, 5 outputs.
- Root 4, `default`: `terraform.tfstate`, serial 29, 0 resources and 0 outputs, 182 bytes.
  `terraform.tfstate.backup`, an older Management state from 2026-09-07, 24021 bytes.
  `terraform.tfstate.pre-management-retirement.backup`, serial 15, 26657 bytes.
- Root 4, `security`: serial 13, 13 entries and instances, 12 managed, 7 outputs, 24328 bytes.
  `.terraform/environment` selects `security`. Neither root has a `.terraform/terraform.tfstate`.
- The two saved plans in `terraform/packer-build/` (`packer-build.tfplan`,
  `security-packer.tfplan`) aren't state files. The migration leaves them in place, and the
  [decommission backup](#desktop-decommission-checklist-follow-up-after-roots-3-and-4-merge)
  takes them.

**Assumptions from the preparation, now settled by the run.**
- **Confirmed:** `terraform workspace show` works offline on the branch: root 4's 0c printed
  `security`, and 1b printed `default`. `terraform workspace select` needs an initialized
  backend, so 1b moved `.terraform/environment` instead.
- **Confirmed:** after 1b, each side had only the default workspace, so `init -migrate-state`
  asked root 1's single-state copy question, with no question about workspaces.
- **Confirmed:** neither root's code had changed since its last apply, except in this PR. Both
  plans showed no changes.
- **Not foreseen:** root 4's `.backup` isn't byte-identical to the `security` state, because
  Terraform stamps its own `terraform_version` (see the record's findings).

**Changed files.** `terraform/wazuh-artifacts/{providers,variables,ecr,storage}.tf`,
`terraform/packer-build/{providers,variables,network,packer-execution-role}.tf`, new
`terraform/{wazuh-artifacts,packer-build}/{backend.tf,README.md}`, and
`docs/{RUNBOOK,DECISIONS,CURRENT_STATE,ROADMAP}.md`.

**Next (as of the preparation, done).** The operator's authorization for the session, then
the backup, verified and uploaded, then the run. Record both roots and merge as in
[root 4 step 7](RUNBOOK.md#root-4-step-7--record-and-merge-both-roots). The run and its
record followed on 2026-12-21 PT
([record](#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)). Then the
[desktop decommission checklist](#desktop-decommission-checklist-follow-up-after-roots-3-and-4-merge).

### Phase 1 state migration, root 2 migrated and verified (2026-12-21)

**Migrated and verified.** `terraform/wazuh-project` (Lab) now uses the Lab state bucket, key
`wazuh-project/terraform.tfstate`. The operator ran the
[RUNBOOK root 2 blocks](RUNBOOK.md#root-2--terraformwazuh-project-lab) with authorization,
from `feat/2a3-migrate-wazuh-project`, on the desktop (WSL), on 2026-12-21, with the
`lab-admin` profile. The state was empty, so Terraform copied nothing, as predicted: no
prompt, no S3 object, and both local files unchanged. The success check, step 4b (the
empty-state check), passed. No AWS resource was created, changed or destroyed. With both Lab
roots on S3, the 2A.7 apply's precondition "Lab Phase 1 roots migrated" is met.

**Run evidence.** Account IDs are masked to their last 4 digits.
- **Backup.** `cloudguard-state-backup-20261221T202613Z.tar.gz.gpg`, made and verified before
  the run. Decrypting and listing it showed all Phase 1 state files and
  `~/cloudguard-state-archive`.
  - An earlier attempt failed with a gpg-agent pinentry timeout and wrote nothing usable.
  - Its file pattern missed
    `terraform/packer-build/terraform.tfstate.pre-management-retirement.backup`, the
    Management `packer-build` state from before its retirement. The RUNBOOK prerequisite now
    selects `-name '*.tfstate*'`, so the next backup includes it.
  - **Off-machine copy:** uploaded to `manual-backups/` in Security's state bucket on
    2026-12-21, verified by its streamed SHA-256 (`f951b895…`,
    [D-030](DECISIONS.md#d-030--encrypted-manual-state-backups-in-securitys-state-bucket)).
  - The passphrase is kept in the operator's OneDrive Personal Vault, apart from the
    backups.
- **Step 1, pre-flight.** Two earlier attempts stopped before writing anything: an expired
  SSO token at the STS check, then a cancelled paste.
  - `terraform.tfstate`: serial 28, lineage `80e6fa78-7afd-d301-11c7-71f67e9c4f9c`,
    0 resources, 0 outputs, `terraform_version` 1.17.2, 319 bytes, SHA-256
    `3c770635ab9f8ed20b46e52d4fd9d64b8939f6ebd7e2955e92df5ece67c2a2f4`.
  - `terraform.tfstate.backup`, the 2026-12-03 pre-teardown state: serial 14, the same
    lineage, 9 resources with 13 instances, 3 outputs, 43515 bytes, SHA-256
    `c278320412d3dced4c2b4b39e5a401f69f38c774706f0261ce50ab6af4df4d23`. The nine addresses
    include `aws_vpc_endpoint.interface_endpoints (5)`.
  - S3 key: `404`, 0 versions, 0 delete markers.
- **Step 2, migrate,** at 2026-12-21T20:39:41Z. **No prompt**, as predicted for an empty
  state. `Successfully configured the backend "s3"!`. `hashicorp/aws` 6.57.1 was reused.
- **Step 3.** `lockcheck PASS`, 0 new hashes.
- **Step 4a.** `backend: s3 cloudguard-tfstate-…1626 wazuh-project/terraform.tfstate`. The
  key's versions and delete markers: `0 0` (step 1: `0 0`). `head-object`: `404`. Both local
  files unchanged. `POST_OBJECT=absent`, `POST_TIME=2026-12-21T20:51:40Z`. `4a PASS`.
- **Step 4b.** The first run was broken by bash history expansion, and its output is not
  evidence. The `!` in `"No state file was found!"` gave `event not found`. Bash discarded
  the start of the block, so `emptystate` never ran, and the remaining lines ran at the top
  level and printed a false `4b PASS`. After `set +H`, the rerun printed:
  - `terraform show -json: no resources and no outputs in terraform/wazuh-project`
  - `state list: not run (no object …)`
  - `Success! The configuration is valid.`
  - `lockcheck PASS: terraform/wazuh-project`
  - `4b PASS`

  These lines, with 4a's S3 backend, are this root's 2A.7 evidence for R-6 and the 7.1
  precondition ([design](designs/2A7-scp-baseline.md#62-phase-1-regression-read-only-cli)).
- **Step 5.** `terraform.tfstate` (319 bytes) and `terraform.tfstate.backup` (43515 bytes)
  moved to `$ARCHIVE/after-migration/`, outside the repository. `SHA256SUMS` shows each
  `after-migration/` file identical to its `.pre-migration` copy (`3c770635…`, `c2783204…`).
  `emptystate` passed afterwards.
- **Step 6** was not run, and wasn't needed.

**RUNBOOK fixes from the run** (in the record commit):
- **`set +H`** is now the first line of step 0a: in the per-root procedure, and in root 1's
  and root 2's blocks. With history expansion on, any `!` in a pasted block can silently drop
  its first lines, `set -euo pipefail` included. It is also in the
  WORKSTATION_SETUP backlog (now [WORKSTATION_SETUP.md](WORKSTATION_SETUP.md)).
- **The backup prerequisite** selects state files with `-name '*.tfstate*'` and includes
  `~/cloudguard-state-archive`, with a block that lists both. It says that a gpg-agent
  pinentry timeout cancels the backup, so run it again, and where the passphrase is kept,
  without its value.
- **Status lines:** the migration's status and order, the table of roots, section 5b's state
  note, and root 2's expectations record the outcome. The table's duplicated header row,
  left by the preparation commit, is removed.

**Documents updated with the record:**
- the root README's status and its "State object" row
- [ARCHITECTURE](ARCHITECTURE.md): the "Remote state backend" and "Runtime lifecycle" rows in
  section 1.1, and section 2.5
- D-026's consequences
- the ROADMAP 2A.3 follow-ups and its 2A.7 row
- `README.md`
- in this file: the state table, the runtime entry under "Components in code", the open
  decisions, the next task, and the 2A.7 apply's wait condition

**Git.** `feat/2a3-migrate-wazuh-project` holds `b952505` (code and RUNBOOK, pushed) and the
record commit (local, not pushed). Step 4 passed, so the PR may merge once its CI is green
([RUNBOOK root 2 step 7](RUNBOOK.md#root-2-step-7--record-and-merge)).

**Next (as of 2026-12-21, done).** Root 3 `wazuh-artifacts`, then root 4 `packer-build`
(Security), both run in one session after one fresh backup. They shared one code PR in the
end, and both migrated on 2026-12-21 PT
([record](#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)). The recovery drill on `wazuh-project` is the
next follow-up, separately authorized. The key has no object yet, so the drill writes the
first state version itself.

**Preparation (code PR `b952505`, 2026-12-21).** Root 2's code and RUNBOOK blocks, branched
from `e5b373a`. The preparation ran no AWS, Terraform, Packer or gpg command, and touched no
state file, `.terraform/` directory or lock file.

**Order change (architect decision, 2026-12-21).** Root 2 is now `wazuh-project`, ahead of
`wazuh-artifacts` (now root 3) and `packer-build` (now root 4). With both Lab roots on S3,
the 2A.7 apply precondition "Lab Phase 1 roots migrated" is met. The RUNBOOK's table of
roots, the ROADMAP's 2A.3 follow-ups and this file use the new order. The
[2A.3 design, section 6](designs/2A3-iac-safety-baseline.md#6-state-migration-and-recovery-drill)
still lists the old order. It wasn't edited.

**Code, `terraform/wazuh-project/`.**
- `providers.tf`: `required_version = ">= 1.10"` (was `">= 1.7.0"`). `hashicorp/aws ~> 6.57.0`
  is unchanged. The provider gets `allowed_account_ids = [var.expected_account_id]`. No
  `default_tags`. The header says why the root has no `prevent_destroy`: it is the
  disposable runtime, and D-006 ends every cycle with a destroy.
- `variables.tf`: a required `expected_account_id` (12-digit validation, no default), from
  `CLOUDGUARD_LAB_ACCOUNT_ID`.
- `backend.tf` (new): `backend "s3" {}`. `init` reuses the Git-ignored `backend.lab.hcl` with
  `key=wazuh-project/terraform.tfstate`.
- No `prevent_destroy` anywhere, and no new or changed resources. The lock file is unchanged.
- `README.md` (new): purpose, the D-006 lifecycle, state, the account guard, the inputs and
  their sources, the 13 resources, init after the migration, pointers to deploy and
  teardown, and rollback.

**RUNBOOK.**
- [Phase 1 state migration](RUNBOOK.md#phase-1-state-migration): status, the new order, the
  numbered table of roots, and the new section
  [Root 2 — `terraform/wazuh-project` (Lab)](RUNBOOK.md#root-2--terraformwazuh-project-lab)
  with steps 0–7.
- Section 5a now exports `TF_VAR_expected_account_id`. Without it, the plan stops with a
  missing required variable once this code is on `main`. Section 5b's state note and section
  10's `TF_VAR` list match.

**How root 2's procedure differs from root 1's.** This was the agent's reading of
Terraform's code paths. The 2026-12-21 run confirmed the expected outcome.
- **Terraform is expected to copy nothing.** The local state has 0 resources and 0 outputs.
  When Terraform first configures a backend, it ignores a local workspace whose state is
  empty, so: no prompt, no S3 object, and both local files untouched. Root 1's 4a assumed an
  object exists.
  - Steps 2–6 accept both outcomes, and 4a records which one happened (`POST_OBJECT=absent`
    or `present`).
  - With no object, 4a passes on the backend setting, a `404`, an unchanged version history
    for the key, and both local files unchanged.
  - With an object, 4a is root 1's corrected check: `{resources, outputs}` identical
    (`jq -S`), 0 resources, `AES256`, and `postmigration.env`.
- **The `.backup` file.** The migration overwrites `terraform.tfstate.backup` only if it
  copies the state. Step 1 archives both files byte for byte first in any case, and 6a
  restores both.
- **`state list` with no object.** Terraform's `state list` exits 1 with
  `No state file was found!` when no state exists. So "prints nothing" holds only if an
  object exists. 4b's gate is `terraform show -json` with no `values` (exit 0 for a missing
  or empty state), plus `state list` when an object exists, `validate`, and `lockcheck`.
- **No plan.** On an empty state, a plan proposes the whole runtime (13 to add) and needs the
  four runtime inputs. "No changes." can't happen.
- **Version history per key.** The new `keyhist` helper leaves out the `.tflock` object that
  shares the prefix. All empty states look the same, so 6d's content check proves little for
  this root. Without `postmigration.env`, 6d also requires exactly one new version since
  step 1.
- **The pre-flight stops on any output**, as on any resource. Either one would make Terraform
  migrate the state as non-empty.

**Preparation checks** (agent, no AWS).
- Every root 2 block in the RUNBOOK (14) and the root README (2) parses (`bash -n`).
- Not run: `terraform fmt`, `validate`, tflint and checkov. Terraform commands were out of
  scope for this task. CI runs them. No stubbed harness was built, by instruction.
- The Terraform behaviour above came from reading Terraform's code, not from a run. The run
  then confirmed it. The procedure doesn't depend on which outcome happens.

**Open items found while preparing.** This PR resolves the second one. It doesn't change the
others.
- **Empty default security group** ([checkov triage](designs/checkov-baseline.md) #17). The
  triage says to add an empty `aws_default_security_group` to `wazuh-project` "with the
  Phase 1 root guard changes", and the next-task text here repeated it. This PR doesn't add
  it: it would add a resource to the next deploy, and the per-root procedure says a migration
  PR changes no resources. Decide whether it comes as a separate reviewed change before the
  next deploy. The ROADMAP lists the default security group for `packer-build` only.
- **2A.7 regression check R-6 and rollout precondition 7.1: resolved.** Both asked for a
  no-change `terraform plan` in `wazuh-project`, which can't happen on an empty state. The
  architect restated them on 2026-12-21, and the
  [design](designs/2A7-scp-baseline.md#62-phase-1-regression-read-only-cli) now says so (in
  this PR). For `wazuh-project` the check is "on the S3 backend, and its migration step 4b
  (empty-state check) passed". `wazuh-runtime-identity` keeps the no-change plan. Root 2's
  4b output is therefore the 2A.7 evidence for this root.
- **Recovery drill.** 4a recorded `POST_OBJECT=absent`, so the key has no version yet. The
  drill must write the first version itself before it can restore an earlier one.

**Assumptions from the preparation, now settled.**
- **Confirmed:** `terraform.tfstate` (319 bytes) at serial 28, lineage `80e6fa78-…`, with 0
  resources and 0 outputs. The preparation had read only the sizes; serial and lineage came
  from the architect.
- **Confirmed:** `.backup` is the 2026-12-03 pre-teardown state
  ([teardown record](#december-3-lab-runtime-teardown-results)), 43515 bytes: 9 resource
  entries with 13 instances, because the interface endpoints are one `for_each` with 5, and
  3 outputs. Its serial is 14.
- **Confirmed:** Terraform copied nothing and left both local files alone.
- **Done:** the fresh backup came first and included root 1's archive. Its off-machine copy
  is in `manual-backups/` since 2026-12-21 (above).
- **Done:** the run used the desktop (WSL) checkout, from the PR branch.

### Phase 1 state migration, root 1 migrated and verified (2026-12-17)

**Migrated and verified.** `terraform/wazuh-runtime-identity` (Lab) now keeps its state in the
Lab state bucket, key `wazuh-runtime-identity/terraform.tfstate`. The operator ran the
[RUNBOOK](RUNBOOK.md#root-1--terraformwazuh-runtime-identity-lab) with authorization, from
`feat/2a3-migrate-wazuh-runtime-identity`, on the desktop (WSL), on 2026-12-16 PT
(2026-12-17 UTC). After the migration, `terraform plan` shows **no changes**. No AWS resource
was created, changed or destroyed. Step 4a stopped on a RUNBOOK defect: Terraform gives the S3
copy a new lineage. The architect's read-only check stood in for it, and the RUNBOOK is now
fixed (below).

**Run evidence.** Account IDs are not recorded.
- **Backup.** A fresh encrypted off-machine backup was made and verified before the run. Its
  location is not recorded.
- **Step 0.** The 0c version check caught the desktop's Terraform at 1.17.3, a snap that had
  updated itself. It was replaced with HashiCorp's 1.17.2 before the run
  ([finding](#hcsec-2026-64-response-2026-12-07)).
- **Step 1, pre-flight.**
  - Local state: serial 6, lineage `320ca076-a1ff-d5d4-db75-cce4f7223c92`, 5 resources,
    `terraform_version` 1.17.2.
  - SHA-256 `c09953ae7d7cbba82f42e5109c11e0ea01d76b8274009e70cb07709ed4a78a9c`.
  - S3 key: `404`, 0 versions, 0 delete markers.
- **Step 2, migrate,** at 2026-12-17T06:00:03Z. The prompt said
  `No existing state was found in the newly configured "s3" backend`; answered `yes`.
  `hashicorp/aws` 6.57.1 was reused.
- **Step 3.** `lockcheck PASS`, 0 new hashes.
- **Step 4a stopped at the lineage check.** The S3 state has serial 1, lineage
  `9eb397de-cc89-fe2f-e96b-927b6c1957fa`, and 5 resources.
  - Terraform 1.17.2's local→S3 `init -migrate-state` copied the content but started a new
    lineage at serial 1.
  - The RUNBOOK assumed the lineage is kept. The agent's test harness stubs encoded the same
    assumption, so the harness couldn't catch it.
- **Step 4a-bis** (architect-supplied, read-only), in place of a rollback:
  - `{resources, outputs}` are identical byte for byte (`jq -S`) between the pre-migration
    copy and the S3 object.
  - The S3 object has SSE `AES256`, version `cQapz_HPe9aDA94ycZ8ItUmMilQmFt_i`, and 7137 bytes.
- **Step 4b.** `No changes.`, plan exit code 0. This is the success check.
- **Step 5.** Two files moved to the archive outside the repository, and `SHA256SUMS` was
  written:
  - `terraform.tfstate`: 0 bytes, `e3b0c442…`
  - `terraform.tfstate.backup`: 7137 bytes, SHA-256 `c09953ae…`. Byte-identical to the
    pre-migration copy: serial 6, lineage `320ca076…`.

  `state list` from S3: 5.
- **Step 6** was not run, and wasn't needed.

**RUNBOOK and README fixes from the run** (in the record commit):
- **Step 4a** no longer compares lineage or serial. It requires:
  - `{resources, outputs}` byte-identical (`jq -S`) between
    `$ARCHIVE/terraform.tfstate.pre-migration` and the S3 object
  - the same resource count
  - SSE `AES256`

  It then writes `POST_LINEAGE`, `POST_SERIAL`, `POST_VERSION_ID` and `POST_TIME` to
  `$ARCHIVE/postmigration.env`.
- **Step 6d** deletes the S3 object only in these cases. Otherwise it stops.
  - Its lineage equals `POST_LINEAGE`.
  - Or, without `postmigration.env` (a failure before 4a passed), its `{resources, outputs}`
    are identical to the pre-migration copy's.
- **Step 6b** now expects the "overwrite the local state?" question, because the lineages
  differ. The answer is still `no`.
- **Other text.** The per-root procedure, the root README's rollback and the status lines no
  longer say the lineage is kept. Step 0c warns against a snap Terraform.
- **Root 1's own archive has no `postmigration.env`,** because its run used the old 4a. A
  later root 1 rollback would take 6d's content check.

**Code (commit `5c9570e`), `terraform/wazuh-runtime-identity/`.**
- `providers.tf`: `required_version = ">= 1.10"` (was `">= 1.7.0"`), for S3 native locking.
  `hashicorp/aws ~> 6.57.0` is unchanged.
- The provider gets `allowed_account_ids = [var.expected_account_id]`. There are no
  `default_tags`, unlike the Phase 2A roots: they would change the live tags.
- `variables.tf`: a required `expected_account_id` (12-digit validation, no default), from
  `CLOUDGUARD_LAB_ACCOUNT_ID`. No existing variable held the Lab ID. `security_account_id` is
  the Security ID that the role's policies grant against.
- `backend.tf` (new): `backend "s3" {}`. `init` reuses the Git-ignored
  `terraform/bootstrap/state-backend/backend.lab.hcl` with a `key=` override, as the Phase 2A
  roots do.
- `iam.tf`: `prevent_destroy` on `aws_iam_role.wazuh_ec2` and
  `aws_iam_instance_profile.wazuh_ec2` (2A.3 design, section 3). The SSM attachment and the
  two inline policies have none: nothing outside the role refers to them, and the code
  rebuilds them exactly. The [root README](../terraform/wazuh-runtime-identity/README.md)
  gives the reason for each of the five resources.
- `README.md` (new): purpose (D-018), state, the account guard, inputs, the five resources,
  init and plan, and rollback.
- RUNBOOK: the new section [Phase 1 state migration](RUNBOOK.md#phase-1-state-migration),
  with the per-root procedure and root 1's blocks, steps 0–7.

**Preparation checks** (agent, no AWS, before the run).
- Every block parses (`bash -n`).
- A stubbed harness in WSL ran the blocks: the happy path, a rollback, and 16 negative cases.
  Its stubs assumed that the lineage is kept, so it shared the defect that 4a then hit.
- Not run locally: `terraform fmt`, `validate`, tflint and checkov. CI runs them.

**Assumptions from the preparation, now settled.**
- **Confirmed:** after the copy, the local `terraform.tfstate` was 0 bytes and `.backup` held
  the previous content, byte-identical in this run.
- **Confirmed:** 5 resources at serial 6.
- **Wrong:** the lineage is kept. Fixed in the RUNBOOK.
- **Unchanged:** D-026 and the 2A.3 design (section 2) describe a per-root `backend.hcl`.
  Since 2A.4, roots reuse the bootstrap's `backend.<account>.hcl` with a `key=` override. The
  partial-configuration principle is the same. Neither document was changed.

**Documents updated with the record:**
- the root README's status and rollback
- [ARCHITECTURE](ARCHITECTURE.md): the "Remote state backend" row, and section 2.5
- the ROADMAP 2A.3 follow-ups
- D-026's consequences
- `README.md`
- the WORKSTATION_SETUP backlog (now [WORKSTATION_SETUP.md](WORKSTATION_SETUP.md))

**Git.** Two local commits on `feat/2a3-migrate-wazuh-runtime-identity`: `5c9570e` (code and
RUNBOOK) and the record with the RUNBOOK fixes. Not pushed. Step 4 passed, so the PR may merge
once its CI is green.

**Next (as of 2026-12-17, superseded).** Root 2 was to be `wazuh-artifacts` (Security). On
2026-12-21 the architect made `wazuh-project` root 2
([above](#phase-1-state-migration-root-2-migrated-and-verified-2026-12-21)).

### Phase 2A.7 SCP design accepted (2026-12-16)

**Design only.** No AWS, Terraform or Packer command ran. No Terraform code was written.
- [docs/designs/2A7-scp-baseline.md](designs/2A7-scp-baseline.md) is the design.
- [D-029](DECISIONS.md#d-029--baseline-scps-2a7) is **Accepted** (2026-12-16), after the
  architect's review. Not applied. After the apply it is recorded as "Accepted, applied
  <date>", as D-028 was.
- AWS SCP semantics and quotas were checked against current AWS documentation on 2026-12-16.
  Every claim is cited in the design's section 10. Ten claims are marked **UNVERIFIED**
  (U1–U10), each covered by a test or an operator check.

**Facts from the check that matter later.**
- The current SCP limits are **10,240 characters** per SCP and **10 SCPs per target**, both
  hard limits. RCPs have separate limits: 5,120 characters and 5 per target.
- SCPs never affect the management account or service-linked roles. They do affect the member
  root user.
- `aws:AssumedRoot` lets an SCP deny long-term root credentials while leaving D-024
  `AssumeRoot` sessions alone.

**Pilot** (Sandbox OU only, on top of `FullAWSAccess`).

| SCP | Guardrails | Minified size |
| --- | --- | --- |
| `cloudguard-baseline` | Deny leaving the organization; deny IAM users and user credentials (`user/*` only, so `IAMCreateRootUserPassword` still works); protect `OrganizationAccountAccessRole` from everyone but itself; IMDSv2 at launch, on modification, and for role credentials | 1,464 |
| `cloudguard-region-us-east-2` | Deny outside `us-east-2` except listed global services; `us-east-1` only for ACM, WAF and CloudTrail event history; `OrganizationAccountAccessRole` and `CloudGuardReadOnly` exempt | 992 |
| `cloudguard-deny-root-longterm` | Deny member root long-term credentials (`aws:AssumedRoot` absent) | 221 |

- **Deferred.** Account-settings protection is Sandbox wave 2, after the 2A.3 account-settings
  follow-up. Security-services protection comes with 2B.
- **Terraform.** A new persistent Management root, `terraform/organization/scps/`, with key
  `organization/scps/terraform.tfstate`. Account guard, `lockcheck`, JSON policy files,
  `prevent_destroy` on policies only, the Sandbox OU found by name.
- **Rollout.** Two waves (baseline and root, then Region), each a saved plan that's reviewed
  and then applied.
- **Rollback.** Detach one policy from the Sandbox OU, from Management, which SCPs can't lock
  out.

**Consequences to carry forward.**
- **D-028 operation changes.** After G3, trust changes and D-028 rollbacks run as
  `cloudguard-admin` → `OrganizationAccountAccessRole`.
- **The member-root break-glass path** needs the root SCP detached for the incident. The code
  PR updates the RUNBOOK for both.
- **SprintOps and the Chillstepdudes alerting path run in `us-east-1`.** That must be settled
  before the Region SCP reaches NonProduction or Production.

**Architect review (2026-12-16).** All ten questions are decided
([design section 9](designs/2A7-scp-baseline.md#9-architect-decisions-2026-12-16)). No policy
JSON changed.
- Q1: `OrganizationAccountAccessRole`, with the exact ARN as written, is the single privileged
  exemption.
- Q2: `CloudGuardReadOnly` is fully exempt from the Region policy, valid only while the
  permission set stays `SecurityAudit`-only. **Any change to that permission set must revisit
  G4.**
- Q3: `us-east-1` workload needs are deferred to 2A.8/Phase 5, with no effect on the pilot.
  The architect leans toward Production allowing `us-east-1` for the CloudFront-tied services
  (`acm`, `wafv2`, CloudWatch alarms on CloudFront metrics, `sns`, `lambda` for alerting), and
  SprintOps redeploying to `us-east-2` when it moves to Development.
- Q4: detaching `cloudguard-deny-root-longterm` is a step of the member-root break-glass path.
  The code PR adds it to the break-glass table, with the re-attach and the trail evidence.
- Q5: IMDSv2 by the SCP plus the account default `httpTokensEnforced`, which the 2A.3
  account-settings follow-up sets (OC-8 feeds it). No declarative policies for now.
- Q6: the org-trail log bucket gets both, neither in the pilot: a later Security OU SCP (G5
  extension) and the 2A.10 RCP. `DenyLogDeletion` stays.
- Q7: the live G8-D test is declined and not authorized.
- Q8: `OrganizationAccountAccessRole` applies the 2A.8 baseline. A provisioning role is a
  2A.13 question.
- Q9: an SES SMTP IAM-user exception is out of scope; prefer the SES API with a role.
- Q10: baseline and root attach once at the Workloads OU; Region attaches per leaf OU.

**Open.**
- The [operator checks](designs/2A7-scp-baseline.md#8-operator-checks) OC-1 to OC-9: read-only,
  after the Phase 1 state migration and before the code PR. OC-10 runs after the first deny.
- **G4's exemption list is final only after OC-5.** Any service OC-5 shows outside `us-east-2`
  must be added with a justification, or explained, in the code PR.
- For the G6 wave-2 review: whether G6 should also protect the account IMDS default that Q5
  relies on (noted in the design, not decided).

### Phase 2A.6 root access and break-glass applied (2026-12-09)

**How it ran.** The operator ran every step on 2026-12-09 by following
[RUNBOOK, Phase 2A.6](RUNBOOK.md#phase-2a6--root-access-and-break-glass) as of `main`
`060957d`, each step separately authorized, with an STS account check before each AWS step.
Steps 0–5 ran between 03:57Z and about 04:38Z; step 6 read the trail afterwards. All times are
UTC on 2026-12-09. IDs are masked: Management …6328, Security …1976, Lab …1626. SSO role names
are written without their suffix.

**Step 0.** `START_2A6` = `03:57:25Z`. The evidence directory, which holds the saved trust
documents, is outside the repository (mode 700).

**Step 1, member root credential audit.**
- **1a.** `root-task/IAMAuditRootUserCredentials`, default version `v1`, consists only of
  denies:
  - one deny on everything except 7 reads: `ListAccessKeys`, `ListSigningCertificates`,
    `GetLoginProfile`, `ListMFADevices`, `GetAccountSummary`, `GetUser`,
    `GetAccessKeyLastUsed`
  - one deny on those reads for any resource other than `arn:aws:iam::*:root`

  All four reads `root_audit` uses are allowed. The session can't change anything.
- **1b, Lab …1626**, from `security-admin`: `password=absent access_keys=0
  signing_certificates=0 mfa_devices=0`, `matches D-024`.
- **1b, Security …1976**, from `security-admin`: the same. **This settles an open question:
  the IAM delegated administrator can open a root session on its own account.**
- **Deviation.** The Management fallback block also ran (`cloudguard-admin` → Security),
  although the self-target had worked. Same result. It was read-only, and it shows that
  Management can also open root sessions. That makes 3 `AssumeRoot` sessions in total. The
  RUNBOOK now says not to run the fallback when the Security block works.
- **1c** didn't run: there was nothing to remove.
- **1d.** **Yes** for Lab and **yes** for Security: the operator confirms that each member
  account's root email address reaches a mailbox the operator controls.

**Step 2, `OrganizationAccountAccessRole` (D-028).**
- **2a.** Exactly one Management SSO administrator role, at path
  `/aws-reserved/sso.amazonaws.com/us-east-2/`. It matches the D-028 pattern (the `*` after
  `sso.amazonaws.com/` covers the Region segment).
- **2a2, before the change.** 0 events in Lab and in Security since 2026-09-10, in both
  `us-east-1` and `us-east-2`, by both name forms. The `CloudGuardReadOnly` profiles were
  allowed `cloudtrail:LookupEvents`.
- **2a3.**
  - The block as written printed **one** row: decision `allowed`, with the simulator's
    placeholder resource name `arn:aws:iam::${Account}:${RelativeId}`. It then printed the
    wrong verdict, "NOT allowed for both".
  - A per-role recheck under `cloudguard-readonly-mgmt` gave **`allowed` through
    `AdministratorAccess`** for both …1626 and …1976.
  - So the 2e deny test **is** evidence of the trust condition. `SecurityAudit` allows
    `iam:SimulatePrincipalPolicy`. The RUNBOOK now simulates one role per call.
- **2b.** Both originals hold one statement trusting `…6328:root`, with no condition.
  `AdministratorAccess` is attached, with no inline policy. The originals are saved outside
  the repository.
- **2c.** The diff adds only `Condition` and `Sid`.
- **2d.** Lab changed at `04:10:22Z`, Security at `04:10:28Z`. Both read-backs match, and a
  Lab re-check also matches. **Minor deviation, no effect:** the two were applied back to
  back, without the suggested allow test in between.
- **2e.**
  - **Allow.** `cloudguard-admin` assumed the role in both accounts (session
    `2a6-oaar-test`) at `04:11:09Z` (…1626) and `04:11:10Z` (…1976).
  - **Deny.** The Management IAM user (`e…`) used console Switch Role into Lab, then
    Security, at about 04:19–04:20Z. Both were refused. Because 2a3 showed `allowed`, this
    is evidence of the D-028 trust condition, not of a missing permission.
  - **Regression.** `lab-admin` and `security-admin` resolve to
    `AWSReservedSSO_AdministratorAccess_…`.
- **2a2, after the change, as a positive control.** Lab and Security each show 2 events:
  - `UpdateAssumeRolePolicy` by the member account's own SSO administrator, marked
    `expected`
  - `AssumeRole` from …6328, marked **`OTHER`**, which triggered a STOP

  A per-event read-only check showed that the `OTHER` caller's role ID **matches the
  Management SSO administrator**, in `us-east-2`. The cross-account record carries no
  `sessionIssuer` and no `arn`. That was a classifier gap, fixed in the RUNBOOK, not
  unexpected use. The control confirms that 2a2's earlier 0 was a real result.
- **[D-028](DECISIONS.md#d-028--organizationaccountaccessrole-trust-posture) → Accepted
  (2026-12-09).**

**Step 3, the Management IAM user's inactive key.**
- **3a.** One IAM user. Key **…NPT3**: `Inactive`, created 2026-03-17, last used 2026-03-25
  (`dynamodb`).
- **3b.** Deleted at `04:29:35Z`.
- **3c.** 0 access keys.

**Step 4, Management password policy.**
- **4a.** `NoSuchEntity`: no policy before.
- **4b.** Set at `04:31:21Z`.
- **4c.** `MinimumPasswordLength 14`, all four character classes `true`,
  `PasswordReusePrevention 24`, `AllowUsersToChangePassword true`, `ExpirePasswords false`,
  `HardExpiry false`, and no `MaxPasswordAge`.

**Step 5, break-glass test.** Management root console sign-in, in a private window. **The MFA
prompt appeared.** The trail gives the exact sign-in time, `04:35:57Z`. One read-only view, no
change, signed out by about `04:38:10Z`.

**Step 6, trail evidence** (`security-admin`, `DAY=2026/12/09`).

| Block | Result |
| --- | --- |
| 6a, Security's prefix, `us-east-2` | 3 `AssumeRoot` `OK`, task `IAMAuditRootUserCredentials`: `03:58:54Z` target …1626, `03:59:10Z` target …1976, `03:59:29Z` target …1976 (event `67a9fddd`). **The third is the Management fallback session**, which appears under the *target's* prefix too (see the Management variant below). |
| 6a, Management's prefix, `us-east-2` | 1 `AssumeRoot` `OK`, identity type `AssumedRole`: `03:59:29Z`, `IAMAuditRootUserCredentials`, target …1976 (event `37405371`), from 17 log files in 1 Region folder |
| 6b, Lab and Security, `us-east-1` | `UpdateAssumeRolePolicy` `OK`, `OrganizationAccountAccessRole`: Lab `04:10:23Z`, Security `04:10:27Z` |
| 6c, Management, all Region folders | `AssumedRole`, in `us-east-2`: `04:11:09Z` `…1626/OrganizationAccountAccessRole` `OK`, `04:11:10Z` `…1976/OrganizationAccountAccessRole` `OK`. `IAMUser`, in **`us-east-1`**: `04:19:39Z` and `04:19:46Z` `AssumeRole` **`AccessDenied`**, detail `-` (a refused call has no `requestParameters`). |
| 6d, Management, `us-east-1` | `DeleteAccessKey` `OK` `04:29:36Z`; `UpdateAccountPasswordPolicy` `OK` `04:31:22Z` |
| 6e, Management, all Region folders | `ConsoleLogin` `OK`, `Root`, `MFAUsed=Yes`, `04:35:57Z`, in the **`us-east-2`** folder |
| 6f, Lab and Security, all Region folders | All in `us-east-1`, identity type `Root`. Lab: one session, `03:58:55–57Z`. Security: two sessions, `03:59:11–13Z` and `03:59:30–32Z`. Each session shows `GetLoginProfile` **`NoSuchEntityException`** (no password) plus `ListAccessKeys`, `ListMFADevices`, and `ListSigningCertificates` `OK`. |

- **`AssumeRoot` is logged under both prefixes.** The Management variant of 6a found the
  fallback session under Management's prefix (event `37405371`), and 6a found it under
  Security's prefix (event `67a9fddd`): two separate records with different event IDs. So
  Security's 6a count mixes its own caller sessions (2: Lab, and Security itself) with a
  session Management opened against it (1). The self-targeted Security session showed once.
  To count a caller's sessions, read the caller's prefix; to see every session opened
  against an account, read the target's prefix.
- Lab's prefix wasn't read for `AssumeRoot`. It should hold the target-side record of the
  Lab session; that's **unverified**.
- Every change in steps 2–5 is in the trail with the expected time, one record each.

**What the run settled.** From the [code record's](#phase-2a6-root-access-code-2026-12-09)
unverified list:
- `IAMAuditRootUserCredentials` allows exactly the reads `root_audit` uses, and nothing that
  changes state (1a).
- The delegated administrator can target its own account, and Management can target a member
  account too (1b).
- `SecurityAudit` allows `cloudtrail:LookupEvents` and `iam:SimulatePrincipalPolicy`.
- In the role's account, a cross-account `AssumeRole` record is identity type `AssumedRole`
  with neither `sessionIssuer` nor `arn`, only `principalId`.
- A root session's IAM calls are logged with identity type `Root`, in `us-east-1`. The root
  `ConsoleLogin` lands in `us-east-2`. The console deny test leaves refused `AssumeRole`
  records in Management, in `us-east-1`.
- `AssumeRoot` appears under both the caller's and the target's prefix.

Still unverified: the `IAMDeleteRootUserCredentials` actions and `deactivate-mfa-device`
without a user name (1c, never needed); which `ResourceName` form event history indexes for
an IAM role; and the target-side `AssumeRoot` record under Lab's prefix.

**RUNBOOK fixes from the run** (this record's commit; checked offline, see below).
- **2a3** simulates one role per call and prints `…<last4>  <decision>  <matching policy>`;
  it counts the `allowed` lines. A note explains why: one call with two cross-account role
  ARNs returned a single row with a placeholder resource name.
- **2a2's classifier:** for `AssumedRole` without a `sessionIssuer` name (and for
  `AWSAccount`), it takes the role ID from `principalId`. If that's the Management SSO
  administrator's role ID, the line is `mgmt-sso-admin (role ID)` and `expected`, for any
  event name; otherwise it's a masked role ID and `OTHER`. Both 2a2 blocks stay identical
  apart from their two lines. A note says that after 2d a re-run is a positive control,
  not a gate.
- **1a** records the observed policy; the **1b fallback** says it isn't needed when the
  Security block works.
- **6a** explains the two prefixes; **6c** says the deny test lands in `us-east-1` with detail
  `-` and the allow test in `us-east-2`; **6e** records `us-east-2`; **6f** gives the error
  code as `NoSuchEntityException` and records `us-east-1` and `Root`.
- The 2A.6 status line says applied 2026-12-09; each re-run still needs authorization.

**Checks for this record.** All 38 runbook bash blocks in 2A.4 4d, 2A.5 6e, and 2A.6, and the
2A.6 blocks concatenated, pass `bash -n` and shellcheck 0.9.0 at `--severity=warning`. A
stubbed-`aws` run exercised the changed blocks:
- 2a2 in Lab and in Security with the observed record form (an `AssumedRole` without
  `sessionIssuer`, the administrator's role ID) plus the member's own SSO
  `UpdateAssumeRolePolicy`: both `expected`, the block passes.
- 2a2 with an `AssumedRole` without `sessionIssuer` and another role ID: `OTHER`, masked
  `AROA…`, and STOP.
- 2a3 with one response per call: `allowed` for both; one `implicitDeny`; and an inline policy
  name containing the user name, which prints masked to its first character. Each case made
  one call per role.

No unmasked account ID, user name, role ID, or email appeared in the output. The unit tests,
the account-ID guard, and gitleaks passed.

**Result.**
- **2A.6 is complete.**
- Member accounts (Lab, Security) have no standing root credentials.
- D-028 is applied and verified by read-back, allow, deny, regression, and trail evidence.
- The Management IAM user has no access key, and a password policy is set.
- Break-glass through the Management root user, with MFA, is tested.
- Still open, an operator decision: register a second MFA device for the Management root
  user ([recommendation](RUNBOOK.md#break-glass-procedure)).

### Phase 2A.6 root access code (2026-12-09)

**Written, not run, at the time.** No AWS CLI, Terraform, or Packer command ran in this task,
not even a read-only one. Every 2A.6 AWS step is a runbook block for the operator, each
separately authorized. The operator ran it on 2026-12-09; see
[Phase 2A.6 applied](#phase-2a6-root-access-and-break-glass-applied-2026-12-09). No Terraform file changed, so the HCSEC-2026-64 freeze isn't touched.

**Decision.** [D-028](DECISIONS.md#d-028--organizationaccountaccessrole-trust-posture),
**Proposed**: keep `OrganizationAccountAccessRole` in Security and Lab, and replace its
unconditioned trust of the whole Management account with an `ArnLike` condition on
`aws:PrincipalArn` that allows only the Management SSO `AdministratorAccess` role
(`…/sso.amazonaws.com/*AWSReservedSSO_AdministratorAccess_*`) and the reserved, non-existent
`CloudGuardBreakGlass` role.
- It removes the standing paths from the Management IAM user and the Management workload
  roles. It doesn't defend against a full Management compromise; D-028 says so.
- Deleting the role (rejected for now) and keeping it as is (rejected) are recorded.
- 2A.8 consequence: applying the D-028 trust is the first step after each new account is
  created. D-024 cross-references D-028. The operator sets D-028 to Accepted after step 2.

**Procedure.** [RUNBOOK, Phase 2A.6](RUNBOOK.md#phase-2a6--root-access-and-break-glass),
steps 0–7:
- **0:** clears every `TF_VAR_*` and AWS credential variable, loads `.env.local`, and creates
  `~/cloudguard-evidence/2a6` (mode 700, outside the repository). It keeps a `START_2A6` time
  there and defines the helpers `mask`, `root_session`, `root_audit`, `trail_pull`, and
  `trail_by_region`.
- **1, member root credentials:** prints the actions in `IAMAuditRootUserCredentials`; then
  opens a 15-minute `sts assume-root` session from `security-admin` (regional endpoint
  `us-east-2`) for Lab, then Security, and reports password, access keys, signing
  certificates, and MFA devices. The credentials stay in the subshell and are never
  printed. There's a Management fallback if Security can't target itself, conditional
  deletion blocks under `IAMDeleteRootUserCredentials`, and an operator note on the member
  root mailboxes.
- **2, D-028:** checks the Management SSO role against the pattern, saves each original
  trust once, renders and diffs the new trust, applies it (Lab first) with a read-back
  check, then the allow, deny (console), and regression tests, and the rollback.
- **3:** inventories the one Management IAM user and its one key (last 4 characters only),
  then deletes the key only if it's still `Inactive` with the confirmed last 4.
- **4:** sets the Management password policy: length 14, all four character classes, reuse
  24, self-service change, no maximum age (NIST SP 800-63B; an accepted deviation if a
  Phase 2B control flags it), with verification and rollback.
- **5:** the root sign-in test (MFA prompt, one read-only view) and the break-glass procedure
  with its scenario table.
- **6:** trail evidence for `AssumeRoot`, `UpdateAssumeRolePolicy`, the allow-test
  `AssumeRole`, `DeleteAccessKey`, `UpdateAccountPasswordPolicy`, and the root
  `ConsoleLogin`. Where the Region isn't certain, it searches every Region folder of the day
  and reports where the event was found.
- **7:** what to record.

**Trail reader.** [scripts/trail_events.py](../scripts/trail_events.py), stdlib only, extracted
from the 2A.5 step 6e inline Python. It reads downloaded `*.json.gz` files recursively,
filters by time window, `eventSource`, event names, and identity type, and prints one line
per event (time, name, `errorCode` or `OK`, identity type, a short detail, event ID prefix)
plus `OK` counts. Every 12-digit run is masked, and no key IDs, tokens, user names, ARNs, or
IPs are printed. 2A.5 step 6e now calls it. Its output gains the identity-type column.
[scripts/test_trail_events.py](../scripts/test_trail_events.py) builds synthetic gzipped logs
at test time.

**Local checks.**
- `python3 -m unittest discover -s scripts -v`: 17 tests pass under Python 3.12.3 (WSL),
  7 of them new.
- All 33 new or changed runbook bash blocks (2A.4 4d, 2A.5 6e, and 31 in 2A.6) pass
  `bash -n`, and shellcheck 0.9.0 is clean at `--severity=warning`. The 2A.6 blocks
  concatenated in order give only info-level notes.
- An offline harness with a stubbed `aws` exercised the helpers and the riskiest blocks: the
  root audit (clean and with credentials present), a refused `assume-root` (masked error),
  1c with `TARGET` unset, 2b's save-once original, 2c and 2d with read-back, 2d without a
  saved original, 3b with an `Active` key, a wrong last 4, and the right one, and 6e with and
  without an event. Each behaved as designed.
- The account-ID guard passed, and gitleaks 8.30.1 found no leaks in the staged change.

**Unverified at the time.** The [run](#phase-2a6-root-access-and-break-glass-applied-2026-12-09) settled most of these; its record lists what's still open.
- The exact actions in `IAMAuditRootUserCredentials` and `IAMDeleteRootUserCredentials`.
  Step 1a prints the first and stops on a missing action.
- Whether the delegated administrator (Security) may run `assume-root` against its own
  account. The fallback is Management.
- Which Region folder the root `ConsoleLogin` lands in, whether `AssumeRoot` also appears
  under the target account's prefix, and whether the console deny test leaves a refused
  `AssumeRole` in Management. Step 6 searches and records them.
- Whether `deactivate-mfa-device` works without a user name in a root session (1c, only if
  needed).
- The deny test depends on the Management IAM user's own policies. If they don't allow
  `sts:AssumeRole`, the failure doesn't prove the trust condition; the 2d read-back does.

#### 2A.6 review follow-up (2026-12-09)

The architect reviewed PR #12 after it merged: the design and the blocks are sound. Four
additions, all **before step 2 runs**; steps 1, 3, and 4 are unaffected. Still written, not
run: no AWS, Terraform, or Packer command ran.
- **2a2, role usage in the last 90 days** (read-only, per account, before 2d). CloudTrail
  event history in `us-east-1` and `us-east-2`, by the role's name and ARN, under
  `cloudguard-readonly-lab` / `-security` (fallback `lab-admin` / `security-admin`). It
  prints each event with a masked principal and a summary of distinct principals. Expected:
  no events, or only the Management SSO administrator (also recognised by its role ID when
  the caller appears as `AWSAccount`) and the member account's own SSO roles reading the
  role. **Any other principal stops step 2** until the operator decides.
- **2a3, deny-test pre-check** (read-only, before 2d). `simulate-principal-policy` for the
  single Management IAM user, `sts:AssumeRole` on both roles, under
  `cloudguard-readonly-mgmt` (fallback `cloudguard-admin`). `allowed` for both makes the 2e
  console deny test real evidence of the trust condition; otherwise the 2d read-back is the
  evidence. 2e's deny text now refers to it.
- **2d re-check**, a standalone read-only block (`RECHECK=lab|security`). It replaces the
  note that pointed at lines inside 2d.
- **6f, the root sessions' own actions** in Lab and Security (all Region folders, identity
  type `Root`): one `GetLoginProfile`, `ListAccessKeys`, `ListSigningCertificates`, and
  `ListMFADevices` per audit session, plus the 1c deletes if 1c ran. `GetLoginProfile` shows
  `NoSuchEntity` when no password exists. Step 7 lists what to record from 2a2, 2a3, and 6f.
- D-028's consequences now say 2A.6 verifies the 90-day usage before applying the trust.

**Checks.** All 38 bash blocks in 2A.4 4d, 2A.5 6e, and 2A.6 pass `bash -n` and shellcheck
0.9.0 at `--severity=warning`. A stubbed-`aws` run exercised the five new blocks: 2a2 with
only expected callers (passes), with an IAM user `AssumeRole` (stops, user masked to its
first character), 2a3 with `allowed` and `implicitDeny`, the re-check with a valid and an
invalid `RECHECK`, and 6f. No unmasked account ID, user name, or email appeared. The unit
tests, account-ID guard, and gitleaks passed.

**Unverified at the time** (the [run](#phase-2a6-root-access-and-break-glass-applied-2026-12-09) settled all but the `ResourceName` form). Whether `SecurityAudit` allows `cloudtrail:LookupEvents` and
`iam:SimulatePrincipalPolicy` (fallbacks are written); which `ResourceName` form event
history indexes for an IAM role (2a2 queries both); how a cross-account `AssumeRole` caller
appears in the role account's history (2a2 handles `AssumedRole` and `AWSAccount`); and the
identity type CloudTrail gives a root session's IAM calls (6f says what to do if `Root`
matches nothing).

### 2A.4 and 2A.5 follow-ups recorded (2026-12-09)

The operator ran both follow-ups on 2026-12-09, about 02:55–03:00 UTC, from `main` `29cac6f`,
under `security-admin` with an STS check. **Both passed.**

**2A.5 step 6e re-run.** The block from `main` ran unchanged and read the Management
`us-east-1` log files for 2026-12-08 from the Security log bucket.
- `START_TIME` was `2026-12-08T05:50:00Z`. The original step 3 timestamp wasn't kept. 05:50Z
  is before the apply (first event 05:57:37Z), and no other Organizations write happened in
  between.
- Result: `OK counts: CreateOrganizationalUnit=5, MoveAccount=2, TagResource=2,
  UntagResource=2, EnablePolicyType=1`, exactly the expectation.
- Each of the 3 `ConcurrentModificationException` creates (Security, Workloads, Production)
  has a later `OK` create for the same OU name: direct evidence of the provider's retry, in
  agreement with step 4 (no extra OUs).
- `EnablePolicyType` is at **2026-12-08T06:06:24Z**, the exact enablement time recorded in
  step 5.
- This was the first successful end-to-end run of the step 6e script.

**2A.4 step 4d re-run, all three accounts.** `validate-logs --trail-arn <org trail>
--account-id <acct>`, window `2026-12-08T03:39:53Z` (trail apply) → `2026-12-09T02:00:00Z`
(fixed end time), output masked with `sed`.

| Account | Results found to | Digest files | Log files |
| --- | --- | --- | --- |
| Management …6328 | 2026-12-09T01:39:53Z | 23/23 valid | 24/24 valid |
| Security …1976 | 2026-12-09T02:00:00Z | 24/24 valid | 144/144 valid |
| Lab …1626 | 2026-12-09T01:42:58Z | 23/23 valid | 2/2 valid |

- No invalid or missing digest or log file across about 22 hours. This now covers real log
  files, not just the first digest.
- "Results found to" stops at each account's last hourly digest inside the window. That's
  normal.
- The loop is now the recommended form in [RUNBOOK 4d](RUNBOOK.md#step-4--verify).

**Note for the record (no change made).** At 2026-12-09T02:55:30Z the operator ran the 2A.5
step 3 apply block by mistake, intending to recover the timestamp. It failed at "Failed to
load structure.tfplan as a plan file" (`$R` unset, plan file deleted after the 2026-12-08
apply), before any backend, provider, or AWS call; its only AWS call was the read-only
`sts get-caller-identity`. Nothing changed. RUNBOOK 6e now says never to re-run step 3 to
obtain `START_TIME`.

### Phase 2A.5 organization structure applied (2026-12-07/08)

**How it ran.** The operator ran every step from merged `main` by following
[RUNBOOK, Phase 2A.5](RUNBOOK.md#phase-2a5--organization-structure), with an STS account check
before each AWS step. IDs are masked: Management …6328, Security …1976, Lab …1626; the root
is `r-…` and OUs are `ou-…`.

**Pre-apply.**
- **Step 0a.** The account names matched `main.tf` (`Security`, `Lab`). Both accounts carried
  a hand-applied, misspelled tag `Enviornment`, with the values `Security` and `Lab`. The
  account emails were written to the Git-ignored `.env.local` from `describe-account`.
- **Orphaned state lock.** The first plan attempt failed with an orphaned S3 lock: 412
  `PreconditionFailed`, with Lock Info showing the operator's own run, created the same
  second. `pgrep` confirmed no Terraform process, and the lock was removed with
  `force-unlock`
  ([runbook](RUNBOOK.md#troubleshooting--orphaned-state-lock-412-preconditionfailed)).
- **Tag decision.** The first successful plan would have deleted the `Enviornment` tag. The
  decision was to replace it with a correctly spelled `Environment` key, keeping the same
  values (PR #10, merged as `c7a00e5`). The stale plan was discarded.

**Step 1.** `lockcheck`: 0 new hashes.

**Step 2, plan** (from `c7a00e5`).
- `Plan: 2 to import, 5 to add, 2 to change, 0 to destroy.`
- Per account: `parent_id` root → OU; tags `- Enviornment` and `+ Environment`, plus the
  four default tags.
- `~ email = (sensitive value)` with "The value is unchanged": a change of sensitivity only.
- The extra `close_on_deletion = false` and `create_govcloud = false` **did** appear on both
  imported accounts. That answers the runbook's open question.
- No warning from the trusted-access check.

**Step 3, apply.** Applied at about 2026-12-08T05:57Z. The plan file, which contained the
emails, was deleted afterwards.

**Step 4, structure** (read-only).
- Under the root: the Security, Sandbox, and Workloads OUs. Under Workloads: NonProduction
  and Production.
- Parents: …1976 → Security OU, …1626 → Sandbox OU, …6328 → root.

**Step 5, SCP policy type.** A pre-check showed no policy types enabled. The type was enabled
at 2026-12-08T06:06:24Z with the CLI under `cloudguard-admin`. Its status went from
`PENDING_ENABLE` to `ENABLED`.

**Step 6, verification.**
- **6a.** `SERVICE_CONTROL_POLICY ENABLED`.
- **6b.** `FullAWSAccess` is attached to all 8 targets: the root, the 5 OUs, …1976, and
  …1626.
- **6c.** All eight CLI profiles return their expected SSO role. Under `lab-admin`,
  `ec2 describe-vpcs` returned 1 VPC. Under `security-admin`, `s3api list-buckets` returned
  3 buckets.
- **6d.** Security is still the IAM delegated administrator (D-024), and the trail still has
  `IsLogging = True` (D-025).
- **6e.** The organization trail recorded the changes. This read the Management `us-east-1`
  logs from the Security log bucket, under `security-admin`.

  | Event | Recorded |
  | --- | --- |
  | `CreateOrganizationalUnit` | 5 OK, one per OU, plus 3 `ConcurrentModificationException` |
  | `MoveAccount` | 2 OK |
  | `TagResource` / `UntagResource` | 2 each: the tag fix |
  | `EnablePolicyType` | Not yet delivered at the 06:13Z check. 1 OK at 06:06:24Z on the 2026-12-09 re-run (read about 02:55–03:00 UTC) |

  - The 3 `ConcurrentModificationException` events were parallel creates that Organizations
    refused and the provider retried automatically. No extra OUs exist (step 4).
  - **Audit property.** The trail captured the failed attempts as well as the successes.
    That's the intended property of the D-025 trail: refused calls are evidence too.
  - **Follow-up closed (2026-12-09):** the re-run found the `EnablePolicyType` event and
    exactly the expected `OK` counts
    ([record](#2a4-and-2a5-follow-ups-recorded-2026-12-09)).

**Result.** 2A.5 is complete. The D-023 structure is in place, Security and Lab sit in their
OUs, and the SCP policy type is enabled with only `FullAWSAccess` attached. Effective
permissions are unchanged. No custom SCP exists (2A.7).

### Phase 2A.5 organization structure code (2026-12-08)

**Written, not applied, at the time.** No AWS CLI, `terraform` (including `init`, `fmt`,
`validate`, and `plan`), or Packer command ran in this task. The root was applied later; see
[Phase 2A.5 organization structure applied](#phase-2a5-organization-structure-applied-2026-12-0708).

**Decision.** [D-027](DECISIONS.md#d-027--organization-management-boundary), the organization
management boundary (Accepted 2026-12-08):
- Terraform manages the OUs and the OU placement of member accounts.
- `aws_organizations_organization` is read through its data source only. Trusted access,
  policy types, and the feature set change only through reviewed CLI steps. This settles the
  2A.4 warning: the `cloudtrail`, `iam`, and `sso` trusted principals are never in a
  Terraform list.
- Existing accounts are imported, with `prevent_destroy` and `close_on_deletion = false`.
  Emails come from `.env.local`. The Management account isn't managed.

**The root.** [terraform/organization/structure/](../terraform/organization/structure/README.md)
(Management, persistent) follows the D-026 conventions:
- partial `backend "s3" {}`, key `organization/structure/terraform.tfstate`, reusing
  `backend.management.hcl`
- `required_version >= 1.10` and `hashicorp/aws ~> 6.57.0`. The committed lock file is a
  byte-for-byte copy of the bootstrap lock file (`cmp` verified).
- `allowed_account_ids = [var.expected_account_id]`, and the tag `Purpose = org-structure`

| Resources | Detail |
| --- | --- |
| 5 OUs | `Security`, `Sandbox`, and `Workloads` under the root; `NonProduction` and `Production` under Workloads. Each has `prevent_destroy`. |
| 2 imported accounts | `security` (name `Security`, to the Security OU) and `lab` (name `Lab`, to the Sandbox OU). `import` blocks take the IDs from variables. `prevent_destroy`, `close_on_deletion = false`, and `ignore_changes = [role_name, iam_user_access_to_billing]`. |
| `check "trusted_access_intact"` | Warns at plan time if `cloudtrail`, `iam`, or `sso` trusted access is missing. It changes nothing. |

- **Inputs.** The five ID and email inputs are validated. The emails are `sensitive`. The
  account-ID validations refuse the Management ID and duplicates.
- **Outputs.** `root_id`, `organizational_unit_ids`, and `account_parents`.

**Procedure.** [RUNBOOK, Phase 2A.5](RUNBOOK.md#phase-2a5--organization-structure), steps 0–7:
- Step 0 fills the two account emails in `.env.local` read-only and shows them masked. It
  also stops if an account's current name isn't `Security` or `Lab`, and prints existing tag
  keys.
- The SCP policy type is enabled with the CLI (step 5). Step 6 verifies the 8 `FullAWSAccess`
  attachments, the eight CLI profiles, D-024 and D-025, and the CloudTrail events.
- Step 7 is the rollback.

`.env.example` has placeholders for `CLOUDGUARD_SECURITY_ACCOUNT_EMAIL` and
`CLOUDGUARD_LAB_ACCOUNT_EMAIL`.

**CI.** The root was added to `TERRAFORM_ROOTS`. checkov adds no findings (150 passed, 29
failed, [baseline](designs/checkov-baseline.md) unchanged).

**Local checks.** These used the same throwaway WSL tools as 2A.3 and 2A.4.
- tflint 0.66.0 with the AWS ruleset 0.50.0: passed on the new root.
- checkov 3.4.14: 1 passed, 0 failed on the new root.
- The 15 new runbook bash blocks pass `bash -n`, and shellcheck 0.9.0 is clean at
  `--severity=warning`. The `.env.local` placeholder replacement and email masking in step 0
  were tested offline against a fake file.
- The account-ID guard passed. gitleaks 8.30.1 found no leaks.
- `terraform fmt` wasn't run, because this task excluded Terraform commands. A script that
  applies `fmt`'s alignment rules found no issues; it also passes the existing fmt-clean
  roots. CI's `fmt -check` is the real check.

**Unverified at the time.** The
[apply](#phase-2a5-organization-structure-applied-2026-12-0708) resolved all of these: the
names matched, the plan counts held, the tag key was replaced by PR #10, and the
`close_on_deletion`/`create_govcloud` extra did appear.
- `terraform init` and `validate` run only in CI. In particular, `validate` must accept the
  `import` blocks whose `id` is a variable (supported since Terraform 1.6).
- **The exact plan counts.** The expected `2 to import, 5 to add, 2 to change, 0 to destroy`
  is reasoned from the provider's behavior, not observed. Specifically:
  - Import must read the accounts with no diff on `name` and `email`. That needs the current
    names to be exactly `Security` and `Lab`. Discovery didn't record the names; step 0
    checks them.
  - Any existing account tags would show as removals, because the root sets only the default
    tags. Step 0 prints existing tag keys. Resolved: see the pre-apply fix below.
  - `close_on_deletion` and `create_govcloud` might show as set to `false` on import. These
    are Terraform-only arguments, and the runbook lists this as the one acceptable extra.
- Whether `CloudGuardReadOnly` (`SecurityAudit`) can call `cloudtrail lookup-events` and every
  `organizations` read used in steps 4–6. The runbook falls back to `cloudguard-admin` and has
  the operator record it.

**Pre-apply fix (2026-12-08, `fix/2a5-account-tags`, merged as PR #10 `c7a00e5`).**
- **Decision: account tags.** Security and Lab carry a hand-applied, misspelled `Enviornment`
  tag. Each account resource now declares `Environment` with the same value (`Security`,
  `Lab`). The first apply deliberately removes `Enviornment` and adds `Environment`. The plan
  counts are unchanged.
- **Orphaned state lock.** On 2026-12-08 an operator run failed with "Error acquiring the
  state lock … 412 PreconditionFailed". The lock was the run's own, left behind when the S3
  lock upload was retried. It's cleared with `terraform force-unlock` after `pgrep -a
  terraform` shows no process
  ([runbook](RUNBOOK.md#troubleshooting--orphaned-state-lock-412-preconditionfailed)).

### Phase 2A.4 organization trail applied (2026-12-07/08)

**How it ran.** The operator ran every step by following
[RUNBOOK, Phase 2A.4](RUNBOOK.md#phase-2a4--organization-trail). Each change was applied from a
reviewed saved plan, after an STS check of the target account. Account IDs are masked:
Management …6328, Security …1976, Lab …1626. The organization ID is `o-…s8x9`.

**Step 1, trusted access** (Management, `cloudguard-admin`).
- `cloudtrail.amazonaws.com` was enabled in AWS Organizations on 2026-12-07.
- Verified read-only: the enabled service principals are `cloudtrail`, `iam`, and `sso`.

**Step 2, log bucket root** (Security, `security-admin`).
- `lockcheck`: 0 new hashes.
- Plan: **7 to add, 0 to change, 0 to destroy**. The bucket policy's `aws:SourceArn` is the
  Management trail ARN in `us-east-2`.
- Applied. Bucket: `cloudguard-org-trail-…1976`.
- **Saved-plan evidence.** The apply warned that a stray shell `TF_VAR_expected_account_id`
  was ignored, because a saved plan fixes its variables. The stray value was Management's,
  left over from the bootstrap session. The applied plan used the Security value. This shows
  the saved-plan discipline protecting the apply. The runbook's step 0 now unsets such
  variables first.

**Step 3, trail root** (Management, `cloudguard-admin`).
- `lockcheck`: 0 new hashes.
- Plan: **1 to add**. It is an organization trail, multi-Region, with global service events,
  log file validation, and a Management-events-only selector. It has no KMS key, SNS topic,
  CloudWatch Logs delivery, or Insights.
- Applied at **2026-12-08T03:39:53Z**. Trail: `cloudguard-org-trail`, home Region `us-east-2`.

**Step 4, verification.**
- **4a.** `IsLogging` is `True` (`cloudguard-readonly-mgmt`).
- **4b.** Log objects arrived for all three accounts under
  `AWSLogs/o-…s8x9/<account>/CloudTrail/`. The listing worked under
  `cloudguard-readonly-security`; no admin profile was needed.

  | Account | First check | About 25 minutes later |
  | --- | --- | --- |
  | Management …6328 | 4 | — |
  | Security …1976 | 1 | — |
  | Lab …1626 | 0 | 2 |

- **4c.** Security and Lab both report the organization trail as `True True us-east-2`
  (`cloudguard-readonly-security`, `cloudguard-readonly-lab`).
- **4d.** `validate-logs` under `security-admin`, run from Security, resolved the
  organization trail and reported "1/1 digest files valid" for the initial window. This
  closes the "unverified" note in the [2A.4 code record](#phase-2a4-organization-trail-code-2026-12-07).
  - Follow-up closed (2026-12-09): the re-run over all three accounts found every digest and
    log file valid ([record](#2a4-and-2a5-follow-ups-recorded-2026-12-09)).

**Step 5, deny tests.**
- **5a.** `head-object` on a real log object under `cloudguard-readonly-security` returned
  **403 Forbidden**. This is an IAM-side deny: `SecurityAudit` has no `s3:GetObject`.
- **5b.** `delete-object` on a non-existent key under `security-admin` returned
  **AccessDenied** "with an explicit deny in a resource-based policy", twice. This is the
  `DenyLogDeletion` bucket policy denying an administrator.

**Runbook fixes from this run.**
- The 5a key-selection command (`list-objects-v2 … --query 'Contents[0].Key'`) returned
  `None` or an empty value under CLI pagination. It's replaced with an `aws s3 ls | awk` form.
- Step 0 now unsets stray `TF_VAR_*` and `AWS_PROFILE` values from earlier sessions.
- 4d is no longer marked unverified.

**Still open.**
- **Step 6**, retiring the stopped `app-logging` trail and its bucket, log group, and KMS key,
  is a separately authorized follow-up.
- The optional 4d re-run. Closed 2026-12-09.

**Gate.** The organization trail is recording, so the D-025 precondition for 2A.5 is met.

### Phase 2A.4 organization trail code (2026-12-07)

**Written, not applied, at the time.** No AWS CLI, `terraform init`, `plan`, `apply`, or
Packer command ran in this task. The roots were applied later; see
[Phase 2A.4 organization trail applied](#phase-2a4-organization-trail-applied-2026-12-0708).

**The two roots.** Both are persistent and follow the D-026 conventions:
- partial `backend "s3" {}`
- `required_version >= 1.10` and `hashicorp/aws ~> 6.57.0`, unchanged under the freeze
- `allowed_account_ids = [var.expected_account_id]`
- the tags `Purpose = org-trail` and `Lifecycle = persistent`

| Root | Account | State key | Creates |
| --- | --- | --- | --- |
| [terraform/org-trail/log-bucket/](../terraform/org-trail/log-bucket/README.md) (root A) | Security | `org-trail/log-bucket/terraform.tfstate` | 7 resources: bucket `cloudguard-org-trail-<SECURITY_ACCOUNT_ID>` with `prevent_destroy`, `BucketOwnerEnforced`, public access block, versioning, SSE-S3, lifecycle, and bucket policy |
| [terraform/org-trail/trail/](../terraform/org-trail/trail/README.md) (root B) | Management | `org-trail/trail/terraform.tfstate` | 1 resource: a multi-Region organization trail with log file validation and a Management-events-only advanced selector. No KMS, CloudWatch Logs, SNS, or Insights. |

**Root A's bucket policy** follows AWS's documented policy for organization trails:
- `DenyInsecureTransport`
- `AWSCloudTrailAclCheck` and `AWSCloudTrailWrite`, both limited by `aws:SourceArn` to the
  Management trail ARN. Writes are allowed only under `AWSLogs/<MANAGEMENT_ACCOUNT_ID>/` and
  `AWSLogs/<ORG_ID>/`, with `bucket-owner-full-control`.
- `DenyLogDeletion`, which denies object and version deletes to every principal. S3
  lifecycle expiry isn't subject to the bucket policy.

**Lifecycle.** Objects expire after 365 days, and noncurrent versions 30 days after that.
- Expired delete markers are removed by a **second** lifecycle rule. S3 rejects
  `expired_object_delete_marker` in the same `expiration` block as `days`, so the
  single-rule form in the task spec would have failed at apply.
- Incomplete multipart uploads are aborted after 7 days.

**Inputs** come from `.env.local`. `.env.example` now includes `CLOUDGUARD_ORG_ID`. The
bootstrap README's `.env.local` generator doesn't write it; RUNBOOK step 0 adds it, using a
read-only call under `cloudguard-readonly-mgmt`.

**Lock files.** Both roots have a committed `.terraform.lock.hcl`, copied byte-for-byte from
the bootstrap root: `hashicorp/aws` 6.57.1, with hashes identical to the September Phase 1
lock files.
- Without a committed lock file, CI's `init -backend=false` would resolve `~> 6.57.0` to the
  newest 6.57.x. That would break the HCSEC-2026-64 freeze.
- The runbook's `lockcheck` confirms the operator's `init` leaves each lock file unchanged and
  adds no new hashes. It was tested locally: it passes on both roots and catches a changed
  hash.

**Procedure.** See [RUNBOOK, Phase 2A.4](RUNBOOK.md#phase-2a4--organization-trail). It covers,
in order: environment, trusted access, root A, root B, verification, deny tests, and the
`app-logging` retirement design.
- **2A.5 warning.** When `aws_organizations_organization` is imported into Terraform,
  `aws_service_access_principals` must list `cloudtrail.amazonaws.com`, `iam.amazonaws.com`,
  and `sso.amazonaws.com`.

**CI.** Both roots were added to `TERRAFORM_ROOTS`. checkov now reports 29 findings
(149 passed). The [baseline](designs/checkov-baseline.md) adds #23–#29: 1 fix later
(access logging, Phase 2B) and 6 accepted.

**Local checks.** These used the same throwaway WSL tools as 2A.3.
- `terraform fmt -check`: passed.
- tflint 0.66.0 with the AWS ruleset 0.50.0: passed on both roots.
- checkov 3.4.14: 7 new findings, all triaged.
- All 18 runbook bash blocks pass `bash -n`, and shellcheck at `--severity=warning` is clean.
- The account-ID guard passed. gitleaks 8.30.1 found no leaks in the staged change or in the
  full history.
- Not run locally: `terraform init` and `validate` (CI only). Nothing was checked against
  AWS. In particular, `validate-logs` run from the Security account for an organization
  trail (runbook step 4d) was unverified. The apply run
  [verified it](#phase-2a4-organization-trail-applied-2026-12-0708).

### HCSEC-2026-64 response (2026-12-07)

**The bulletin.**
- HashiCorp disclosed potentially malicious activity in its CI systems. It was detected on
  2026-12-05 and may involve build and signing credentials.
- HashiCorp reports no evidence that published releases were compromised, and has restricted
  new releases.
- [HCSEC-2026-64 bulletin](https://discuss.hashicorp.com/t/hcsec-2026-64-security-update-regarding-hashicorp-ci-systems/78844)

**What was verified.**
- **Provider lock hashes.** The new bootstrap lock file pins `hashicorp/aws` 6.57.1. All 17 of
  its `h1:` and `zh:` hashes are already present in the four Phase 1 lock files, which were
  committed between 2026-09-06 and 2026-09-16 and have not changed since. The operator's
  check with `comm` found 0 new hashes, and an agent re-check from Git history agreed.
  The reusable form of that check is `lockcheck` in
  [RUNBOOK Phase 2A.4, step 0](RUNBOOK.md#step-0--environment). Run it after every `init`
  of a new root while the freeze lasts.
- **`darwin_arm64` `h1:` hash (2026-12-15).** On the macOS workstation, `terraform init` of
  `terraform/organization/structure` (no `-upgrade`) verified the `darwin_arm64` package of
  `hashicorp/aws` 6.57.1 against the September `zh:` hashes. It then added one `h1:` line for
  that platform, `h1:Mz2BVjntgeXCYLdhPCpgTBvGNPmxJBJxqq5M4r27Hc8=`. No new version was
  installed. An agent recomputed that `h1:` from the installed package directory, and it
  matched.
  - The same line was added by reviewed PR to all eight lock files, including the four
    Phase 1 files. Nothing else changed.
  - The Phase 1 reference set is now 18 hashes: 2 `h1:` (`linux_amd64` and `darwin_arm64`)
    plus the 16 September `zh:` hashes, which are unchanged.
  - `lockcheck` now ends with `lockcheck PASS` or `lockcheck FAIL: <reason>`. It reports new
    hashes separately from a lock file that differs from the committed copy.
- **CI actions.** The workflow pins `hashicorp/setup-terraform` v4.0.1 and
  `hashicorp/setup-packer` v3.4.0 to full commit SHAs. Those commits are dated 2026-05-12 and
  2026-06-23, and both tags still point to them.
- **Packer amazon plugin.** It is now pinned to exactly `1.8.2` in
  [packer/wazuh-ami.pkr.hcl](../packer/wazuh-ami.pkr.hcl), the version recorded for the
  validated Phase 1 build. The previous constraint `~> 1` would have let CI's `packer init`
  pick up a release published after 2026-12-05.

**Desktop Terraform binary (found 2026-12-16).**
- **What happened.** The desktop's Terraform was the Snapcrafters snap, not HashiCorp's
  release, and it tracked `latest/stable`. On 2026-12-11 at 17:19 PST it refreshed itself from
  1.17.2 (revision 968) to 1.17.3 (revision 980), a new Terraform version during the freeze.
- **How it was caught.** RUNBOOK step 0c's version check, before root 1's state migration
  ([record](#phase-1-state-migration-root-1-migrated-and-verified-2026-12-17)).
- **No state was written by 1.17.3.** All six S3 states report `terraform_version` 1.17.2:
  the three bootstrap states, the log bucket, the trail, and the organization structure.
  Root 1's local state does too.
- **Replaced on 2026-12-16** with HashiCorp's official `terraform_1.17.2_linux_amd64.zip` in
  `/usr/local/bin`. Its SHA-256,
  `e6f16b2f0b137ee5729caa8c4e79a3bae4ee261acd198a1fcfa8584a6296605b`, was checked against
  the published `SHA256SUMS`. The snap was removed.
- **`jq`** was installed on the desktop with apt.
- **Follow-up:** the WORKSTATION_SETUP backlog (now [WORKSTATION_SETUP.md](WORKSTATION_SETUP.md)). No snap or
  auto-updating Terraform, and `jq` on every workstation.

**Freeze until HashiCorp confirms credential rotation.**
- no `terraform init -upgrade`
- no new Terraform, provider, Packer, or plugin versions
- no AMI rebuild

The freeze is also listed under [Do NOT work on yet](#do-not-work-on-yet). Lifting it is a
separate, recorded decision.

### D-026 state backends bootstrapped (2026-12-07)

**What the operator did.**
- Applied [terraform/bootstrap/state-backend/](../terraform/bootstrap/state-backend/README.md)
  in Security, then Lab, then Management.
- Each apply used a reviewed saved plan. Each plan showed "7 to add, 0 to change, 0 to destroy"
  and was confirmed before apply, after an STS check of the target account.
- Afterwards, each account's bootstrap state was moved into its new bucket with
  `terraform init -migrate-state`.

**Buckets.** One `cloudguard-tfstate-<ACCOUNT_ID>` bucket per account, all in `us-east-2`:

| Account | ID (masked) | Verified (PT) |
| --- | --- | --- |
| Security | …1976 | 12:24 |
| Lab | …1626 | 13:12 |
| Management | …6328 | 14:37 |

**Evidence, for each account.**
- **Allow case.** `terraform plan -detailed-exitcode` returned 0, reading state from S3 under
  the account's `AdministratorAccess` profile.
- **State object.** `bootstrap/state-backend/terraform.tfstate` (17,735 bytes) is present.
- **Deny case.** `s3api head-object` on the state object was refused under that account's
  `cloudguard-readonly-*` profile. This shows the bucket policy's object-access deny works.

**Local files.**
- The local bootstrap state and saved-plan files were deleted after verification.
- The Git-ignored `backend.security.hcl`, `backend.lab.hcl`, and `backend.management.hcl`
  remain on the operator workstation.
- `.env.local` was generated from the existing `~/.aws/config` SSO profiles with
  `aws configure get sso_account_id`. It is Git-ignored, as confirmed with `git check-ignore`.
- The provider lock file `terraform/bootstrap/state-backend/.terraform.lock.hcl` pins
  `hashicorp/aws` 6.57.1. It came from the operator's `init` and is now committed.

**CI and branch protection.**
- All eight CI jobs are green on `main`.
- The GitHub ruleset "Protect Main" applies to the default branch:
  - a pull request is required, with 0 approvals
  - the eight CI checks are required, with GitHub Actions as their source
  - force pushes are blocked and deletion is restricted
  - the bypass list is empty
- Merged head branches were deleted.

**Unchanged.** The SprintOps state bucket in Management was not touched (D-026).

**2A.3 gate: met.** The backup is verified, the backend design and the live backends are in
place, and CI is enforced on `main`. New Phase 2A roots may now be written against the new
backends. Applying them still needs explicit authorization. The
[2A.3 follow-ups](ROADMAP.md#phase-2a--multi-account-governance--identity-engineering) stay
open as separately authorized tasks.

### Phase 2A.3 IaC safety baseline (December 7)

**Encrypted off-machine state backup (operator, 2026-12-06/07).**
- Encryption: gpg, AES-256 symmetric.
- Contents: all local Terraform state and state backups, the saved plans, and
  `.cloudguard-build/`.
- Verification: a full decrypt and listing. The plaintext archive was shredded afterwards.
- Stored off-machine. The location is deliberately not recorded here.

This satisfied the 2A.3 backup deliverable for the local state of that time. Take a fresh
backup before each state migration (D-026). **Update, 2026-12-21:** this backup can't be
decrypted, because its passphrase wasn't retained. The 2026-12-17 backup is the baseline,
with its decrypt verified on 2026-12-21. Backups are now kept in `manual-backups/` in
Security's state bucket
([D-030](DECISIONS.md#d-030--encrypted-manual-state-backups-in-securitys-state-bucket)).

**`packer-build` workspace.** The operator switched the local `terraform/packer-build/`
workspace selection to `security`, the workspace that holds the live Security state. The
empty Management `default` workspace is kept for archiving (D-026).

**Delivered in the repository.** Nothing was applied, and no AWS, `terraform init`, `plan`,
or Packer command ran.
- [D-026](DECISIONS.md#d-026--per-account-terraform-state-backends) per-account state
  backends:
  - one `cloudguard-tfstate-<ACCOUNT_ID>` bucket per account
  - native S3 locking and partial backend configuration
  - the Phase 1 migration and recovery-drill plan
- [terraform/bootstrap/state-backend/](../terraform/bootstrap/state-backend/README.md):
  - the bootstrap root, with an account guard, `default_tags`, and `prevent_destroy`
  - a bucket policy built from `data.aws_caller_identity`
  - a step-by-step bootstrap and self-migration procedure
  - Its `.terraform.lock.hcl` was generated by the operator's first `init` and committed
    with the [bootstrap record](#d-026-state-backends-bootstrapped-2026-12-07).
- [.github/workflows/ci.yml](../.github/workflows/ci.yml): baseline CI. It has eight jobs and
  uses no AWS credentials or secrets. All actions are SHA-pinned.
- [scripts/check_account_ids.sh](../scripts/check_account_ids.sh): the account-ID guard.
- [docs/designs/2A3-iac-safety-baseline.md](designs/2A3-iac-safety-baseline.md):
  - account guards and `prevent_destroy` for the Phase 1 roots, with exact diffs
  - Packer execution role tag conditions, with a test plan
  - account settings, with CLI and Terraform forms and rollbacks
  - the authorization map
- [docs/designs/checkov-baseline.md](designs/checkov-baseline.md): 22 findings, 10 fix
  later and 12 accepted.
- Hygiene: `.gitignore` covers `backend.hcl`, `*.pkrvars.hcl`, logs, and Python environments.
  `.gitattributes` is de-duplicated. `.terraform-version` is `1.17.2`. A shared `.tflint.hcl`
  was added.

**Local checks on 2026-12-07.** The CI jobs themselves first run on the PR. The tools ran in
WSL, from a throwaway cache outside the repository.
- `terraform fmt -check` and `packer fmt -check` passed.
- tflint v0.66.0 with the AWS ruleset 0.50.0 passed on all five roots.
- shellcheck 0.9.0 passed at `--severity=warning`, including the rendered template.
- gitleaks 8.30.1 found no leaks in the full history.
- checkov 3.4.14 reproduced the 22-finding baseline.
- The account-ID guard passed, and caught a planted test value.
- Not run locally: `terraform init`/`validate`, `packer init`/`validate`, and the Python unit
  tests. This task excluded them, so they're verified only in CI.

### Phase 2A.1 read-only discovery (December 7)

**Prerequisite completed: the `CloudGuardReadOnly` permission set.**
- The operator created it in IAM Identity Center (Management, home region `us-east-2`) on
  2026-12-07.
- It uses only the AWS managed `SecurityAudit` policy, with no inline policy and no
  permissions boundary, and a 1-hour session.
- It is assigned directly to the operator's user in Management, Security, and Lab. The
  CLI profiles are `cloudguard-readonly-mgmt`, `cloudguard-readonly-security`, and
  `cloudguard-readonly-lab`.
- **Operator allow/deny check**, before discovery:
  - **Allow.** `sts get-caller-identity` returned the `AWSReservedSSO_CloudGuardReadOnly`
    role in Management, Security, and Lab. Management first returned `ForbiddenException`
    ("No access") until its missing assignment was added.
  - **Deny.** `ssm put-parameter` under `cloudguard-readonly-lab` returned
    `AccessDeniedException` ("no identity-based policy allows the ssm:PutParameter
    action").
- **Corroborating evidence from discovery:**
  - STS confirmed each profile is the `AWSReservedSSO_CloudGuardReadOnly_*` role in its
    expected account.
  - 130 of 146 read calls succeeded.
  - `ce:GetCostAndUsage` was denied, as expected.
  - Discovery attempted no write, so it adds no write-deny evidence of its own.

**How discovery ran.** The operator authorized the read-only CLI use and ran `aws sso login`.
- The agent ran AWS CLI v2 from WSL Ubuntu. Windows has no `aws` on `PATH`.
- A wrapper allowed only `describe-`, `get-`, `list-`, and `sts get-caller-identity`, and
  only the three read-only profiles. It never had to refuse a call.
- No Terraform, Packer, or repository script ran.
- The raw JSON and the masked report stay outside the repository, on the operator
  workstation. The raw discovery evidence now lives in the operator's WSL home
  (`~/cloudguard-discovery-raw`), not on `F:`.

**Sanitized summary.** Account IDs are placeholders.

| Area | Observed |
| --- | --- |
| Organization | Feature set `ALL`. Management `<MANAGEMENT_ACCOUNT_ID>` joined by invitation. Security and Lab were created by Organizations on 2026-09-08. |
| Topology | **No OUs.** All three accounts sit directly under the root. The charter's candidate tree doesn't exist yet. |
| Policies | **No policy types enabled at the root.** No SCP, RCP, tag, backup, AI opt-out, or declarative policy is attached anywhere. Only the AWS managed `FullAWSAccess` SCP object exists. |
| Trusted access and delegation | `sso.amazonaws.com` (2026-09-06) and `iam.amazonaws.com` (2026-11-22). **Security `<SECURITY_ACCOUNT_ID>` is the delegated administrator for IAM** (2026-11-22). |
| Root access | IAM organization features `RootCredentialsManagement` and `RootSessions` are **enabled** (centralized root access). Management root: MFA on, no access keys. Member root MFA reports 0 and no keys. Whether member root credentials exist can't be read under `SecurityAudit`. |
| Identity Center | One instance in `us-east-2`. Four permission sets, none with a boundary. Assignments: `AdministratorAccess` to 1 group in all three accounts. `CloudGuardOperator` (inline: assume the Security Packer role) to 1 group in **Security and Management**. `LabOperator` (`PowerUserAccess`) to 1 group in Lab. `CloudGuardReadOnly` to 1 user in all three. That's 3 groups and 1 user in total. |
| Cross-account roles | `OrganizationAccountAccessRole` exists in Security and Lab and trusts `<MANAGEMENT_ACCOUNT_ID>:root` **with no condition**. The Phase 1 Packer execution role trust matches D-013. |
| Management account contents | **One IAM user** in an `admin` group, with console sign-in, MFA, and one inactive access key. No account password policy. A website alert-forwarder Lambda role and API Gateway and CloudFront-logger service-linked roles show **workload resources in Management**, which the charter excludes. |
| Audit and security services | **No active CloudTrail trail in any account.** Management's single `us-west-2` trail has not logged since 2024-11. Security and Lab have none. GuardDuty, Security Hub, Config, and Access Analyzer are off in all three accounts (`us-east-2`). |
| Account settings (all three) | AMI block public access is already `block-new-sharing`. Snapshot block public access is `unblocked`. EBS default encryption is off. No account-level S3 public access block. |
| Phase 1 consistency | Matches the docs. Packer execution role, three immutable scan-on-push ECR repositories, artifact bucket (all four public access blocks, SSE-S3), private golden AMI, build VPC, Lab role and instance profile. Lab has no runtime VPC, instance, or endpoint, only its default VPC. |
| Billing | `ce:GetCostAndUsage` was denied under `SecurityAudit`. That's a recorded gap. The operator reads November 2026 cost by account in the console. |

**Gaps.**
- One denied call: the billing read above.
- Not readable under `SecurityAudit`: the member-account root credential state.
- Not in the inventory scope:
  - the Management workload resources. Closed by the
    [Management workload inventory](#management-workload-inventory-2026-12-07).
  - Management IAM group and policy contents
  - security services outside `us-east-2`

**Findings.** These are ranked in the off-repository report. D-023–D-025 resolve them.
- **High:**
  - No guardrail layer: no OUs and no enabled policy types.
  - No active audit trail before organization-wide changes begin.
  - Workload resources and a standing IAM admin user in Management.
  - Centralized root access and Security's IAM delegated administration were enabled on
    2026-11-22 but not recorded in the docs or DECISIONS.md.
- **Medium:**
  - The unconditioned `OrganizationAccountAccessRole`.
  - `CloudGuardOperator` is assigned in Management. Removed 2026-12-07.
  - Turning on EBS default encryption in Security would encrypt AMI snapshots with the
    AWS-managed key, which breaks the D-015 Lab share unless a customer-managed key
    design comes first.
  - No account-level S3 public access block.
  - No billing baseline.

The 2A.2 decisions below accepted the suggested order changes.

#### Management workload inventory (2026-12-07)

This closes discovery gap 2, the Management workload resources.

**How it ran.**
- Profile: `cloudguard-readonly-mgmt` only, with the same read-only wrapper as 2A.1. STS
  confirmed the `CloudGuardReadOnly` role in Management.
- Regions: `us-east-1`, `us-east-2`, and `us-west-2`, plus the global services.
- **112 calls, 0 refused, 16 denied.** Every denial is `cloudwatch:GetMetricStatistics`
  (S3 storage metrics), which `SecurityAudit` doesn't allow. That's a recorded gap. Object
  listing replaced it for the trail bucket.
- The other 11 errors mean the resource or setting doesn't exist:
  - `NoSuchWebsiteConfiguration` ×8
  - `NoSuchBucketPolicy` ×2
  - `NoSuchLifecycleConfiguration` ×1
- Raw output is in `~/cloudguard-discovery-raw/2026-12-07-mgmt/` in the operator's WSL home.
- Bucket names that contain the account ID are masked below.

**(a) Public S3 exposure: none found.** The account-level S3 public access block looks
safe for Management.
- The account has eight buckets:
  - none has a static website configuration
  - no bucket policy evaluates as public
  - no bucket ACL grants access to the `AllUsers` or `AuthenticatedUsers` groups
- Seven buckets have all four bucket-level public access block settings on.
- The exception is the Elastic Beanstalk default bucket
  `elasticbeanstalk-us-west-2-<MANAGEMENT_ACCOUNT_ID>`, created 2024-09-29:
  - all four settings off
  - `ObjectWriter` ownership, so ACLs are enabled
  - a non-public policy
  - no Elastic Beanstalk environment exists in `us-west-2`
  - object ACLs weren't checked

  An account-level block would only remove any public object ACLs in this unused bucket.
- All four CloudFront distributions use S3 REST origins with **Origin Access Control**. None
  uses OAI, an S3 website endpoint, or a custom origin.
- Recheck immediately before the account setting is applied (2A.3 design, separate
  authorization).

**(b) Workload resources.** All are in Management.

| Workload | Resource | Region |
| --- | --- | --- |
| Chillstepdudes | CloudFront distribution (production). Aliases `chillstepdude.com` and `www.chillstepdude.com`. WAF web ACL attached. OAC origin: S3 bucket `chillstepdude-prod`. | Global, bucket in `us-east-2` |
| Chillstepdudes | CloudFront distribution (preview). WAF web ACL attached. OAC origin: S3 bucket `chillstepdude-preview`. Viewer authentication through CloudFront Function `chillstepdude-preview-auth`. | Global, bucket in `us-east-2` |
| Chillstepdudes | Two WAF web ACLs created by CloudFront (`CLOUDFRONT` scope) | `us-east-1` |
| Chillstepdudes | ACM certificate `chillstepdude.com`: issued, in use, expires 2027-05-17 | `us-east-1` |
| Chillstepdudes | Route 53 public hosted zone `chillstepdude.com` (8 records) | Global |
| Chillstepdudes | Alerting: a CloudWatch Logs subscription on the preview-auth function's log group feeds Lambda `chillstepdude-site-alert-forwarder` (Python 3.13), which publishes to SNS topic `chillstepdude-site-alerts` | `us-east-1` |
| SprintOps | API Gateway HTTP API (`$default` stage). The default `execute-api` endpoint is enabled. | `us-east-1` |
| SprintOps | Three Lambda functions (Node.js 20: sprints, items, dashboard), one execution role and DynamoDB policy, three log groups | `us-east-1` |
| SprintOps | DynamoDB tables `Sprints` and `WorkItems` | `us-east-1` |
| SprintOps | Two front-end stacks, each an S3 bucket behind CloudFront with OAC. One is older, from 2026-03-24 (`sprintopstracker-frontend-dev`). The other is Terraform-managed, from 2026-09-08 (`sprintops-tracker-dev-frontend-<MANAGEMENT_ACCOUNT_ID>`), with CloudFront Function `sprintops-tracker-dev-spa-router`. No custom domain. | Global, buckets in `us-east-1` |
| SprintOps | Terraform state bucket `sprintops-tracker-<MANAGEMENT_ACCOUNT_ID>-tfstate` | `us-east-1` |

Other items in Management that belong to neither workload:
- a 2024 course-lab bucket (`us-west-2`)
- the unused Elastic Beanstalk bucket
- a `lab-vpc` (`10.0.0.0/16`) in `us-east-1` with no instances
- a second public hosted zone for another domain (5 records)
- the Phase 1 rollback AMI and snapshot (`us-east-2`)
- the `app-logging` resources below

The Phase 5 migration plan should decide what happens to each item and to the SprintOps
Terraform state.

**(c) The stopped `app-logging` trail (`us-west-2`).** It stopped logging on 2024-11-11
and has collected nothing since.

| Resource | Retention | Cost |
| --- | --- | --- |
| S3 bucket `aws-cloudtrail-logs-<MANAGEMENT_ACCOUNT_ID>-c00e5c1a` | 190 objects, 577,748 bytes, all `STANDARD`. Versioning never enabled, no lifecycle, so kept indefinitely. Private: all four public access block settings on, `BucketOwnerEnforced`. | Under $0.01/month |
| KMS key `alias/app-logging` | Customer managed, enabled, created 2024-11-11, automatic rotation off. It encrypts the trail's log objects. | **About $1/month at list price**, the only material cost |
| CloudWatch Logs group `app-logging` | Never expires. 358,755 bytes stored. Not KMS-encrypted. | Under $0.01/month |

For 2A.4: decide whether to keep or delete about 0.6 MB of 2024 logs. Deleting the KMS key
makes the bucket's objects unreadable, so it comes last, after the bucket decision and a
check that nothing else uses the key. Key deletion has a 7–30 day waiting period.

### Phase 2A.2 decisions (December 7)

Documentation only. No AWS, Terraform, Packer, or repository script ran.

- **[D-023](DECISIONS.md#d-023--organization-ou-structure-and-workload-placement): OU structure and workload placement.**
  - The OU tree is the charter's candidate hierarchy. Management stays at the root.
  - Enabling SCPs keeps `FullAWSAccess` attached, and baseline guardrails are added as
    deny-style SCPs.
  - The SCP pilot runs on the Sandbox OU (Lab).
  - The Chillstepdudes website moves from Management to Production, and SprintOps moves to
    Development. The Management-hosted workload is a recorded exception until it migrates.
  - Renaming the Management account is optional.
- **[D-024](DECISIONS.md#d-024--centralized-root-access-and-iam-delegated-administration): centralized root access and IAM delegation.**
  - The operator's 2026-11-22 change is recorded and kept.
  - Security `AdministratorAccess` stays assigned to a single group.
  - `sts:AssumeRoot` activity will be captured by the D-025 trail.
  - The Management root user is the final break-glass.
  - The Management IAM user stays until both workloads migrate. Its inactive key is
    deleted, and a password policy is set, in 2A.6.
  - The `OrganizationAccountAccessRole` posture is decided in 2A.6.
- **[D-025](DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a): minimal organization trail.**
  - One organization trail from Management, recording read and write management events
    from all regions to a dedicated Security log bucket with 365-day expiry.
  - It is delivered in 2A.4, before any OU or policy-type change.
  - The stopped `app-logging` trail is removed after the new trail is verified.
- **D-015 and D-020** gained a note on EBS default encryption in Security and a
  cross-reference to D-023.
- **Roadmap.** Phase 2A is renumbered 2A.1–2A.15. Phase 5 now includes the
  Chillstepdudes and SprintOps migrations.
- **`CloudGuardOperator` removed from Management — complete (2026-12-07).** The operator
  removed the `CloudGuardOperator` assignment from the Management account. A read-only
  check under `cloudguard-readonly-mgmt` confirmed it:
  - 0 assignments in Management
  - the permission set is now provisioned only in Security

  The permission set stays, because Security uses it.

### December 6 charter alignment pass

This documentation-only pass aligned the repository with the canonical charter. It
followed the account ID cleanup.

- **Charter adopted.** [PROJECT_CHARTER.md](PROJECT_CHARTER.md) was replaced with the
  canonical December 6 charter. Inbound links now use its new anchors, such as
  `#9-cost-philosophy`. The only cost figures are the charter's provisional $60 combined
  and $50 security alert amounts.
- **Agent guardrails restored.** [Do NOT work on yet](#do-not-work-on-yet) follows the
  next task. [AGENTS.md](../AGENTS.md) now limits AWS CLI use to read-only 2A.1 discovery
  under the read-only discovery profiles, when the operator explicitly authorizes it.
- **CI moved into 2A.** Baseline CI with no AWS credentials, state backup, and the backend
  and recovery design are Phase 2A.3 work in [ROADMAP.md](ROADMAP.md). Phase 7 keeps only
  policy as code, drift detection, recovery drills, and deeper pipelines.
- **Phase 2A reordered** to 2A.1–2A.13: discovery, OU design, IaC safety baseline (the gate
  for any new 2A root), root access and break-glass, SCP pilot, provisioning into target OUs,
  then Identity Center access, RCPs, boundaries, delegation, deployment identities, cost
  controls, and closeout.
- **Read-only prerequisite added.** The operator-created `CloudGuardReadOnly` permission set
  (`SecurityAudit`, assigned in Management, Security, and Lab). The existing
  `AdministratorAccess`, `CloudGuardOperator`, and `LabOperator` sets and the five CLI
  profiles are mapped in [RUNBOOK.md](RUNBOOK.md#0-prerequisites).
- **Stale statements fixed:**
  - D-002, D-017, and D-018 status text.
  - D-013 and D-015: corrected the claim about making images and snapshots public, and
    added the planned 2A.3 fix.
  - D-013: the action-list pointer.
  - The ARCHITECTURE D-013 summary.
  - RUNBOOK future-tense statements.
  - Dated the former "This pass" labels as the 2026-09-16 D-018/D-019 changes.
  - The root volume and B2/B3 population statements.
  - Terraform `1.17.2` recorded as the December 3 version.
  - Git closeout state.
- No code, state, plan, or `.cloudguard-build/` file was touched. No AWS, Terraform,
  Packer, or repository script ran. Nothing was committed.

### December 6 account ID cleanup in documentation

The repository is public. The real Management, Security, and Lab account IDs were removed
from the Markdown documentation before the December 6 rewrite is committed. Git history was
not rewritten, so earlier commits still contain the IDs.

- Prose now uses `<MANAGEMENT_ACCOUNT_ID>`, `<SECURITY_ACCOUNT_ID>`, and `<LAB_ACCOUNT_ID>`,
  including inside ARNs, the artifact bucket name, and the ECR registry hostname. AMI,
  snapshot, VPC, subnet, instance, and SSM command IDs are unchanged.
- [RUNBOOK.md](RUNBOOK.md) shell commands read `CLOUDGUARD_MANAGEMENT_ACCOUNT_ID`,
  `CLOUDGUARD_SECURITY_ACCOUNT_ID`, and `CLOUDGUARD_LAB_ACCOUNT_ID`. STS checks fail if a value
  is unset. The new `.env.example`, which is not ignored and will be tracked when committed,
  lists the three names with placeholders. Copy it
  to the Git-ignored `.env.local` and load it with `set -a; . ./.env.local; set +a`.
- D-013, D-014, D-015, and the handoff notes no longer claim that no account ID is
  committed. The known exception is `wazuh/images.json`. It holds the Security account ID
  for `scripts/wazuh_artifacts.py`, is not a published bundle object, and was left
  unchanged. Parameterizing it is a possible future change.
- Code comments in `terraform/packer-build/` and `terraform/wazuh-artifacts/` that say no
  account ID is committed were not edited in this change. They are accurate for the
  Terraform files themselves.
- No Terraform, Packer, AWS, or repository script ran. State, plans, and
  `.cloudguard-build/` were not opened or changed. Nothing was committed.

### December 3 Lab runtime deployment

- Preflight verified the exact saved plan hash, byte-for-byte Terraform configuration
  and provider lock, rendered bootstrap, empty prior state, Lab STS account
  `<LAB_ACCOUNT_ID>`, `lab-admin`, workspace `default`, region `us-east-2`, the current
  persistent outputs and profile, and the shared Security AMI.
- The locked saved-plan apply completed with **13 added, 0 changed, 0 destroyed**.
  All 13 addresses are in local runtime state at
  `terraform/wazuh-project/terraform.tfstate`. Persistent state and backup hashes
  matched before and after. The saved plan is retained as evidence of this deployment.
- Runtime inventory for later teardown verification: VPC `vpc-0b9a4732bd16eb966`,
  subnet `subnet-0262bd0b44af0c222`, EC2 `i-0d4409bd49776af30` (`10.0.1.58`, no public
  IP), security group `sg-0970571edfbde558d`, and root volume `vol-0269f440fb295dfeb`
  (encrypted `gp3`, 50 GiB, delete on termination). The S3 gateway and all five
  interface endpoints were available. The instance uses the approved profile and IMDSv2.
- Terraform outputs: `instance_id=i-0d4409bd49776af30`,
  `security_group_id=sg-0970571edfbde558d`, and
  `ssm_start_session_command=aws ssm start-session --region us-east-2 --target i-0d4409bd49776af30`.
  Apply evidence and the captured outputs are in the Git-ignored
  `.cloudguard-build/lab-runtime-plan-20261203-194003-IMIa7y/lab-runtime-apply-K16ycrhi/`.
- During validation, EC2 was `running` with passing system and instance status checks.
  Systems Manager reported `Online` with agent `3.3.4793.0`.
- SSM command `bca46337-5e9b-4697-b950-49fa5b3314d9` verified successful cloud-init
  and bootstrap, the 13 files listed in the approved `SHA256SUMS` and the manifest
  itself (14 S3 objects). The manifest SHA-256 is
  `027c303f9f0c38c4de27176c0f6efcb7e4e5890c7d0bbcd413ce14bff80959d2`.
  Bootstrap logged in to the Security ECR registry, pulled the three exact reviewed
  `linux/amd64` digests listed below, and logged out. Each running container uses its
  pinned image. The bootstrap stage counters showed no transport retries or failures.
- The checksum-verified generator archive loaded the reviewed `linux/amd64` image
  `sha256:f3d041b595cf895fcd9395a24d6cf8bbcbd42573e50e3807d3e77ce147596d37`.
  Its Compose service specifies `network_mode: none` and `pull_policy: never`.
  All ten required certificate files passed path, ownership, and mode checks. The
  certificates passed CA chain, applicable hostname, and key-pair verification.
- The instance generated three distinct, consistent credentials. `.runtime` is root-owned
  and mode `0700`. Its env files are `0600` and owned by root. Service configuration files
  are `0640` and owned by root with group ID 1000. The inspected boot and container logs
  contained none of the generated password values. Evidence includes verification only.
- SSM command `6a869cec-09ed-4c25-b35c-b16123d98804` verified Manager processes
  `wazuh-apid`, `wazuh-analysisd`, and `wazuh-remoted` running, Indexer HTTPS `200`
  with one green node and no timeout, and Dashboard HTTPS `302` with Lab CA verification
  and a `127.0.0.1:443` listener.
- **Operator-verified Dashboard access and authentication.** The operator opened the SSM
  port forward, retrieved the instance-generated administrator credential, signed in, and
  loaded the Overview page. It showed 0 critical, 0 high, 45 medium, and 143 low alerts, with
  0 registered agents as expected for Phase 1. No credential values were recorded.
- **Manager API connectivity verified independently.** SSM command
  `255e1a99-5e7a-4c4a-83b3-cb10ec99cdd5` ran inside the Dashboard container and pinned the
  Manager API's HTTPS certificate. The configured Dashboard service account authenticated
  with HTTP `200`. The authenticated `GET /manager/status` returned HTTP `200` and reported
  `wazuh-apid`, `wazuh-analysisd`, and `wazuh-remoted` running. The evidence contains no
  password or token. See `ssm-manager-api.json` in the deployment evidence directory.

### December 3 Lab runtime teardown plan

- The STS caller matched Lab `<LAB_ACCOUNT_ID>` with `lab-admin`. Terraform `1.17.2` selected
  the `default` workspace in `terraform/wazuh-project/` for `us-east-2`. The runtime state
  matched the 13 deployed addresses and IDs. The saved plan matched the deployment inputs,
  embedded configuration, and state lineage. No resource drift was reported.
- With refresh and locking enabled, the saved plan proposes **0 additions, 0 changes,
  and 13 destructions**. Each deletion is one of the runtime state addresses listed in
  `destroy-addresses.tsv`. The plan has no action against a persistent root, IAM, ECR, S3,
  the Packer stack, an AMI, or a snapshot. State and backup hashes were unchanged.
- Saved plan: `.cloudguard-build/lab-runtime-destroy-20261203-203947-N8VMqmKv/lab-runtime-destroy.tfplan`.
  SHA-256: `816a8be2f0ebf0edae4f20ff11274b7e10f64d02f354b295fea6c7937ce1d7e0`.
  The same Git-ignored directory contains the complete `lab-runtime-destroy-plan.txt`,
  `SHA256SUMS`, `state-before.sha256`, and `pre-teardown-inventory.json`.
- The pre-teardown baseline reverified the five Lab IAM resources, Security Packer
  resources in workspace `security`, the three immutable ECR digests, all 14 S3 checksums,
  Security AMI `ami-0c65176e77736e736`, and backing snapshot `snap-0823440d4faf68331`,
  including Lab sharing. Those resources have separate state or lifecycle. The historical
  Management AMI `ami-0b1bf8942dfc0daf1` and snapshot `snap-06190f206958fd70a` are also
  outside this plan. Management SSO was expired during planning, and both artifacts
  were reverified after teardown.
- The runtime has one encrypted 50 GiB root volume `vol-0269f440fb295dfeb` with
  delete-on-termination, one instance ENI, and five interface endpoint ENIs. There were no
  public IPv4 addresses or Lab snapshots of the root volume in the baseline. After teardown,
  check the instance, volume, VPC, endpoints, ENIs, and any associated EIPs or snapshots
  against the recorded IDs. Verify empty runtime state and recheck the persistent baseline.
  Runtime fixed charges are about **$0.2095/hour** until teardown. Check for residual
  EC2, `gp3`, and endpoint charges after billing data settles. Usage already incurred and
  persistent artifact and snapshot storage charges remain billable.

### December 3 Lab runtime teardown results

- Applied the exact authorized saved plan in Lab `<LAB_ACCOUNT_ID>`, profile `lab-admin`,
  workspace `default`, region `us-east-2`, with Terraform state locking. Preflight
  reverified the SHA-256, embedded configuration and state, and all 13 live targets.
  Terraform reported **0 added, 0 changed, 13 destroyed** at approximately 20:52 PST.
- Runtime state has **0 managed resources and 0 outputs**. The runtime state backup
  matches the pre-teardown state byte-for-byte. Every persistent state and backup hash
  matches the pre-teardown baseline. The original deployment, review, and sanitized SSM
  evidence was hash-checked before and after the apply.
- EC2 confirmed `i-0d4409bd49776af30` was terminated. The 50 GiB root volume
  `vol-0269f440fb295dfeb`, runtime VPC, subnet, route table, both security groups, all six
  endpoints, and the six instance and endpoint ENIs were absent. No runtime-associated
  EIPs, live tagged EC2 instances, tagged EBS volumes, or Lab snapshots of the root volume
  were found.
- Post-teardown AWS checks matched the baseline for the Lab IAM role, instance profile,
  SSM attachment, and inline policies, and the Security Packer network and IAM resources.
  Verified Security AMI `ami-0c65176e77736e736`, snapshot `snap-0823440d4faf68331`, and
  Lab sharing, all three immutable ECR digests, and all 14 S3 object checksums. S3 encryption
  and public access blocks remained in place. The Security build VPC had no active or
  stopped builder instance. There were zero active SSM sessions for the terminated host.
- A post-teardown read-only check in Management `<MANAGEMENT_ACCOUNT_ID>` found private rollback AMI
  `ami-0b1bf8942dfc0daf1` **available**, backed by snapshot `snap-06190f206958fd70a`
  in **completed** state. The Management role used an authenticated session from the same
  IAM Identity Center portal through temporary CLI configuration. The persistent CLI
  configuration was left intact.
- Runtime EC2, `gp3`, and interface endpoint hourly charges ended with removal. Billing
  may settle later for accrued usage and partial endpoint hours. Persistent Security artifact
  storage is estimated at **$0.25/month**. Security and Management each reported an 8 GiB
  standard snapshot, estimated at **$0.40/month each** at the full-size storage rate.
  The combined estimate is **$1.05/month** before usage, billing adjustments, and credits.
- Execution and verification evidence is Git-ignored under
  `.cloudguard-build/lab-runtime-destroy-20261203-203947-N8VMqmKv/lab-runtime-teardown-k5x6QYqA/`.
  See `terraform-teardown.txt`, `post-teardown-inventory.json`,
  `persistent-state-verification.txt`, `management-rollback-verification.json`, and
  `existing-evidence.sha256`.

### December 3 runtime planning review

- The Security caller, private `ami-0c65176e77736e736`, Lab launch permission, and backing
  snapshot share were reverified live. All three ECR OCI manifests, the exact 14 S3 keys
  and checksums, and the Lab principal's artifact policies still match the release.
- After SSO renewal, STS confirmed Lab `<LAB_ACCOUNT_ID>`. The existing EC2-only trust,
  SSM attachment, scoped ECR/S3 policies, and instance profile matched the persistent
  root outputs. Lab could see the shared AMI. AWS found no CloudGuard VPCs, subnets,
  endpoints, security groups, instances, or tagged volumes. The configured endpoint
  services and `c5a.xlarge` offering are available in `us-east-2a`. The runtime selects
  `default` and has no local state. The Security registry and bucket came from the
  persistent artifact root's outputs.
- Local changes in `terraform/wazuh-project/ec2.tf` order the subnet's private route-table
  association and all five configured interface endpoints before EC2. The existing
  instance security group already orders the S3 gateway and endpoint security group.
  `scripts/install-wazuh.sh.tftpl` retries only S3 sync, ECR login, and image pulls with
  four attempts, 5/10/20-second backoff, and per-attempt limits. The Terraform configuration
  graph confirmed the dependencies. Mock tests verified recovery, retry exhaustion, and
  checksum failure before stack startup.
- The operator approved the two-file changes and plan-only run. Terraform `1.17.2` passed
  formatting, initialization with the provider lock file read-only, and validation. The
  saved plan used AWS provider `6.57.1` and state locking for account `<LAB_ACCOUNT_ID>`,
  profile `lab-admin`, workspace `default`, region `us-east-2`, and root
  `terraform/wazuh-project/`. The persistent state file hashes remained unchanged and
  the runtime has no state.
- The saved plan contains **13 creates, 0 changes, and 0 destructions** with the approved
  AMI, existing profile, security controls, five `us-east-2a` interface endpoints, and
  S3 gateway. It creates no IAM, ECR, or S3 resources. The saved plan's graph confirms
  EC2 waits for the private route-table association and every interface endpoint. The
  instance security group orders the S3 gateway endpoint before EC2. The rendered
  user-data passed Bash syntax checking.
- **Historical pre-apply assessment: SAFE TO APPLY after explicit Lab deployment authorization.** The saved
  plan is `.cloudguard-build/lab-runtime-plan-20261203-194003-IMIa7y/lab-runtime.tfplan`.
  Its SHA-256 is `4612b2080015b5957bda9aa7c6bedd0bbd8b445d198b23ed40c6af81562a293b`.
  The same directory contains `lab-runtime-plan.txt` with the full readable plan. Both
  files stay outside Git. See the deployment evidence above for subsequent live checks.
- Ohio rate check on December 3 estimates **$0.2095/hour** in new runtime costs for one
  `c5a.xlarge`, 50 GiB of `gp3`, and five single-AZ interface endpoints. This excludes
  usage-based requests, PrivateLink processing, and endpoint partial-hour rounding.
  Existing artifact storage is about **$0.25/month**. The Security snapshot reports 8 GiB
  full size, about **$0.40/month** at the full-size standard rate. The retained Management
  snapshot's billable size was not checked.

### November 30 Security publication evidence

The authorized publication ran in Security account `<SECURITY_ACCOUNT_ID>` in `us-east-2`.
Preflight found all three intended repositories immutable and empty. The registry used
Basic scanning. The Security artifact bucket was empty, private, and configured with all
four public-access blocks and SSE-S3 (`AES256`). The source OCI bytes, `linux/amd64`
configs, and staged checksums matched the reviewed previews. The local publication
manifest SHA-256 was
`141cd6d66567fa9589e57b8aeefebeb8a7a9c52429d8d77e3b882c60dcdf39ba`.

ECR returned exactly one tag, `4.14.7`, in each repository. Rehashing the stored
OCI manifests reproduced the reviewed digests. The pushes completed at 9:34–9:35 p.m.
Pacific on November 30. The registry is `<SECURITY_ACCOUNT_ID>.dkr.ecr.us-east-2.amazonaws.com`.

| ECR repository | Verified manifest digest | AWS-reported compressed bytes |
| --- | --- | ---: |
| `cloud-secops-lab/wazuh-manager` | `sha256:5883343edf44eaa53450b96bbbfdee5120d668d0abd3ae19e8f3f08625d374d4` | 917,544,896 |
| `cloud-secops-lab/wazuh-indexer` | `sha256:855e6f84eb92b0097f190f31dc5390c914ef9ad273a1f6a8adeaeae5e5391c4d` | 1,076,755,691 |
| `cloud-secops-lab/wazuh-dashboard` | `sha256:5e0b6016697c5a6cd548b86cec32cd84e9426e69ac73066d033a3e21862e8e38` | 488,534,887 |

S3 returned exactly 14 keys in `cloud-secops-lab-artifacts-<SECURITY_ACCOUNT_ID>`. Every stored
SHA-256 and object size matched the local bundle. `wazuh/SHA256SUMS` was uploaded last
at 9:35:43 p.m. Pacific.

| S3 key | Verified SHA-256 | Bytes |
| --- | --- | ---: |
| `wazuh/LICENSE` | `edfece046050f6f3df3d1020b35a99ea9f67ee0af4b38c5693988049bb2d6499` | 24,736 |
| `wazuh/SHA256SUMS` | `027c303f9f0c38c4de27176c0f6efcb7e4e5890c7d0bbcd413ce14bff80959d2` | 1,221 |
| `wazuh/config/certs.yml` | `01dfd585599e9b8d56c7cafd874eae7ff27ee538af250fc13d55afd1f80abd68` | 332 |
| `wazuh/config/wazuh_cluster/wazuh_manager.conf` | `b137a003c617aee4a980e9eb132ced34c746a7807089a67a107dbbae74518fce` | 8,741 |
| `wazuh/config/wazuh_dashboard/opensearch_dashboards.yml` | `3c25160c3e71d399cb1227b0de73f27bb8322f5b2740a89ea48e5fa4241ee8db` | 778 |
| `wazuh/config/wazuh_indexer/wazuh.indexer.yml` | `8273837e2047a6a02a05c2ac3802c7d19e578a454e6250e0e1b5e2a8693bf295` | 2,242 |
| `wazuh/docker-compose.yml` | `7de61c8a2e0935b43fa225040047e6a55d2b8b0dd144c80dd1d2de72a781fe69` | 5,163 |
| `wazuh/generate-indexer-certs.yml` | `2d23e232ea198ba2da3ebc38ca9cb4749249bcdeb7662490bb7148be0223c74d` | 834 |
| `wazuh/offline/generate.sh` | `ebff1ffb6068404382da2d5478973db28ca86d80157c448ffa60b1b9181bae21` | 3,581 |
| `wazuh/offline/generator-image.id` | `b77852d53b1d167b78f76983a3cd6dabf674de2288381974b125ff76885e1e2d` | 72 |
| `wazuh/offline/generator-image.tar.gz` | `7cf9a04a6bff24b8d6fec8bddd6e5927946f7871e1057a95c9f72930b2bcd635` | 148,294,762 |
| `wazuh/offline/wazuh-certs-tool.LICENSE` | `8177f97513213526df2cf6184d8ff986c675afb514d4e68a404010521b880643` | 18,092 |
| `wazuh/offline/wazuh-certs-tool.sh` | `8c93ed36d7b956a6e97a906aed6b6bc636d7cb55a15a41fd6e9c2aa825164216` | 43,181 |
| `wazuh/provision-credentials.sh` | `3439fcab2758c340b83b28d400ac8aafcb162fafa7dbb67c07c5943d6b7e244b` | 2,412 |

Both publisher verification commands and a separate live inventory and checksum check
passed. AWS reported 2,482,835,474 compressed ECR bytes and 148,406,147 S3 bytes, or
2,631,241,621 bytes of artifacts before ECR shared-layer billing adjustments. Estimated
recurring storage remains about **$0.25/month** before credits and usage-based requests.
On November 30, no Terraform apply or destroy ran and the Lab runtime was still undeployed.

### November 30 publication preparation

- Skopeo `1.13.3` is installed in WSL Ubuntu. Verified all three pinned OCI manifests and
  `linux/amd64` configs from Docker Hub. Digest-preserving copies of all three images to
  temporary local directories matched the reviewed manifests byte for byte.
- Ten artifact tests passed. Both Compose files and 20 input paths validated. The 14
  staged objects matched the recorded manifest, and the ten staged repository inputs
  matched their sources. The offline generator rerun passed with networking disabled,
  validated ten certificate files, and rejected a missing certificate. Runtime Terraform
  validation and rendered bootstrap syntax passed locally. Credential provisioning
  succeeded, preserved the generated files on retry, and rejected a missing indexer image.
- Final previews are `.cloudguard-build/b2-publication-preview.txt` (three images) and
  `.cloudguard-build/b3-publication-preview.txt` (14 objects). Preserve the existing bundle
  and the `manifest.sha256` recorded below as evidence of the published release.
- Reviewed 26 tracked-change and untracked candidate files with Gitleaks and targeted
  credential and generated-file checks. The index was empty. The generated build,
  runtime credentials, certificates, Terraform state and plans are ignored. The stash
  remains untouched. Commit `355be75` contains the artifact implementation and publication
  evidence. The pre-existing Packer line-ending edit and Lab IAM comment remain unstaged.
- Storage estimate in `us-east-2` at November 30 list rates: ECR `2,482,844,863` compressed
  bytes (manager `917,548,405`, indexer `1,076,758,821`, dashboard `488,537,637`) and S3
  `148,406,147` bytes. Total `2,631,251,010` bytes. ECR is about `$0.25/month` before
  any shared-layer savings at `$0.10/GB-month`. S3 Standard is about `$0.003/month` at
  `$0.023/GiB-month`. Budget roughly `$0.25/month` for combined artifact storage after
  publication, plus usage-based requests. The estimate excludes pre-existing snapshots,
  credits, and runtime EC2, EBS, and interface endpoints.
  [ECR pricing](https://aws.amazon.com/ecr/pricing/) · [S3 pricing](https://aws.amazon.com/s3/pricing/)
- The expired `security-admin` session was renewed before publication. STS and the
  read-only destination checks passed before any AWS writes.

### Step 8 local validation record

- **B2 mirror:** [image pins](../wazuh/images.json) and [publisher](../scripts/wazuh_artifacts.py).
  Credential-free preview mapped the three verified `linux/amd64` digests to the three
  Security `4.14.7` tags. Ten local tests exercised identity checks, matching and
  conflicting immutable tags, manifest bytes, conditional S3 writes, retry behavior,
  and rejection of unexpected or tampered staged files.
- **B3 bundle:** [preparation](../scripts/prepare_wazuh_bundle.py) staged 14 objects at
  `.cloudguard-build/bundle/wazuh/`. Its sibling `manifest.sha256` has SHA-256
  `141cd6d66567fa9589e57b8aeefebeb8a7a9c52429d8d77e3b882c60dcdf39ba`.
  The archive is 142 MiB and has SHA-256
  `7cf9a04a6bff24b8d6fec8bddd6e5927946f7871e1057a95c9f72930b2bcd635`.
  Both Compose files and 20 input paths were checked. The 13 payload checksums in
  `SHA256SUMS` passed. The published payload excludes credentials and generated keys.
- **Offline test:** Docker Engine 29.7.2 and Compose 5.4.0 loaded the pinned archive and ran
  the generator with `NetworkMode=none` and `--pull never`. A disposable Linux Docker
  volume held the output so numeric owners and modes could be checked on this Windows
  workstation. The CA, four signed certificates, matching private keys, three node hostnames,
  ten required output paths and all permissions verified. A repeat run passed and a missing
  certificate caused a nonzero exit. The pinned tool comes from Installation Assistant
  commit `fa3ca4d4a3838c3aa025535fd73bca6c95d92ff3`. The pinned image lacks `findutils`, so
  the wrapper supplies the tool's three scratch-directory permission operations in Bash.
- **Credentials and bootstrap:** local provisioning with the pinned indexer produced
  unique credentials, preserved them on retry, and refused to proceed with a missing
  indexer image. The rendered EC2 script passed `bash -n`. Terraform runtime validation
  passed locally. Lab still needs first-boot integration and the SSM dashboard login test.
- **Publication prerequisites:** retain the exact staged bytes. Use an authorized Security
  principal, AWS CLI v2, and Skopeo. The November 30 publication preparation record above
  has the current tooling and AWS status.

### AWS accounts, workspaces, and local state

The deployment region is `us-east-2`. Verify the AWS caller with STS whenever you need
Terraform. All four Phase 1 roots use the `default` workspace on their account's S3 state
bucket (D-026), and each provider's account guard (`TF_VAR_expected_account_id`) selects the
account. `terraform/packer-build/` used the local `security` workspace until root 4's
migration on 2026-12-21 PT promoted that state to the default workspace
([record](#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)). Never set
`TF_WORKSPACE=security` for it.

| AWS account | IAM Identity Center profile | Terraform root | Workspace | State at handoff |
| --- | --- | --- | --- | --- |
| Management `<MANAGEMENT_ACCOUNT_ID>` | `cloudguard-admin` | `terraform/packer-build/` | `default` (retired) | 12 resources destroyed (2026-11-22); the state was empty (serial 29). Preserve the retained AMI and snapshot. **Archived on 2026-12-21 PT** by root 4's step 1b, not migrated (D-026): `terraform.tfstate` and both backups are in `~/cloudguard-state-archive/packer-build/default-workspace/`, with byte-exact copies in `pre-migration/`. No Management state is left in the root. |
| Security `<SECURITY_ACCOUNT_ID>` | `security-admin` for Terraform, `security` for Packer | `terraform/packer-build/` | `default` (the local `security` workspace until 2026-12-21; the account guard selects the account) | 12 live resources verified after Management retirement. **State migrated on 2026-12-21 PT (2026-12-22 UTC)** to Security's state bucket, key `packer-build/terraform.tfstate`; the plan after it showed no changes. The former `terraform.tfstate.d/security/terraform.tfstate`, the workspace directory and `.terraform/environment` are archived outside the repository. |
| Lab `<LAB_ACCOUNT_ID>` | `lab-admin` | `terraform/wazuh-runtime-identity/` | `default` (workspaces not used since the migration; the account guard selects the account) | 5 resources deployed and verified. **State migrated on 2026-12-17 (UTC)** to the Lab state bucket, key `wazuh-runtime-identity/terraform.tfstate`; the plan after it showed no changes. The former local `terraform.tfstate` and `.backup` are archived outside the repository. |
| Security `<SECURITY_ACCOUNT_ID>` | `security-admin` | `terraform/wazuh-artifacts/` | `default` (workspaces not used since the migration; the account guard selects the account) | 10 resources deployed and verified. The post-apply plan found no drift. **State migrated on 2026-12-21 PT (2026-12-22 UTC)** to Security's state bucket, key `wazuh-artifacts/terraform.tfstate`; the plan after it showed no changes. The former local `terraform.tfstate` and `.backup` are archived outside the repository. |
| Lab `<LAB_ACCOUNT_ID>` | `lab-admin` | `terraform/wazuh-project/` | `default` (workspaces not used since the migration; the account guard selects the account) | Teardown verified; the state is empty. **State migrated on 2026-12-21 (UTC)** to the Lab state bucket, key `wazuh-project/terraform.tfstate`, verified with the empty-state check. Terraform copied nothing, so the key has no object yet. The former local `terraform.tfstate` and the pre-teardown `terraform.tfstate.backup` are archived outside the repository. |

### Validation record

**Handoff spot checks (2026-11-22).** STS verified the three accounts. Read-only AWS queries
reconfirmed the retired Management VPC was absent, the rollback artifacts were present,
and the Security build VPC and execution role remained live. The Security golden AMI was
available to Lab with launch and snapshot access. The Lab role and profile were present.
AWS reconfirmed that the three private ECR repositories and non-public S3 bucket were
empty, and that the intended Lab grants remained attached. The full deployment and
post-apply evidence follows.

**Security artifact deployment (2026-11-22, step 7).** STS and Terraform verified
`security-admin` in Security (`<SECURITY_ACCOUNT_ID>`). The `default` workspace started with no state.
The four destination names were available, and the Lab principal matched live IAM and the
Lab Terraform output. The locked execution plan matched the reviewed scope. Terraform
reported **10 added, 0 changed, 0 destroyed**.

The local Security artifact state tracks all ten resources at serial 11. A post-apply
plan refreshed live AWS and returned **no changes**. AWS confirmed three empty private
repositories with immutable tags and effective `SCAN_ON_PUSH`, plus an empty Security-owned
bucket in `us-east-2`. S3 reports all four Block Public Access settings enabled, SSE-S3
(`AES256`), and a non-public policy that denies insecure transport. The ECR pull policies
and the S3 `wazuh/*` list/read grants match the live Lab identity permissions and name only
`arn:aws:iam::<LAB_ACCOUNT_ID>:role/cloud-secops-lab-wazuh-ec2-role` as an allowed principal.

| Verified Terraform output | Value |
| --- | --- |
| `ecr_registry` | `<SECURITY_ACCOUNT_ID>.dkr.ecr.us-east-2.amazonaws.com` |
| `ecr_repository_urls["wazuh-manager"]` | `<SECURITY_ACCOUNT_ID>.dkr.ecr.us-east-2.amazonaws.com/cloud-secops-lab/wazuh-manager` |
| `ecr_repository_urls["wazuh-indexer"]` | `<SECURITY_ACCOUNT_ID>.dkr.ecr.us-east-2.amazonaws.com/cloud-secops-lab/wazuh-indexer` |
| `ecr_repository_urls["wazuh-dashboard"]` | `<SECURITY_ACCOUNT_ID>.dkr.ecr.us-east-2.amazonaws.com/cloud-secops-lab/wazuh-dashboard` |
| `artifact_bucket_name` | `cloud-secops-lab-artifacts-<SECURITY_ACCOUNT_ID>` |

The three ECR repository ARNs and the S3 bucket ARN also match the Terraform outputs.

**Lab runtime identity deployment (2026-11-22, step 6).** STS verified `lab-admin`
in Lab (`<LAB_ACCOUNT_ID>`). `terraform/wazuh-runtime-identity/` started with an empty
`default` workspace. Formatting and validation passed, and AWS returned `NoSuchEntity` for
the planned role and profile. The locked plan with `security_account_id=<SECURITY_ACCOUNT_ID>`,
`project_name=cloud-secops-lab`, and `aws_region=us-east-2` matched the approved scope.
Terraform reported **5 added, 0 changed, 0 destroyed**.

The local state tracks five resources at serial 6. AWS IAM reads matched the state and
reviewed plan. The role trusts EC2, the instance profile contains that role, and the role
has the `AmazonSSMManagedInstanceCore` attachment and the two reviewed inline policies.
The ECR policy permits authentication and pulls from the three named Security repositories.
The S3 policy permits listing and reading `wazuh/*` in the Security artifact bucket.
Step 7 applied and verified the Security-side repository and bucket grants.

| Verified Terraform output | Value |
| --- | --- |
| `wazuh_runtime_role_arn` | `arn:aws:iam::<LAB_ACCOUNT_ID>:role/cloud-secops-lab-wazuh-ec2-role` |
| `wazuh_runtime_role_name` | `cloud-secops-lab-wazuh-ec2-role` |
| `wazuh_runtime_instance_profile_name` | `cloud-secops-lab-wazuh-ec2-profile` |

**Local static checks (operator workstation, September 2026)** — Terraform `v1.16.1`
(historical; the December 3, 2026 Lab plan, apply, and teardown used `1.17.2`), AWS CLI `2.36.37`,
Session Manager Plugin `1.2.835.0`, Packer (Amazon plugin `v1.8.2`). `terraform -chdir=terraform/packer-build fmt -check / init / validate`
and `packer fmt -check . / init . / validate .` all pass.

**Successful Packer build (2026-09-07).** Base credentials `CloudGuardOperator` →
`sts:AssumeRole` `cloud-secops-lab-packer-execution-role` → selected the dedicated build
VPC/subnet/SG by tag → launched a temporary builder → connected over **Session Manager port
forwarding** (`AWS-StartPortForwardingSession`) → ran `scripts/install-wazuh-base.sh` →
created an AMI → terminated the temporary instance → deleted the temporary key pair. The
first build had exposed exactly one missing IAM entry (`ssm:StartSession` on
`AWS-StartPortForwardingSession`), which was added narrowly; the next build succeeded.

Bake output: **Docker 29.8.0 · Docker Compose v5.5.1 · AWS CLI v2.36.40 ·
`vm.max_map_count = 262144` · Docker enabled · `ubuntu` in `docker` group ·
`amazon-ssm-agent` enabled + active**.

**AMI smoke test (2026-09-07).** A manual EC2 instance launched from the new AMI and
independently verified via Session Manager: `docker --version`, `docker compose version`,
`aws --version` all work; `sysctl -n vm.max_map_count` → `262144`; `systemctl is-enabled docker`
→ `enabled`; `systemctl is-active docker` → `active`; `snap services amazon-ssm-agent` →
enabled/active; `ubuntu` in the `docker` group; `/var/log/cloudguard-ami-build.txt` present
with the expected build marker. → **AMI = VALIDATED.**

Evidence AMI: `ami-0b1bf8942dfc0daf1` (`us-east-2`, **Management account**). *Historical
validation evidence only — not a config constant, superseded by the new Security-owned AMI
reported below.* `var.wazuh_ami_id` takes an explicit value chosen at deploy time. The
smoke-test instance is disposable and not part of the persistent architecture.

`terraform/packer-build/.terraform.lock.hcl` is committed and is intentional
**source-controlled dependency metadata**. `terraform/packer-build/.terraform/` and provider
binaries stay git-ignored.

### Migration and retirement evidence

On **2026-11-22**, Terraform's locked plan for Management (`<MANAGEMENT_ACCOUNT_ID>`),
`terraform/packer-build`, workspace `default`, showed 0 additions, 0 modifications, and
12 deletions. The authorized destroy reported **12 destroyed**. AWS confirmed the build
VPC `vpc-08fd09a9c442f6eb2`, its managed network resources, and the builder and execution
IAM resources are gone. The local state retains its lineage and has zero resources and
outputs at serial 29. Terraform wrote the pre-retirement state (serial 15) to
`terraform/packer-build/terraform.tfstate.pre-management-retirement.backup`, preserving the
existing `terraform.tfstate.backup`. Both backups are local and git-ignored.

- **Management rollback artifacts.** AMI `ami-0b1bf8942dfc0daf1` remains available and its
  backing snapshot `snap-06190f206958fd70a` is completed.
- **Security build stack.** All 12 resources, including VPC `vpc-098a3a62296e2d210`,
  were verified in AWS under account `<SECURITY_ACCOUNT_ID>`. The local `security` workspace state
  hash was unchanged then. Since root 4's migration (2026-12-21 PT), read Packer outputs from
  the default workspace on the S3 backend (`TF_WORKSPACE=default`), never `security`.
- **Security golden AMI.** `ami-0c65176e77736e736` is private and available in `us-east-2`.
  Lab (`<LAB_ACCOUNT_ID>`) can describe it and has explicit launch permission and direct access
  to the completed, unencrypted snapshot `snap-0823440d4faf68331`. The September 16 Lab
  launch and SSM smoke test remain operator-reported.
- **Deployment status.** Migration steps 1–8 and the step 9 apply are complete.
  See the [December 3 Lab deployment evidence](#december-3-lab-runtime-deployment).

### Repository / working-tree note

The three-account restructure (D-014/D-015/D-016) began in `634d362` and shipped in
Phase 1 [PR #1](https://github.com/ERC-320-61/cloud-secops-lab/pull/1). The subsequent
circular-dependency fix and hardening pass (D-018/D-019) made these code changes:

- **New persistent root** [terraform/wazuh-runtime-identity/](../terraform/wazuh-runtime-identity/)
  (Lab account) — owns `aws_iam_role.wazuh_ec2` + `aws_iam_instance_profile.wazuh_ec2` (moved
  out of `terraform/wazuh-project/`, D-018). Its own ECR-pull/S3-read policy is built
  deterministically from a required `security_account_id` variable + the naming convention
  shared with `terraform/wazuh-artifacts/` — not from a live cross-root output, so this root
  has zero Terraform dependency on `wazuh-artifacts`.
- `terraform/wazuh-artifacts/`'s `lab_runtime_role_arn` variable is now **required** (no
  default); its `aws_ecr_repository_policy` and the S3 bucket policy's Lab-read statements
  are now **unconditional** — a single apply grants cross-account access, no re-apply.
- `terraform/wazuh-project/` no longer creates any IAM role (`roles.tf` **removed**); it
  consumes the identity root's instance profile via a new required
  `wazuh_runtime_instance_profile_name` variable, and no longer needs
  `wazuh_ecr_repository_arns` (removed — that scoping lives in the identity root now).
- `terraform/wazuh-project/` hardening (D-019): new [security.tf](../terraform/wazuh-project/security.tf)
  (dedicated SG, zero ingress, egress scoped to the VPC endpoints); `ec2.tf` gained
  `associate_public_ip_address = false`, `metadata_options` (IMDSv2 required), and an
  encrypted `gp3` `root_block_device`; `outputs.tf` now has `instance_id`,
  `ssm_start_session_command`, `security_group_id`.
- The earlier hardening pass consisted of repository changes.

### Local checkout continuity

No checkout holds anything that isn't in Git, in S3 or regenerable. Any workstation set up
per [WORKSTATION_SETUP.md](WORKSTATION_SETUP.md) can resume:
- **Terraform state:** in the D-026 S3 backends, for every root. A checkout keeps only
  `.terraform/` directories, which `init` recreates.
- **Backups:** encrypted, in `manual-backups/` (D-030). The decommission backup
  (2026-12-22 UTC) holds every former local state, the saved plans, the 2A.1 raw output, the
  evidence folders and the 2026-12-06 plaintext
  ([record](#desktop-decommission-completed-2026-12-21)). Restore per the
  [RUNBOOK](RUNBOOK.md#per-root-procedure).
- **Local files:** `.env.local` and `backend.<account>.hcl`, Git-ignored, regenerated per
  WORKSTATION_SETUP. The AWS SSO configuration lives in `~/.aws/config`.
- **Generated bundle:** `.cloudguard-build/` is not kept. `scripts/prepare_wazuh_bundle.py`
  stages it again (Linux or WSL). The published copy is in Security's artifact bucket.
- **Git:** no stash and no unrelated working-tree change is carried over. `stash@{0}` was
  dropped at the decommission; its patch is in the backup.

Keep state, backups, saved plans, local AWS SSO profiles and cached sessions, keys and
generated certificates outside Git. The tracked `.terraform.lock.hcl` files pin the
providers, with both `linux_amd64` and `darwin_arm64` hashes.

---

## Last completed meaningful milestone

**Phase 1 lifecycle complete (2026-12-03).** The reviewed plan
created 13 resources. Verified EC2, SSM, first boot, artifact checksums, pinned image pulls,
offline certificates, credential provisioning, Manager, Indexer, and Dashboard health,
interactive Dashboard sign-in through SSM, and authenticated Manager API connectivity.
The approved teardown removed the same 13 resources. Lab and Security persistent
infrastructure and Management rollback artifacts were reverified.
[Deployment evidence](#december-3-lab-runtime-deployment) · [Teardown evidence](#december-3-lab-runtime-teardown-results)

### Prior milestone: B2/B3 Security publication

On November 30, published and verified three Wazuh `4.14.7` images and all 14 S3 objects.
[Security publication evidence](#november-30-security-publication-evidence)

### Prior milestone: B2/B3 local implementation

On November 23, implemented the artifact workflows and validated the local bundle,
including offline certificate generation.

### Prior milestone: Security artifact infrastructure

**Security artifact infrastructure — D-016/D-018 step 7 (2026-11-22).** The three private
ECR repositories, bucket, security settings, and Lab cross-account policies are live and
match state. The handoff, runbook, roadmap, architecture, decision status, and README reflect
the deployment. The artifact destinations were empty when step 7 completed.

### Prior milestone: Lab runtime identity

**Lab runtime identity — D-018 step 6 (2026-11-22).** The role, profile, SSM policy
attachment, and the two inline policies were verified in Lab and match Terraform state.
The handoff, runbook, roadmap, architecture, decision status, and README reflect the
deployment. The Security artifact layer was deployed in the following step.

### Prior milestone: Management Packer retirement

**Management Packer retirement — D-014 step 5 (2026-11-22).** Removed 12 legacy resources
and cleared the Management `default` state. Post-cleanup checks confirmed the Security
build stack, Lab AMI share, and retained Management image and snapshot. This handoff, the
runbook, roadmap, architecture, decision status, README, and charter reflect the outcome.

### Prior milestone: Circular-dependency fix and runtime hardening (D-018 / D-019)

**Repository changes only.**
The cross-account design D-017 introduced required a two-pass apply
(`wazuh-artifacts` → `wazuh-project` → re-apply `wazuh-artifacts`) because of a genuine
circular Terraform dependency between the two roots. D-018 eliminated it: a new
persistent root, `terraform/wazuh-runtime-identity/` (Lab account), now owns the Wazuh EC2's
IAM role + instance profile — split out of `terraform/wazuh-project/`, which no longer
creates any IAM role. That identity root has **zero** dependency on `terraform/wazuh-artifacts/`
(its own ECR-pull/S3-read policy is built from an explicit `security_account_id` variable +
a shared naming convention, not a live output). `terraform/wazuh-artifacts/` now requires the
identity root's role ARN and grants cross-account access **unconditionally in one apply** — no
re-apply. `terraform/wazuh-project/` also gained EC2 hardening: a dedicated security group
(zero ingress, egress scoped to the VPC endpoints only), `associate_public_ip_address = false`,
IMDSv2 enforcement, an encrypted `gp3` root volume, and real outputs (instance id, SSM
command, security-group id). **No Terraform/Packer run; no AWS resources touched.**

### Prior milestone: Lab/Security cross-account refactor (D-017)

`terraform/wazuh-project/` stopped owning the Wazuh ECR repositories / S3 bucket, consuming
the Security-owned ones via explicit variables instead. Superseded in part by the milestone
above — see D-017's status line in [DECISIONS.md](DECISIONS.md).

### Prior milestone: three-account restructure (D-014 / D-015 / D-016)

Adopted the Management / Security / Lab model with named permission sets (D-014); added
Security→Lab golden-AMI sharing by launch permission (D-015); created the persistent
`terraform/wazuh-artifacts/` root (D-016); pinned Wazuh **4.14.7** (D-009); resolved the
artifact-encryption question (D-010). Repository changes only at the time.

**Since that milestone, per the operator:** the build-path migration (steps 1–4) has run in
AWS. See *Migration and retirement evidence* above.

### Prior milestone: Packer prerequisite phase — COMPLETE, with a validated base AMI (in Management)

- **B1** — the bake script (`packer/scripts/install-wazuh-base.sh`) installs stable host
  prerequisites only; proven by the successful build + smoke test (D-011).
- **PB-1 / D-012** — a persistent, isolated, secure Packer build network
  (`terraform/packer-build/`): VPC `10.10.0.0/24`, one subnet (`map_public_ip_on_launch = false`),
  IGW + default route, builder SG with **no ingress** + egress TCP 80/443 only, builder SSM
  role/profile. **Applied** and exercised by a real build.
- **PB-2** — `.gitattributes` forces LF for `*.sh` / `*.tftpl` / `*.tf` / `*.hcl`; no CRLF
  issues in the build.
- **PB-3** — Canonical Ubuntu 24.04 ships `amazon-ssm-agent`; the successful build + smoke
  test confirmed it is present, enabled, and active.
- **PB-4 / D-013** — least-privilege Packer **execution role**
  (`cloud-secops-lab-packer-execution-role`), assumed from `CloudGuardOperator`, separate
  from the builder role. **Applied.** The first build exposed one missing IAM entry
  (`ssm:StartSession` on `AWS-StartPortForwardingSession`); corrected narrowly; a subsequent
  build ran end-to-end through the role.
- **Base AMI** — built and independently smoke-tested via Session Manager → **VALIDATED**
  (see *Validation record*).

---

## Components in code

> "In code" = implementation present in the repo. Applied state is called out per section.
> The Security Packer and artifact stacks, golden AMI, and Lab identity are live.
> Security artifact publication is verified. The Lab runtime was deployed, validated, and removed.

### Lab runtime identity — `terraform/wazuh-runtime-identity/` (D-018) — **APPLIED AND VERIFIED**

| Component | File(s) |
| --- | --- |
| `aws_iam_role.wazuh_ec2` (EC2 trust) + `aws_iam_instance_profile.wazuh_ec2` | [iam.tf](../terraform/wazuh-runtime-identity/iam.tf) |
| `AmazonSSMManagedInstanceCore` attachment | [iam.tf](../terraform/wazuh-runtime-identity/iam.tf) |
| Cross-account ECR-pull / S3-read inline policies, ARNs built deterministically from `var.security_account_id` + the naming convention shared with `terraform/wazuh-artifacts/` (not a live output — see D-018) | [iam.tf](../terraform/wazuh-runtime-identity/iam.tf) |
| Required `security_account_id` variable (12-digit-validated, non-secret) | [variables.tf](../terraform/wazuh-runtime-identity/variables.tf) |
| Account guard: required `expected_account_id` (Lab, 12-digit-validated) and the provider's `allowed_account_ids`. Terraform `>= 1.10`, `hashicorp/aws ~> 6.57.0`, no `default_tags` (2026-12-16) | [variables.tf](../terraform/wazuh-runtime-identity/variables.tf), [providers.tf](../terraform/wazuh-runtime-identity/providers.tf) |
| `prevent_destroy` on the role and the instance profile, not on the attachment or the inline policies (2026-12-16) | [iam.tf](../terraform/wazuh-runtime-identity/iam.tf) |
| Partial S3 backend (D-026), key `wazuh-runtime-identity/terraform.tfstate`, and the root README (2026-12-16). **Migrated and verified 2026-12-17 (UTC).** | [backend.tf](../terraform/wazuh-runtime-identity/backend.tf), [README.md](../terraform/wazuh-runtime-identity/README.md) |
| Outputs: `wazuh_runtime_role_arn`, `wazuh_runtime_role_name`, `wazuh_runtime_instance_profile_name` | [outputs.tf](../terraform/wazuh-runtime-identity/outputs.tf) |

The five IAM resources are live in **Lab** (`<LAB_ACCOUNT_ID>`). Since 2026-12-17 (UTC) their
state is in the Lab state bucket
([record](#phase-1-state-migration-root-1-migrated-and-verified-2026-12-17)). A checkout
initializes the backend with the [root README](../terraform/wazuh-runtime-identity/README.md).
The identity persists across redeployments of `terraform/wazuh-project/`. See the validation
record for its verified outputs.

### Wazuh runtime — `terraform/wazuh-project/` (Lab account) — **VALIDATED AND TORN DOWN**

| Component | File(s) |
| --- | --- |
| VPC `10.0.0.0/16`, private subnet `10.0.1.0/24` (`us-east-2a`), private route table + association | [networking.tf](../terraform/wazuh-project/networking.tf) |
| S3 gateway endpoint on the private route table | [endpoints.tf](../terraform/wazuh-project/endpoints.tf) |
| Interface endpoints: `ssm`, `ssmmessages`, `ec2messages`, `ecr.api`, `ecr.dkr` + endpoint SG (443 from subnet) | [endpoints.tf](../terraform/wazuh-project/endpoints.tf) |
| **New (D-019):** dedicated Wazuh EC2 security group — zero ingress; egress 443 to the VPC interface endpoints (SG-to-SG) + the S3 gateway endpoint (prefix list) | [security.tf](../terraform/wazuh-project/security.tf) |
| Provider pinning: `hashicorp/aws ~> 6.57.0`, region from `var.aws_region`; calls no `data.aws_caller_identity` and creates no IAM role (D-017/D-018). **Changed 2026-12-21 (root 2 PR):** Terraform `>= 1.10` (was `>= 1.7.0`); account guard, a required `expected_account_id` (Lab) and the provider's `allowed_account_ids`; no `default_tags`; no `prevent_destroy` anywhere (disposable, D-006) | [providers.tf](../terraform/wazuh-project/providers.tf), [variables.tf](../terraform/wazuh-project/variables.tf) |
| Partial S3 backend (D-026), key `wazuh-project/terraform.tfstate`, and the root README (2026-12-21). **Migrated and verified 2026-12-21 (UTC)**; no state object yet. | [backend.tf](../terraform/wazuh-project/backend.tf), [README.md](../terraform/wazuh-project/README.md) |
| Input variables (`project_name`, `aws_region`, `availability_zone`, `vpc_cidr`, `subnet_cidr`, `wazuh_ami_id`, `wazuh_instance_type`, `wazuh_ecr_registry`, `wazuh_artifact_bucket_name` — D-017, + **new** `wazuh_runtime_instance_profile_name` — D-018) | [variables.tf](../terraform/wazuh-project/variables.tf) |
| EC2 instance: no public IP, IMDSv2 required, encrypted `gp3` root volume (50 GB reference), dedicated SG, existing instance profile by name (D-019) | [ec2.tf](../terraform/wazuh-project/ec2.tf) |
| Outputs: `instance_id`, `ssm_start_session_command`, `security_group_id` (D-019) | [outputs.tf](../terraform/wazuh-project/outputs.tf) |

Since 2026-12-21 (UTC) this root's state is on the Lab S3 backend
([record](#phase-1-state-migration-root-2-migrated-and-verified-2026-12-21)). The key has no
object until the next apply or the recovery drill. A checkout initializes the backend with
the [root README](../terraform/wazuh-project/README.md).

**No longer present:** `ecr.tf` / `storage.tf` (removed, D-017 — moved to
`terraform/wazuh-artifacts/`); `roles.tf` (removed, D-018 — moved to
`terraform/wazuh-runtime-identity/`). This root does not own or create the Wazuh ECR
repositories, the S3 artifact bucket, or the EC2 IAM role/profile — it only consumes them.

### Persistent Packer build infrastructure — `terraform/packer-build/` (D-012 / D-013) — **APPLIED IN SECURITY, live verified**

| Component | File(s) |
| --- | --- |
| Build VPC `10.10.0.0/24` (isolated from the runtime `10.0.0.0/16` — no peering / TGW), DNS support + hostnames | [network.tf](../terraform/packer-build/network.tf) |
| One build subnet, `map_public_ip_on_launch = false` | [network.tf](../terraform/packer-build/network.tf) |
| Internet Gateway + `0.0.0.0/0` route + association | [network.tf](../terraform/packer-build/network.tf) |
| Builder security group — **no ingress**; egress TCP 80 + 443 to `0.0.0.0/0` only | [network.tf](../terraform/packer-build/network.tf) |
| Builder IAM role (`cloud-secops-lab-packer-build-ssm-role`) + `AmazonSSMManagedInstanceCore` **only** + instance profile | [iam.tf](../terraform/packer-build/iam.tf) |
| **Packer execution role** (`cloud-secops-lab-packer-execution-role`) + least-privilege inline policy (`CloudGuardOperator` SSO trust; account ID via `data.aws_caller_identity`) | [packer-execution-role.tf](../terraform/packer-build/packer-execution-role.tf) |
| Outputs (vpc/subnet/sg ids, instance-profile name, builder role ARN, **`packer_execution_role_arn`**, selector tags) | [outputs.tf](../terraform/packer-build/outputs.tf) |
| **Added 2026-12-21 (root 4):** account guard (`expected_account_id`, Security), `required_version >= 1.10`, partial `backend "s3" {}`, key `packer-build/terraform.tfstate`, `prevent_destroy` on the VPC, the subnet and the execution role, README. **Migrated and verified 2026-12-21 PT (2026-12-22 UTC)**, default workspace. | [providers.tf](../terraform/packer-build/providers.tf), [variables.tf](../terraform/packer-build/variables.tf), [backend.tf](../terraform/packer-build/backend.tf), [README.md](../terraform/packer-build/README.md) |

The persistent stack is live in Security. Since 2026-12-21 PT its state is in Security's
state bucket, default workspace, promoted from the local `security` workspace
([record](#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)). A
checkout initializes the backend with the [root README](../terraform/packer-build/README.md).
The operator reported a successful Security build. The Management `default` copy was retired,
its empty state and backups are archived outside the repository, and its historical AMI and
snapshot were retained. Use the Security stack for future Packer builds.

### Persistent Wazuh artifact layer — `terraform/wazuh-artifacts/` (D-016 / D-017 / D-018) — **APPLIED AND VERIFIED**

| Component | File(s) |
| --- | --- |
| 3 private ECR repos (`wazuh-manager` / `-indexer` / `-dashboard`, `IMMUTABLE`, scan-on-push, `for_each`) | [ecr.tf](../terraform/wazuh-artifacts/ecr.tf) |
| S3 artifact bucket (`${project}-artifacts-${account_id}`), block-public-access, SSE-S3 AES256, bucket policy **denying non-TLS** (D-010) | [storage.tf](../terraform/wazuh-artifacts/storage.tf) |
| `aws_ecr_repository_policy` (one per repo) + two S3 bucket-policy statements granting `var.lab_runtime_role_arn` pull/read access, scoped to `wazuh/*` — **unconditional, single apply** (D-018, revised from D-017's conditional design) | [ecr.tf](../terraform/wazuh-artifacts/ecr.tf), [storage.tf](../terraform/wazuh-artifacts/storage.tf) |
| `lab_runtime_role_arn` variable — **required, no default** (D-018; was optional/default-`null` under D-017) | [variables.tf](../terraform/wazuh-artifacts/variables.tf) |
| Outputs (ECR repo URL/ARN maps, bucket name/ARN, `ecr_registry`) | [outputs.tf](../terraform/wazuh-artifacts/outputs.tf) |
| Provider pin `hashicorp/aws ~> 6.57.0`, region `us-east-2`. **Changed 2026-12-21 (root 3):** Terraform `>= 1.10`, account guard (`expected_account_id`, Security) | [providers.tf](../terraform/wazuh-artifacts/providers.tf), [variables.tf](../terraform/wazuh-artifacts/variables.tf) |
| **Added 2026-12-21:** partial `backend "s3" {}`, key `wazuh-artifacts/terraform.tfstate`, `prevent_destroy` on the ECR repositories and the artifact bucket, README. **Migrated and verified 2026-12-21 PT (2026-12-22 UTC).** | [backend.tf](../terraform/wazuh-artifacts/backend.tf), [ecr.tf](../terraform/wazuh-artifacts/ecr.tf), [storage.tf](../terraform/wazuh-artifacts/storage.tf), [README.md](../terraform/wazuh-artifacts/README.md) |

The persistent stack and its Lab grants are live in **Security** (`<SECURITY_ACCOUNT_ID>`).
Since 2026-12-21 PT its state is in Security's state bucket
([record](#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)). A
checkout initializes the backend with the [root README](../terraform/wazuh-artifacts/README.md).
Use the verified outputs in the validation record. B2 and B3
populated these destinations on November 30, 2026, and the December 3 Lab first boot
consumed them.

### Golden-AMI cross-account share (D-015) — **live verified**

`packer/wazuh-ami.pkr.hcl` sets `ami_users` and `snapshot_users` to `var.lab_account_id`.
The Security AMI and snapshot grants to Lab, including Lab-side AMI visibility, were
verified on November 22. The operator reported a successful Lab launch and SSM smoke
test on September 16. See *Migration and retirement evidence* for the AMI and snapshot IDs.

### Dependency order (D-018 — one-directional; no more two-pass apply)

Earlier (D-017), `terraform/wazuh-artifacts/`'s cross-account grant needed the Lab runtime
role's ARN, but that role was created by `terraform/wazuh-project/`, which itself needed
`terraform/wazuh-artifacts/`'s outputs — a circular dependency requiring a two-pass apply.
**D-018 removes this entirely** by splitting the Lab IAM identity into its own persistent
root, applied first:

```
1. terraform/wazuh-runtime-identity/   (Lab, persistent)
     -> creates the EC2 role + instance profile.
     -> Its own ECR/S3 policy is built from var.security_account_id + a naming
        convention shared with wazuh-artifacts — NOT a live output, so this
        root depends on nothing else.

2. terraform/wazuh-artifacts/          (Security, persistent)
     -> var.lab_runtime_role_arn is now REQUIRED — supply step 1's
        wazuh_runtime_role_arn output.
     -> grants cross-account ECR pull + S3 read to exactly that role,
        in ONE apply. No re-apply needed, ever, for this reason.

3. terraform/wazuh-project/            (Lab, disposable)
     -> consumes step 1's wazuh_runtime_instance_profile_name and
        step 2's ecr_registry / artifact_bucket_name.
```

No root depends on one applied *after* it — the ordering is strictly 1 → 2 → 3. Destroying
and redeploying the disposable runtime (root 3) at any point does **not** require touching
roots 1 or 2 again, and does **not** invalidate the cross-account grant (the role it points
to isn't being recreated).

---

## Incomplete components (Partial)

| Component | What exists | What's missing |
| --- | --- | --- |
| Runtime validation coverage | One private Wazuh node in one AZ passed first boot, service health, SSM access, and cleanup. | Agent ingestion, load, HA, and Phase 2 integrations were outside the Phase 1 test. |

---

## Planned capabilities

- **Phase 2A:** Work items in order. 2A.1–2A.6 are complete.
  1. Read-only discovery (2A.1). Complete.
  2. OU design and decisions D-023–D-025 (2A.2). Complete.
  3. IaC safety baseline (2A.3): state backup, backend and recovery, baseline CI, and the
     account-settings design. Gate met; follow-ups open.
  4. Minimal organization trail (2A.4, D-025). Complete (2026-12-08). The `app-logging`
     retirement is an open follow-up.
  5. Organization structure (2A.5): create the OUs, move Security and Lab, and enable the
     SCP policy type. Complete (2026-12-08, D-027).
  6. Root access verification and break-glass (2A.6, D-024, D-028). Complete (2026-12-09);
     D-028 Accepted.
  7. Baseline SCP pilot on the Sandbox OU (2A.7).
  8. Development, QA, and Production provisioning into their target OUs (2A.8).
  9. Identity Center access, RCPs, permissions boundaries, delegated IAM administration,
     deployment identities, cost controls, and closeout (2A.9–2A.15).
- **Phase 2B:** CloudTrail, GuardDuty, Security Hub, selected Config and CloudWatch,
  centralized encrypted S3 logs, retention, and ingestion monitoring.
- **Phases 3–4:** Security Lake feasibility, Athena, OCSF where appropriate, integration
  with Wazuh, and selective response via EventBridge, Step Functions, Lambda, and SNS.
- **Phases 5–7:** Lab hosts and agents, up to two production websites with WAF and
  CloudFront logging, release promotion and rollback, end-to-end evidence, and optional
  engineering maturity. [Roadmap](ROADMAP.md)

Existing Phase 1 artifacts, access grants, and state ownership are recorded above and in
the [Runbook](RUNBOOK.md). D-020 supersedes the three-account target model. The three
existing accounts and their Phase 1 responsibilities carry forward.

## Explicitly deferred (Deferred)

Public Wazuh dashboard (ALB + ACM) · malware-analysis pipeline · vulnerability-management
pipeline · multi-AZ / HA Wazuh. See [DECISIONS.md](DECISIONS.md).

---

## Status of blockers and prerequisites

### Packer prerequisite phase — COMPLETE

| ID | Item | Status |
| --- | --- | --- |
| ~~**B1**~~ | Correct bake-time provisioning | **DONE** — [packer/scripts/install-wazuh-base.sh](../packer/scripts/install-wazuh-base.sh) (committed `bcb9013`) installs host prerequisites only; proven by the successful build + smoke test (D-011). |
| ~~**PB-1**~~ | Secure persistent Packer build network | **DONE** — [terraform/packer-build/](../terraform/packer-build/) (D-012). Fail-closed tag selectors, no-ingress SG, IMDSv2, isolated VPC. Applied and build-validated. |
| ~~**PB-2**~~ | Line-ending handling | **DONE** — `.gitattributes` forces LF for `*.sh` / `*.tftpl` / `*.tf` / `*.hcl`; no CRLF issues in the build. |
| ~~**PB-3**~~ | SSM-agent assumption | **DONE** — Canonical Ubuntu 24.04 ships `amazon-ssm-agent`; the successful build **and** the AMI smoke test confirmed it present, enabled, and active. |
| ~~**PB-4**~~ | Least-privilege Packer execution IAM | **DONE** — `cloud-secops-lab-packer-execution-role` + inline policy ([packer-execution-role.tf](../terraform/packer-build/packer-execution-role.tf), D-013), assumed from `CloudGuardOperator`, separate from the builder role. The first build exposed one missing entry (`ssm:StartSession` on `AWS-StartPortForwardingSession`); added narrowly; a subsequent build ran end-to-end. Allowed actions and the "add only on real `AccessDenied`, never `ec2:*` / `ssm:*` / all documents" rule are recorded in D-013. |
| ~~AMI~~ | Validated base AMI | **DONE — VALIDATED** (see *Validation record*). |

### Three-account migration — step 9 deployed, validated, and torn down (D-014 / D-018)

| Step | Item | Status / Detail |
| --- | --- | --- |
| 1 | Apply `terraform/packer-build/` in **Security** | **Done.** All 12 resources verified live in workspace `security`. |
| 2 | Build and validate a **Security-owned** base AMI | **Done.** `ami-0c65176e77736e736` verified available. The bake and smoke test are operator-reported. |
| 3 | Golden AMI shared to **Lab** | **Done.** AMI launch permission and snapshot access verified live. |
| 4 | Confirm Lab can launch the shared AMI + SSM smoke test | **Done** (operator-reported). |
| 5 | Retire the legacy Packer build infra in **Management** | **Done.** Twelve resources destroyed and `default` state empty. The historical AMI and snapshot were retained. |
| 6 | Apply `terraform/wazuh-runtime-identity/` in **Lab** | **Done.** Five IAM resources in `default` verified against AWS. Role ARN and instance profile name captured. |
| 7 | Apply `terraform/wazuh-artifacts/` in **Security** with the live Lab role ARN | **Done.** Ten resources, access policies, and outputs verified. |
| 8 | B2/B3 (image mirror + artifact publish) | **Published and verified.** Three immutable images and 14 configuration objects in Security. |
| 9 | Apply, validate, and tear down `terraform/wazuh-project/` in **Lab** | **Validated.** The saved plans added and later removed exactly 13 resources. Lab and Security preservation checks passed. |

### Runtime prerequisites — COMPLETE

| ID | Blocker | Detail |
| --- | --- | --- |
| ~~**B2**~~ | ECR publication verified | All three immutable tags match the reviewed digests. |
| ~~**B3**~~ | S3 publication verified | All 14 `wazuh/` objects match the reviewed checksums. |
| ~~**X-ACCT**~~ | Cross-account ECR/S3 access for the Lab runtime | **Validated in Lab.** The runtime pulled all three pinned images and synced and verified the S3 bundle on first boot. |

### Completed runtime validation and hardening

These changes and checks completed the Phase 1 runtime lifecycle.

| Gap | Notes |
| --- | --- |
| ~~Lab runtime apply~~ | **Done.** The exact reviewed plan created 13 resources in Lab. |
| ~~Runtime uses the shared AMI~~ | **Done.** The validated Lab instance used `ami-0c65176e77736e736`. |
| ~~EC2 user-data registry host~~ | **Fixed (D-017).** `install-wazuh.sh.tftpl` now takes `${ecr_registry}` from Terraform (`var.wazuh_ecr_registry`, sourced from `terraform/wazuh-artifacts/` output `ecr_registry`) instead of deriving it from `aws sts get-caller-identity`. |
| ~~Legacy `ecr.tf` / `storage.tf` removal from `wazuh-project/`~~ | **Done (D-017).** Both files removed; `terraform/wazuh-project/` now consumes Security's ECR/S3 via explicit variables. `stash@{0}` now targets a deleted file — expect a conflict if it is ever popped; it was left untouched. |
| ~~Circular dependency between `wazuh-artifacts` and `wazuh-project`~~ | **Fixed (D-018).** Lab EC2 IAM role/profile moved to the new persistent `terraform/wazuh-runtime-identity/` root, applied before `wazuh-artifacts`. No more two-pass apply. |
| ~~Dedicated EC2 security group~~ | **Done (D-019).** [security.tf](../terraform/wazuh-project/security.tf) — zero ingress; egress scoped to the VPC endpoints only. |
| ~~Explicit root volume sizing~~ | **Done (D-019).** `root_block_device { volume_type = "gp3", volume_size = 50, encrypted = true }` — 50 GB is a reference size, not a hard requirement; revisit under real indexer load. |
| ~~IMDSv2 enforcement on the runtime instance~~ | **Done (D-019).** `metadata_options { http_tokens = "required", http_put_response_hop_limit = 1 }`. |
| ~~Useful runtime Terraform outputs~~ | **Done (D-019).** `instance_id`, `ssm_start_session_command`, `security_group_id`. |
| ~~Dashboard access and Manager API connectivity~~ | **Done.** Operator verified the SSM tunnel and sign-in. A separate authenticated HTTPS request from the Dashboard container verified Manager API connectivity. |
| ~~Runtime-only teardown~~ | **Done.** The 13 resources were removed, state is empty, and live Lab IAM and Security matched the baseline. |

### Deferred quality gaps

All four Phase 1 roots are on S3: the Lab roots `wazuh-runtime-identity` since 2026-12-17
and `wazuh-project` since 2026-12-21 (UTC), and the Security roots `wazuh-artifacts` and
`packer-build` since 2026-12-21 PT (2026-12-22 UTC). CI and state recovery are **not** optional
maturity work. The 2A.3 gate required all of the following before any new Phase 2A
Terraform root is applied. **The gate is met** (2026-12-07):
- a verified off-machine state backup. **Done** (operator, 2026-12-06/07, encrypted). That
  backup can't be decrypted now; the 2026-12-17 backup is the baseline (D-030).
- a reviewed state backend, locking, and recovery design with a migration plan. **Done**
  (D-026). The backends are live in Security, Lab, and Management.
- baseline CI with no AWS credentials. **Done.** All eight jobs are green and required on
  `main`.

Done as 2A.3 follow-ups: the Phase 1 state migration (all four roots, 2026-12-17 to
2026-12-21) and the Phase 1 guard and `prevent_destroy` code (roots 3 and 4 in PR #20, merged
as `0b0db4b`). The desktop decommission is done (2026-12-21 PT). Still open: the
recovery drill, the empty default security groups (checkov triage #16 and #17, an open
decision), the Packer tag conditions, the account settings, and checkov enforcing mode.

The Phase 1 runtime remains single-AZ by design. Artifact versioning and pruning remain
open until a retention decision.

---

## Unresolved lifecycle issues

> Lab teardown verified the lifecycle split in D-016. Optional artifact retention policy is open.

### Lab consumption of published artifacts

The persistent identity and Security destinations are verified. Lab first boot verified
all 14 B3 objects, the offline generator, and all three B2 image digests.

### Artifact/image retention vs. destroy lifecycle (narrowed by D-016)

D-016 puts the ECR repos and the bucket in a **persistent** root. Post-teardown checks
confirmed that all images and objects survived. Whether to prune older versions remains open.

---

## Open decisions / open questions

| Decision needed | Review point |
| --- | --- |
| Register a second MFA device for the Management root user, stored separately from the first, so that losing one device isn't a lockout ([recommendation](RUNBOOK.md#break-glass-procedure)) | Operator decision, no deadline. If done, record it here (no serials). |
| SCP Region policy for NonProduction and Production: the `us-east-1` workload needs ([2A.7 Q3](designs/2A7-scp-baseline.md#9-architect-decisions-2026-12-16), deferred; the architect leans toward a Production `us-east-1` allowance for CloudFront-tied services and SprintOps moving to `us-east-2`). Q1–Q2 and Q4–Q10 were decided on 2026-12-16 (D-029 Accepted). | 2A.8 and the Phase 5 website design |
| Workforce access and recovery, RCP scope, IAM boundaries (including for permission sets) and deployment trust | 2A.9–2A.13 |
| Keep or delete the stopped `app-logging` trail's 0.6 MB of 2024 logs, then retire its KMS key (about $1/month) and log group | 2A.4 follow-up (D-025, [runbook step 6](RUNBOOK.md#step-6--retire-the-stopped-app-logging-trail-design-only)), separately authorized. The new organization trail is verified, so this is unblocked. The [inventory](#management-workload-inventory-2026-12-07) has the facts. |
| Authorize the recovery drill on `wazuh-project` | 2A.3 follow-up. The Phase 1 state migration ([root 1](#phase-1-state-migration-root-1-migrated-and-verified-2026-12-17), [root 2](#phase-1-state-migration-root-2-migrated-and-verified-2026-12-21), [roots 3 and 4](#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)) and the [desktop decommission](#desktop-decommission-completed-2026-12-21) are complete. The drill writes the first state object for `wazuh-project`, so it needs the operator's authorization. |
| Empty default security group for `wazuh-project` ([checkov triage](designs/checkov-baseline.md) #17): add it as a separate reviewed change before the next runtime deploy, or not at all. The same for `packer-build`'s build VPC (#16) | Architect. Not in root 2's migration PR, nor in the roots 3 and 4 PR: each changes no resources ([root 2 record](#phase-1-state-migration-root-2-migrated-and-verified-2026-12-21), [roots 3 and 4](#phase-1-state-migration-roots-3-and-4-prepared-2026-12-21)) |
| Packer execution role breadth: EC2 actions and image or snapshot attribute permissions on all resources | 2A.3 design of tag conditions and snapshot block-public-access (image block-public-access is already on). See D-013. Code and settings changes need separate authorization. |
| Cost alert thresholds and allocation tags, approved cost envelope, preventive SCPs | 2A.14 and 2B. Charter amounts are provisional. The operator reads the billing baseline in the Billing console. |
| Service enrollment and regional scope, central log access, encryption and retention | 2B design |
| Security Lake versus the established EventBridge → Firehose → S3 → SQS → Wazuh path, source/schema coverage, Wazuh subscription and replay | 3, after Phase 2B source and cost baselines |
| Production response authorization, escalation and recovery | 4, before any production action |
| Website architecture, release approval, monitoring and rollback objectives, and the migration plan for Chillstepdudes (Management → Production) and SprintOps (→ Development) | 5 workload design (D-023) |
| ECR image and S3 artifact retention and pruning | D-016 and D-021. Keep existing published artifacts available to Lab. |

## Exact next logical task

**Next: the 2A.7 code PR, then the recovery drill on `wazuh-project`.** Both run on any
workstation set up per [WORKSTATION_SETUP.md](WORKSTATION_SETUP.md): no task needs a
specific machine. The desktop decommission is complete
([record](#desktop-decommission-completed-2026-12-21)).
1. **The 2A.7 code PR**, `terraform/organization/scps/` (details below). **Its prerequisite:**
   the design's read-only operator checks OC-1 to OC-9, which aren't recorded yet. The design
   orders the code PR after them, and OC-5 finalizes G4's exemption list.
2. **The recovery drill on Lab `wazuh-project`** (2A.3 follow-up), separately authorized.
   It is an AWS write: the key has no object yet, so the drill writes the first version.

**Phase 1 state migration: complete (2026-12-21).** One root at a time, each separately
authorized and after a fresh encrypted backup, following the
[2A.3 design, section 6](designs/2A3-iac-safety-baseline.md#6-state-migration-and-recovery-drill)
in the order the architect set on 2026-12-21 (the design still shows the old one). Each
root's code came first, in a reviewed PR that changed no resources, and each run followed the
[RUNBOOK](RUNBOOK.md#phase-1-state-migration).
- **Root 1, `wazuh-runtime-identity` (Lab):** 2026-12-17 (UTC), no-change plan
  ([record](#phase-1-state-migration-root-1-migrated-and-verified-2026-12-17)). PR #18
  (`e5b373a`).
- **Root 2, `wazuh-project` (Lab):** 2026-12-21 (UTC). Its state was empty, so the key has no
  object yet, and the success check was step 4b
  ([record](#phase-1-state-migration-root-2-migrated-and-verified-2026-12-21)). PR #19
  (`43260f4`). With both Lab roots on S3, the 2A.7 apply's precondition "Lab Phase 1 roots
  migrated" is **met**.
- **Roots 3 and 4, `wazuh-artifacts` and `packer-build` (Security):** 2026-12-21 PT
  (2026-12-22 UTC), in one session after one backup, each with a no-change plan. Root 4's
  `security` state was promoted to the default workspace first, and the empty Management
  `default` state was archived, not migrated
  ([record](#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)). PR #20,
  merged as `0b0db4b`.
- The former local files were archived on the desktop, then moved into the decommission
  backup in `manual-backups/` and deleted
  ([record](#desktop-decommission-completed-2026-12-21)).

**Running a Phase 1 root from any checkout.** Init it from its README, with the Git-ignored
`backend.<account>.hcl` and its `key=`, without `-upgrade` and against the committed
`.terraform.lock.hcl` (HCSEC-2026-64 freeze). Then the RUNBOOK's `lockcheck` must print
`PASS`. Read `packer-build` outputs from its default workspace, never `security`.

**The 2A.7 operator checks, before the code PR.** The [design](designs/2A7-scp-baseline.md) and
[D-029](DECISIONS.md#d-029--baseline-scps-2a7) are **Accepted** (2026-12-16, architect
review; [decisions](designs/2A7-scp-baseline.md#9-architect-decisions-2026-12-16)).
- The operator runs the design's read-only operator checks OC-1 to OC-9 under the
  `cloudguard-readonly-*` profiles. These are read-only AWS commands, so they need the
  operator's usual authorization for read-only use.
- OC-5 finalizes G4's exemption list.

**After the checks: the 2A.7 code PR**, `terraform/organization/scps/` with its CI and unit
test, and the RUNBOOK updates the design lists (including the break-glass table's detach,
re-attach and trail evidence for `cloudguard-deny-root-longterm`). **Then the 2A.7 apply**, wave
by wave, on the Sandbox OU (Lab), separately authorized. Its migration precondition is met
(both Lab roots on S3, 2026-12-21). 2A.7 must be complete before 2A.8,
whose first step for each new account is the D-028 trust.

2A.6 is complete ([record](#phase-2a6-root-access-and-break-glass-applied-2026-12-09)). The 2A.5 `EnablePolicyType` follow-up and the 2A.4 4d
re-run are closed ([record](#2a4-and-2a5-follow-ups-recorded-2026-12-09)).

**Boundary reminder (D-027).** The organization resource is not in Terraform. If a later
decision ever imports `aws_organizations_organization`, its `aws_service_access_principals`
**must** keep `cloudtrail.amazonaws.com`, `iam.amazonaws.com`, and `sso.amazonaws.com`, and
its `enabled_policy_types` must list every enabled type, now including
`SERVICE_CONTROL_POLICY`. Terraform disables anything missing from those lists. That would
break the organization trail, IAM delegated administration (D-024), IAM Identity Center, or
the SCPs.

Open 2A.4 follow-up, separately authorized; it doesn't block 2A.7:
- Retire the stopped `app-logging` trail
  ([runbook step 6](RUNBOOK.md#step-6--retire-the-stopped-app-logging-trail-design-only)).

The other 2A.3 follow-ups stay open, each separately authorized:
- the recovery drill on Lab `wazuh-project`, possible since its migration
- the Packer tag-condition change and its test build
- the account settings
- checkov enforcing mode

**Open follow-up: a rebuild-from-zero inventory.** Document, for rebuilding the platform from
nothing:
- what is reproducible from code
- what is manual: IAM Identity Center, the D-027 CLI toggles, the D-028 trust, the GitHub
  ruleset, the account settings, and the Management workloads
- what can't be reproduced

Then place the gap-closing work in 2A.8, 2A.9, 2A.15 and Phase 5.

IAM Identity Center has four permission sets (verified 2026-12-07). The eight documented
CLI profiles map onto them:
- `cloudguard-admin`, `security-admin`, and `lab-admin` use `AdministratorAccess` in
  Management, Security, and Lab.
- `security` uses `CloudGuardOperator` in Security, its only assignment. The Management
  assignment that discovery found was removed on 2026-12-07.
- `lab` uses `LabOperator` (`PowerUserAccess`) in Lab.
- `cloudguard-readonly-mgmt`, `cloudguard-readonly-security`, and
  `cloudguard-readonly-lab` use `CloudGuardReadOnly` (`SecurityAudit`).

### Desktop decommission checklist (follow-up after roots 3 and 4 merge)

**Done, 2026-12-21 PT** ([record](#desktop-decommission-completed-2026-12-21)). Items 1–5 ran
on the desktop; items 6 and 7 are in the same record change. Kept as written, for reference.

**Not done in the roots 3 and 4 PR.** Start it only after both roots are on S3 and their PR has
merged. If root 4 was rolled back, its local state stays on the desktop, and the checklist
waits for root 4's next attempt. The upload is an AWS write, and the deletions can't be
undone, so it needs the operator's authorization. Delete nothing until the backup that holds
it is verified and uploaded.
1. **Done.** **Final backup.** One encrypted backup, made with the
   [RUNBOOK prerequisite](RUNBOOK.md#per-root-procedure)'s gpg procedure, holding:
   - every `*.tfstate*` file left in the checkout
   - `~/cloudguard-state-archive`, with the archives of all four roots
   - the saved plans (`*.tfplan`; two in `terraform/packer-build/`), which hold state data
   - `.cloudguard-build/`
   - the 2A.1 discovery raw output, `~/cloudguard-discovery-raw` in the WSL home
     ([2A.1 record](#phase-2a1-read-only-discovery-december-7))

   Verify it by decrypting and listing it, then upload it to `manual-backups/` and verify the
   streamed SHA-256 ([D-030](DECISIONS.md#d-030--encrypted-manual-state-backups-in-securitys-state-bucket)).
   Record it.
2. **Done.** **Delete the plaintext state** from the desktop checkout (`*.tfstate*` and the saved plans)
   and `~/cloudguard-state-archive`, after step 1.
3. **Done.** **Delete the discovery raw output** after step 1: it is in that backup.
4. **Done.** **The desktop Git stash** `stash@{0}` ("preserve ecr comment changes"): review it, then
   commit what's worth keeping or drop it. It modifies the removed
   `terraform/wazuh-project/ecr.tf`, so it can't be applied as it is.
5. **Done.** **`.cloudguard-build/`:** decide whether `scripts/wazuh_artifacts.py` can regenerate it. If
   it can, delete it after step 1. If not, keep it in the backup and record why.
6. **Done.** **This file's "Resume in the local checkout"** (now "Resume on any workstation")
   and "Local checkout continuity": rewrite them so that no step depends on the desktop.
7. **Done.** **`WORKSTATION_SETUP.md` and `scripts/check_workstation.sh`**, from the
   former backlog: `set +H`, `jq`, `gh`, Terraform 1.17.2 from
   HashiCorp's official release binary and never a snap, and bash for the RUNBOOK blocks.

### Do NOT work on yet

D-023–D-025 and D-027 are decisions, not authorizations. None of the following is authorized
until its roadmap item is reached and explicitly authorized:

- **HCSEC-2026-64 freeze**, until HashiCorp confirms credential rotation
  ([response](#hcsec-2026-64-response-2026-12-07)):
  - no `terraform init -upgrade`
  - no new Terraform, provider, Packer, or plugin versions
  - no AMI rebuild

- Changes to the 2A.4 organization trail, its log bucket, or CloudTrail trusted access; any
  other CloudTrail creation; and removal of the `app-logging` trail (runbook step 6). Each
  needs explicit authorization.
- Changes to the 2A.5 structure (`terraform/organization/structure/`): new or moved OUs or
  accounts, and enabling any other policy type. Changing trusted access or the feature set
  is a reviewed CLI step under D-027, each separately authorized.
- **Custom SCPs:** creating or attaching any SCP, RCP or other organization policy.
  - SCP **content** is designed and accepted
    ([2A.7 design](designs/2A7-scp-baseline.md), D-029 Accepted 2026-12-16).
  - The 2A.7 **code PR** waits for the operator checks.
  - The 2A.7 **apply** waits for the code PR, and then needs its own authorization, wave by
    wave. Its migration precondition is met: both Lab Phase 1 roots are on S3 (2026-12-17
    and 2026-12-21). For `wazuh-project` that precondition is the S3 backend with step 4b
    passed, not a no-change plan
    ([design 7.1](designs/2A7-scp-baseline.md#71-rollout), amended 2026-12-21).
  - RCPs wait for 2A.10.
  - Today only AWS's automatic `FullAWSAccess` is attached. Don't detach it, and don't
    disable the SCP policy type.
- **Account creation** or closure, including adding new `aws_organizations_account`
  resources to the structure root. Wait for 2A.8.
- **Creating `CloudGuardBreakGlass`** in Management outside a declared break-glass
  ([D-028](DECISIONS.md#d-028--organizationaccountaccessrole-trust-posture),
  [procedure](RUNBOOK.md#break-glass-procedure)). The name is reserved; the role must not
  exist otherwise.
- IAM Identity Center changes.
- Account-setting changes: snapshot or image block-public-access, the S3 account-level
  public access block, and EBS default encryption. 2A.3 designs these. Applying them is a
  separate authorized task.
- Enrolling or enabling GuardDuty, Security Hub, Config, Security Lake, or other security
  services (Phase 2B).
- Migrating the Chillstepdudes or SprintOps workloads (Phase 5).
- Terraform `apply` or `destroy`, including the D-026 bootstrap in Development, QA, and
  Production (2A.8), the recovery drill, Packer builds, and ECR or S3 publishing.
- Any other AWS mutation.

### Latest documentation milestone

The latest milestone is the
[2A.6 run record](#phase-2a6-root-access-and-break-glass-applied-2026-12-09) (2026-12-09), with D-028 Accepted and the RUNBOOK fixes from the run.
It updated `README.md` and `docs/{CURRENT_STATE,ROADMAP,DECISIONS,RUNBOOK}.md`. `AGENTS.md`
and `ARCHITECTURE.md` needed no change: neither states 2A.6 status. Before it came the
[2A.6 root access code](#phase-2a6-root-access-code-2026-12-09) (2026-12-09) and its review
follow-up (PR #13), with D-028 (then Proposed), `scripts/trail_events.py` and its tests, and the
[2A.4 and 2A.5 follow-up record](#2a4-and-2a5-follow-ups-recorded-2026-12-09). It updated
`docs/{CURRENT_STATE,ROADMAP,DECISIONS,RUNBOOK}.md` and added the two scripts.
`README.md`, `AGENTS.md`, and `ARCHITECTURE.md` needed no change: 2A.6 was then the next
task, no fast fact changed, and the architecture doesn't describe the role. Before it came
the [2A.5 apply record](#phase-2a5-organization-structure-applied-2026-12-0708) (2026-12-08),
which updated `README.md`, `AGENTS.md`, `docs/{CURRENT_STATE,ROADMAP,DECISIONS,ARCHITECTURE,RUNBOOK}.md`.
Before it came the pre-apply tag fix (PR #10) and the
[2A.5 organization structure code](#phase-2a5-organization-structure-code-2026-12-08)
(2026-12-08), with D-027, which updated `README.md`, `AGENTS.md`, `.env.example`,
`docs/{CURRENT_STATE,ROADMAP,DECISIONS,ARCHITECTURE,RUNBOOK}.md`, and the
[checkov baseline](designs/checkov-baseline.md). Before it came the
[2A.4 apply record](#phase-2a4-organization-trail-applied-2026-12-0708) (2026-12-08), which
updated `README.md`, `AGENTS.md`, `docs/{CURRENT_STATE,ROADMAP,DECISIONS,ARCHITECTURE,RUNBOOK}.md`.
Before that came the [2A.4 code](#phase-2a4-organization-trail-code-2026-12-07) and the
[D-026 bootstrap record](#d-026-state-backends-bootstrapped-2026-12-07)
(2026-12-07), which closed the 2A.3 gate. The bootstrap record updated `README.md`, `AGENTS.md`,
`docs/{CURRENT_STATE,ROADMAP,DECISIONS,ARCHITECTURE}.md`, the
[2A.3 design](designs/2A3-iac-safety-baseline.md), and the bootstrap README. Before it came
the [Phase 2A.3 IaC safety baseline](#phase-2a3-iac-safety-baseline-december-7) and the
[Phase 2A.2 decisions](#phase-2a2-decisions-december-7). Before
that came the [December 6 charter alignment pass](#december-6-charter-alignment-pass). The earlier
December 6 scope rewrite updated `README.md`, `AGENTS.md`, and
`docs/{PROJECT_CHARTER,ARCHITECTURE,CURRENT_STATE,ROADMAP,DECISIONS,RUNBOOK}.md`.
D-020 expands the target account model, D-021 clarifies infrastructure lifecycle, and
D-022 records the hybrid security direction. D-023 has since settled the OU hierarchy.
Security data path selection remains open. No Phase 1 operational blocker was identified in this review.
The authorized 2A.1 discovery session ran on 2026-12-07. Phase 1 validation evidence is
retained from prior runs. On 2026-12-07 the [2A.2 decisions](#phase-2a2-decisions-december-7)
updated `README.md` and `docs/{PROJECT_CHARTER,ARCHITECTURE,CURRENT_STATE,ROADMAP,DECISIONS,RUNBOOK}.md`.

---

## Relevant source files

| Path | Role |
| --- | --- |
| [docs/WORKSTATION_SETUP.md](WORKSTATION_SETUP.md) | **Added 2026-12-21.** Workstation setup for macOS arm64 and Ubuntu/WSL: pinned tools, SSO profiles, `.env.local` and backend files, root init, the Apple Silicon notes, the B1 and B2 acceptance test |
| [scripts/check_workstation.sh](../scripts/check_workstation.sh) | **Added 2026-12-21.** Read-only workstation check: pinned tool versions (read from the repository), bash 5, GNU tools, local files Git-ignored, no local state, Git identity; `--aws` adds masked STS checks per profile |
| [scripts/wazuh_artifacts.py](../scripts/wazuh_artifacts.py) | B2 and B3 credential-free preview and guarded publication/verification |
| [scripts/trail_events.py](../scripts/trail_events.py) | Lists selected CloudTrail events from downloaded organization-trail log files, masked (2A.5 step 6e, 2A.6 step 6). Tests: [scripts/test_trail_events.py](../scripts/test_trail_events.py) |
| [scripts/prepare_wazuh_bundle.py](../scripts/prepare_wazuh_bundle.py) | Assembles the allowlisted B3 payload, validates Compose, and generates the S3 checksum manifest |
| [wazuh/](../wazuh/) | Reviewed image digests, single-node Compose configuration, offline generator wrapper, and runtime credential provisioner |
| [terraform/packer-build/](../terraform/packer-build/) | Terraform root — **persistent Packer build infrastructure** (D-012). Applied **in Security** per the operator (originally Management). Do not destroy with the runtime. State in Security's S3 bucket, default workspace, since 2026-12-21 PT (root 4) |
| [terraform/packer-build/README.md](../terraform/packer-build/README.md) | **Added 2026-12-21.** Purpose, state and workspaces, account guard, inputs, the 12 resources with their `prevent_destroy` choice, init after the migration, the two-part rollback |
| [terraform/packer-build/backend.tf](../terraform/packer-build/backend.tf) | **Added 2026-12-21.** Partial `backend "s3" {}` (D-026), default workspace. Init reuses the Git-ignored `backend.security.hcl` with a `key=` override |
| [terraform/packer-build/providers.tf](../terraform/packer-build/providers.tf), [variables.tf](../terraform/packer-build/variables.tf) | **Changed 2026-12-21:** `required_version >= 1.10`, `allowed_account_ids = [var.expected_account_id]`, required `expected_account_id` (Security) |
| [terraform/packer-build/network.tf](../terraform/packer-build/network.tf) | **Changed 2026-12-21:** `prevent_destroy` on the build VPC and the subnet |
| [terraform/packer-build/packer-execution-role.tf](../terraform/packer-build/packer-execution-role.tf) | Packer execution role + least-privilege policy (PB-4 / D-013), incl. `ec2:ModifyImageAttribute` / `ec2:ModifySnapshotAttribute` (region-scoped) for the Lab AMI share (D-015). **Changed 2026-12-21:** `prevent_destroy` on the role |
| [terraform/wazuh-runtime-identity/](../terraform/wazuh-runtime-identity/) | Persistent Lab EC2 IAM role and instance profile (D-018). Applied and verified in Lab. State in the Lab S3 bucket since 2026-12-17 (UTC). |
| [terraform/wazuh-runtime-identity/README.md](../terraform/wazuh-runtime-identity/README.md) | **Added 2026-12-16.** Purpose, state, account guard, inputs, the five resources with their `prevent_destroy` choice, init and plan, rollback |
| [terraform/wazuh-runtime-identity/backend.tf](../terraform/wazuh-runtime-identity/backend.tf) | **Added 2026-12-16.** Partial `backend "s3" {}` (D-026). Init reuses the Git-ignored `backend.lab.hcl` with a `key=` override |
| [terraform/wazuh-runtime-identity/providers.tf](../terraform/wazuh-runtime-identity/providers.tf) | **Changed 2026-12-16:** `required_version >= 1.10`, `allowed_account_ids = [var.expected_account_id]` |
| [terraform/wazuh-runtime-identity/iam.tf](../terraform/wazuh-runtime-identity/iam.tf) | `aws_iam_role.wazuh_ec2` + `aws_iam_instance_profile.wazuh_ec2` (moved from `wazuh-project/roles.tf`) + deterministic cross-account ECR/S3 policy built from `var.security_account_id`. **Changed 2026-12-16:** `prevent_destroy` on the role and the profile |
| [terraform/wazuh-runtime-identity/variables.tf](../terraform/wazuh-runtime-identity/variables.tf) | Required `security_account_id` (12-digit-validated). **Added 2026-12-16:** required `expected_account_id` (Lab) |
| [terraform/wazuh-runtime-identity/outputs.tf](../terraform/wazuh-runtime-identity/outputs.tf) | `wazuh_runtime_role_arn` (→ `wazuh-artifacts`), `wazuh_runtime_instance_profile_name` (→ `wazuh-project`) |
| [terraform/wazuh-artifacts/](../terraform/wazuh-artifacts/) | Persistent Security ECR, S3, and cross-account grants (D-016/D-018). Applied and verified in Security. State in Security's S3 bucket since 2026-12-21 PT (root 3) |
| [terraform/wazuh-artifacts/README.md](../terraform/wazuh-artifacts/README.md) | **Added 2026-12-21.** Purpose, state, account guard, inputs and their sources, the 10 resources with their `prevent_destroy` choice, init after the migration, rollback |
| [terraform/wazuh-artifacts/backend.tf](../terraform/wazuh-artifacts/backend.tf) | **Added 2026-12-21.** Partial `backend "s3" {}` (D-026). Init reuses the Git-ignored `backend.security.hcl` with a `key=` override |
| [terraform/wazuh-artifacts/providers.tf](../terraform/wazuh-artifacts/providers.tf) | **Changed 2026-12-21:** `required_version >= 1.10`, `allowed_account_ids = [var.expected_account_id]` |
| [terraform/wazuh-artifacts/variables.tf](../terraform/wazuh-artifacts/variables.tf) | **Changed 2026-09-16 (D-018):** `lab_runtime_role_arn` is now **required** (was optional/default-`null` under D-017). **Added 2026-12-21:** required `expected_account_id` (Security) |
| [terraform/wazuh-artifacts/ecr.tf](../terraform/wazuh-artifacts/ecr.tf) | **Changed 2026-09-16 (D-018):** `aws_ecr_repository_policy.lab_pull` is now unconditional (`for_each = local.ecr_repositories`). **Changed 2026-12-21:** `prevent_destroy` on the repositories |
| [terraform/wazuh-artifacts/storage.tf](../terraform/wazuh-artifacts/storage.tf) | **Changed 2026-09-16 (D-018):** bucket policy's Lab-read statements are now unconditional (no more `concat()` with a conditional list). **Changed 2026-12-21:** `prevent_destroy` on the bucket |
| [terraform/wazuh-artifacts/outputs.tf](../terraform/wazuh-artifacts/outputs.tf) | **Changed 2026-09-16 (D-018):** removed `lab_cross_account_access_granted` (no longer meaningful — always true now) |
| [terraform/wazuh-project/](../terraform/wazuh-project/) | Terraform root for the **disposable Lab runtime** (D-014). Applied last and torn down separately. Its empty state is on the Lab S3 backend since 2026-12-21 (UTC); no state object yet. |
| [terraform/wazuh-project/README.md](../terraform/wazuh-project/README.md) | **Added 2026-12-21.** Purpose, the D-006 lifecycle and why there is no `prevent_destroy`, state, account guard, inputs and their sources, the 13 resources, init after the migration, rollback |
| [terraform/wazuh-project/backend.tf](../terraform/wazuh-project/backend.tf) | **Added 2026-12-21.** Partial `backend "s3" {}` (D-026). Init reuses the Git-ignored `backend.lab.hcl` with a `key=` override |
| [terraform/wazuh-project/providers.tf](../terraform/wazuh-project/providers.tf) | **Changed 2026-09-16 (D-018):** header rewritten for the 3-root dependency order; documents that this root creates no IAM role any more. **Changed 2026-12-21:** `required_version >= 1.10`, `allowed_account_ids = [var.expected_account_id]`, header on state and on no `prevent_destroy` |
| [terraform/wazuh-project/variables.tf](../terraform/wazuh-project/variables.tf) | **Changed 2026-09-16 (D-018):** removed `wazuh_ecr_repository_arns` (no longer needed — IAM moved out); added required `wazuh_runtime_instance_profile_name`. **Added 2026-12-21:** required `expected_account_id` (Lab) |
| [terraform/wazuh-project/ec2.tf](../terraform/wazuh-project/ec2.tf) | **Changed 2026-09-16 (D-019):** dedicated SG, `associate_public_ip_address = false`, IMDSv2 `metadata_options`, encrypted `gp3` `root_block_device`, `iam_instance_profile` by variable, not local resource |
| [terraform/wazuh-project/security.tf](../terraform/wazuh-project/security.tf) | **Added 2026-09-16 (D-019).** Dedicated Wazuh EC2 security group |
| [terraform/wazuh-project/outputs.tf](../terraform/wazuh-project/outputs.tf) | **Changed 2026-09-16 (D-018):** `wazuh_runtime_role_arn` removed (role no longer created here); added `instance_id`, `ssm_start_session_command`, `security_group_id` |
| ~~terraform/wazuh-project/roles.tf~~ | **Removed 2026-09-16 (D-018).** Moved to `terraform/wazuh-runtime-identity/iam.tf` |
| ~~terraform/wazuh-project/ecr.tf~~ / ~~storage.tf~~ | **Removed (D-017).** Superseded by `wazuh-artifacts/`. The desktop's `stash@{0}`, which modified the deleted `ecr.tf`, was dropped at the decommission (2026-12-21 PT); its patch is in the decommission backup |
| [terraform/wazuh-project/scripts/install-wazuh.sh.tftpl](../terraform/wazuh-project/scripts/install-wazuh.sh.tftpl) | `ECR_REGISTRY` comes from `${ecr_registry}` (Terraform), not `aws sts get-caller-identity` (D-017) |
| [packer/wazuh-ami.pkr.hcl](../packer/wazuh-ami.pkr.hcl) | AMI build definition — build-network filters, `assume_role`, and **`ami_users` / `snapshot_users`** for the Lab share (D-015) |
| [packer/ami-sharing.pkr.hcl](../packer/ami-sharing.pkr.hcl) | Required (no-default) `lab_account_id` variable |
| [packer/build-identity.pkr.hcl](../packer/build-identity.pkr.hcl) | `packer_execution_role_arn` var |
| [packer/scripts/install-wazuh-base.sh](../packer/scripts/install-wazuh-base.sh) | Bake-time host provisioner — **B1 done**; host-prerequisites-only boundary (D-011) unchanged by the 2026-09-16 changes |

The pre-`333460c` combined bootstrap (`git show cca2387:terraform/wazuh-project/scripts/install-wazuh.sh`)
is kept only as historical reference for the Docker/kernel steps; it also contains runtime
logic and an old Wazuh version and must not be copied wholesale.

---

## Handoff notes

- Resume from the repository on any workstation set up per [WORKSTATION_SETUP.md](WORKSTATION_SETUP.md). See *Local checkout continuity*.
- **Account and lifecycle layering (D-020 / D-021):** Management owns governance,
  IAM Identity Center, and billing. Security owns persistent build and artifact resources
  and will host shared security services. Lab owns the persistent runtime identity and
  disposable Wazuh runtime. Workload account provisioning remains pending. Routine Lab
  teardown is limited to the runtime root. The ephemeral builder and reusable golden AMI
  follow separate lifecycles.
- **Packer is live in Security.** For Terraform reads and changes to the build root, use
  `security-admin` with the default workspace on the S3 backend and
  `TF_VAR_expected_account_id` ([README](../terraform/packer-build/README.md)). Never
  `TF_WORKSPACE=security`: that was the local workspace until root 4's migration
  (2026-12-21 PT). The retired Management `default` state was empty; it and its backups are
  archived outside the repository. The Lab IAM identity is live, and its state has been in
  the Lab S3 bucket since 2026-12-17 (UTC). The Security artifact stack is live, its state in
  Security's S3 bucket since 2026-12-21 PT, and the published artifacts are verified. The
  separate Lab runtime is torn down, and its empty state is on the Lab S3 backend.
- The historical design (`t3.large`, ~50 GB EBS, `git clone wazuh-docker`) is **partly
  superseded** by `333460c` (→ `c5a.xlarge`, delivery via private ECR + S3 —
  [DECISIONS.md](DECISIONS.md) D-009). D-019 later added an explicit encrypted 50 GiB `gp3`
  root volume. Wazuh is now **pinned to 4.14.7** (D-009);
  B2/B3 target that version.
- Cost: Published artifacts and the two retained snapshots are estimated at **$1.05/month**
  combined at full snapshot size, plus usage. The Lab runtime's fixed **$0.2095/hour**
  costs ended with resource removal. Accrued usage can appear later.
- **Four Phase 1 Terraform roots plus the D-026 bootstrap root** (D-008 → D-012 → D-016 →
  D-018 → D-026). Each split is justified by a materially different lifecycle, and for
  `wazuh-artifacts/` and `wazuh-runtime-identity/`, by cross-account ownership. The bootstrap
  root runs once per account and is applied in Security, Lab, and Management. Don't add
  others speculatively. 2A.4 added two roots on the new backends, a Security log-bucket root
  and then a Management organization-trail root. Both were applied on 2026-12-07/08. 2A.5
  added the Management `terraform/organization/structure/` root (D-027), applied on 2026-12-08.
- **PB-4 / D-013 + D-015:** the execution-role policy is derived from the *current*
  `amazon-ebs` config, which now includes `ami_users` / `snapshot_users` → it grants
  `ec2:ModifyImageAttribute` / `ec2:ModifySnapshotAttribute` scoped to this region's
  `image/*` / `snapshot/*` (cannot publish, cannot copy). If the config changes again,
  re-derive — add only the specific denied action per real `AccessDenied`, never `ec2:*` /
  `ssm:*` / all documents / all resources. Account IDs come from variables or the
  Git-ignored local `.env.local`, and the documentation does not include them. The known
  exception is `wazuh/images.json`. Git history before the December 6, 2026 cleanup still
  contains account IDs. `lab_account_id` is a **required** Packer var (no default),
  non-secret, supplied via `PKR_VAR_lab_account_id` from `CLOUDGUARD_LAB_ACCOUNT_ID`.
- **D-018 (2026-09-16): the circular dependency is gone; apply order is strictly
  one-directional.** `terraform/wazuh-runtime-identity/` (Lab, persistent) owns the EC2
  role/profile and is applied **first** — its own ECR/S3 policy is built deterministically
  from a required `security_account_id` variable + the naming convention shared with
  `wazuh-artifacts`, not a live output, so it depends on nothing. `terraform/wazuh-artifacts/`
  (Security) is applied **second**, now requiring `lab_runtime_role_arn` (no default) and
  granting cross-account access **unconditionally in one apply** — no more re-apply.
  `terraform/wazuh-project/` (Lab, disposable) is applied **third**, consuming both earlier
  roots' outputs and creating no IAM role of its own. See *Dependency order* above before
  assuming any two-pass sequence is still needed — it is not.
- **`git stash@{0}` is gone.** It targeted the deleted `wazuh-project/ecr.tf` (D-017). It
  was dropped at the desktop decommission (2026-12-21 PT), after its patch went into the
  decommission backup.
- The November 22 AWS reads and Terraform results are recorded under *Migration and
  retirement evidence*. The September Security bake and Lab SSM smoke test are recorded
  from the operator's report.
- When you finish a substantial task, update this file (Snapshot, milestone, blockers/gaps,
  open decisions, next task) and any other doc whose assumptions changed.
