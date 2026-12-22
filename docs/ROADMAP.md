# CloudGuard — Roadmap

**Complete** means the phase exit criteria have recorded evidence. **Next** identifies the
next phase, with implementation starting only when requested.
**In progress** means some of the phase's work items are complete.
**Planned** means approved scope with work pending. **Optional** means independent of initial
platform completion. Item-level labels distinguish **Implemented** code, **Partial**
capabilities, **Validated** evidence, and **Deferred** scope.

| Phase | Title | Status |
| --- | --- | --- |
| 0 | Repository / Project Foundation | Complete |
| 1 | Private Wazuh Platform | Complete |
| 2A | Multi-Account Governance & Identity Engineering | In progress (2A.1–2A.6 complete; 2A.7 design accepted) |
| 2B | AWS Security Sources & Centralized Telemetry | Planned |
| 3 | Hybrid Security Data Integration | Planned |
| 4 | Selective Automated Response | Planned |
| 5 | Lab & Production Workloads | Planned |
| 6 | End-to-End Validation & Portfolio Completion | Planned |
| 7 | Engineering Maturity | Optional |

[Current handoff and exact next task](CURRENT_STATE.md#exact-next-logical-task)

---

## Phase 0 — Repository / Project Foundation

Goal: the repository is self-describing — a new contributor can orient and resume work from
version control alone.

**Prerequisites and dependencies.** Existing repository and version control. This phase
has no AWS provisioning dependency.

**Core deliverable.** GitHub `main` (`2116363`) merged PR #1 (`41a4ac1`) on December 3,
2026 and contains these documents. The December 6, 2026 revisions are committed on branch
`docs/dec6-charter-alignment`.

| Item | Status |
| --- | --- |
| `README.md` as a real entry point | Complete |
| `AGENTS.md` (contributor guide: reading order, source-of-truth, continuity rules) | Complete |
| `CLAUDE.md` (tool-specific instruction file, defers to `AGENTS.md`) | Complete |
| `docs/PROJECT_CHARTER.md` | Complete |
| `docs/ARCHITECTURE.md` (current vs target, diagrams) | Complete |
| `docs/CURRENT_STATE.md` (handoff) | Complete — must be kept updated every substantial task |
| `docs/ROADMAP.md` | Complete (this file) |
| `docs/DECISIONS.md` | Complete |
| `docs/RUNBOOK.md` | Complete. Runtime operations and evidence are tracked in Phase 1. |

**Exit criteria met.** The nine documentation deliverables above are present and versioned,
with a canonical reading order and a handoff for the next phase.

---

## Phase 1 — Private Wazuh Platform *(complete)*

Goal: **the private single-node Wazuh deployment is deployable and Validated through SSM.**
**Prerequisites and dependencies.** Phase 0 repository foundation and authorized access
to the existing accounts. The runtime depends on the private golden AMI, persistent Lab
identity, and Security artifacts. [Handoff and evidence](CURRENT_STATE.md)

### Foundation (Implemented)

| Item | Status | Evidence |
| --- | --- | --- |
| Private VPC + single private subnet + private route table | Implemented | [networking.tf](../terraform/wazuh-project/networking.tf) |
| No IGW / no NAT | Implemented | absence by design; [DECISIONS.md](DECISIONS.md) D-002 |
| S3 gateway endpoint | Implemented | [endpoints.tf](../terraform/wazuh-project/endpoints.tf) |
| Interface endpoints (`ssm`, `ssmmessages`, `ec2messages`, `ecr.api`, `ecr.dkr`) + endpoint SG | Implemented | [endpoints.tf](../terraform/wazuh-project/endpoints.tf) |
| EC2 IAM role / instance profile / SSM core / scoped cross-account ECR pull + S3 read — Lab-owned, persistent | Deployed and verified | [terraform/wazuh-runtime-identity/iam.tf](../terraform/wazuh-runtime-identity/iam.tf) (moved from `wazuh-project/roles.tf`, D-018); ARNs built from `var.security_account_id`, not owned resources |
| Private ECR repositories (3, immutable, scan-on-push) — Security-owned | Deployed and verified | [terraform/wazuh-artifacts/ecr.tf](../terraform/wazuh-artifacts/ecr.tf) (moved from `wazuh-project/`, D-016) |
| S3 artifact bucket (private, SSE-S3, TLS-deny) — Security-owned | Deployed and verified | [terraform/wazuh-artifacts/storage.tf](../terraform/wazuh-artifacts/storage.tf) (moved from `wazuh-project/`, D-016) |
| Packer base-AMI **definition** (Ubuntu 24.04 source, timestamped name) | Implemented | [wazuh-ami.pkr.hcl](../packer/wazuh-ami.pkr.hcl) |
| EC2 instance **definition** + templated user-data | Implemented | [ec2.tf](../terraform/wazuh-project/ec2.tf), [install-wazuh.sh.tftpl](../terraform/wazuh-project/scripts/install-wazuh.sh.tftpl) |

### Packer prerequisite phase — COMPLETE

| Item | Status | Evidence |
| --- | --- | --- |
| Correct base-AMI provisioning (Docker Engine, Compose plugin, AWS CLI v2, `vm.max_map_count`, SSM verify) | **Complete** | **B1** ([DECISIONS.md](DECISIONS.md) D-011) — proven by the successful build + smoke test (2026-09-07) |
| Persistent secure Packer build network (`terraform/packer-build/`: VPC/subnet/IGW/route/SG/SSM instance profile; fail-closed tag selectors; SSM interface; IMDSv2) | **Complete (Validated)** | **PB-1 / [DECISIONS.md](DECISIONS.md) D-012** — implemented, locally validated, `terraform apply`-d, exercised by a successful build |
| Line-ending handling (`.gitattributes` for `*.sh` / `*.tftpl` / `*.tf` / `*.hcl`) | **Complete** | **PB-2** — committed `bcb9013`; no CRLF issues in the build |
| SSM-agent assumption (Canonical Ubuntu 24.04 ships `amazon-ssm-agent`) | **Complete (Validated)** | **PB-3** — the successful build confirmed the agent is present, enabled, and active in the bake and in the AMI smoke test |
| Least-privilege Packer execution IAM (`cloud-secops-lab-packer-execution-role` + inline policy; `CloudGuardOperator` SSO trust; `assume_role`) | **Complete (Validated)** | **PB-4 / [DECISIONS.md](DECISIONS.md) D-013** — applied; first build exposed one missing entry (`ssm:StartSession` on `AWS-StartPortForwardingSession`), corrected narrowly; a subsequent build ran end-to-end through the role |
| Validated base AMI produced by the Packer workflow | **Complete (Validated)** | built + independently smoke-tested via Session Manager (Docker 29.8.0, Compose v5.5.1, AWS CLI v2.36.40, `vm.max_map_count = 262144`, Docker enabled, `ubuntu` in `docker` group, ssm-agent enabled/active, `/var/log/cloudguard-ami-build.txt` present). Evidence AMI `ami-0b1bf8942dfc0daf1` (`us-east-2`) — historical evidence, not a config constant |

### Three-account migration — build path complete (D-014 / D-018)

| Item | Status | Blocker / note |
| --- | --- | --- |
| Apply `terraform/packer-build/` in **Security** (`security-admin`) | **Done (live verified)** | All 12 resources present in workspace `security`. |
| Build + validate a **new Security-owned** base AMI (`security`) | **Done** (operator-reported) | supersedes the Management-account `ami-0b1bf8942dfc0daf1` (now historical evidence only) |
| Share the golden AMI to **Lab** | **Done (live verified)** | `ami-0c65176e77736e736` is available to Lab with launch and snapshot permissions. |
| Confirm Lab can launch the shared AMI + SSM smoke test | **Done** (operator-reported) | manual check + smoke test from `lab-admin` |
| Retire the legacy Packer build infrastructure in **Management** | **Done (live verified)** | Twelve resources destroyed. The historical AMI and snapshot were retained. |
| Apply `terraform/wazuh-runtime-identity/` in **Lab** (`lab-admin`) | **Done (live verified)** | Five IAM resources verified. Role ARN and instance profile outputs recorded in [CURRENT_STATE.md](CURRENT_STATE.md). |
| Apply `terraform/wazuh-artifacts/` in **Security** (`security-admin`) with the Lab role ARN | **Done (live verified)** | Ten resources and the exact Lab cross-account grants verified. Step 8 published and verified the artifacts. |

> The original Security bake and Lab smoke test are operator-reported. The live
> infrastructure and image evidence are recorded in [CURRENT_STATE.md](CURRENT_STATE.md#migration-and-retirement-evidence).

### Runtime Wazuh deployment and validation

| Item | Status | Blocker / note |
| --- | --- | --- |
| Wazuh stack artifacts (Compose, offline generator, manager/indexer/dashboard config, **4.14.7**) | **Validated in Lab** | **B3**. Lab verified the downloaded bundle and generated certificates offline. |
| S3 artifact publishing workflow (to the Security artifact bucket) | **Validated** | **B3**. All 14 `wazuh/` keys and SHA-256 values verified in Security. |
| ECR image mirror/publish workflow (to the Security ECR repos, Wazuh **4.14.7**) | **Validated** | **B2**. All three immutable tags and `linux/amd64` manifest digests verified in Security. |
| Cross-account ECR/S3 policies for the Lab runtime | **Validated in Lab** | The runtime role synced and verified the S3 bundle and pulled all three pinned ECR images (D-018). |
| ~~EC2 hardening: dedicated security group~~ | **Done (D-019)** | [security.tf](../terraform/wazuh-project/security.tf) — zero ingress; egress scoped to the VPC endpoints only |
| ~~EC2 hardening: explicit root volume sizing~~ | **Done (D-019)** | Encrypted `gp3`, 50 GB reference size |
| ~~EC2 hardening: IMDSv2 enforcement~~ | **Done (D-019)** | `http_tokens = "required"`, hop limit 1 |
| ~~Useful Terraform outputs~~ | **Done (D-019)** | `instance_id`, `ssm_start_session_command`, `security_group_id` |
| Runtime deployment gate | **Passed** | B2/B3 and the exact saved plan were verified before the authorized apply. |
| Lab runtime deployment planning (migration step 9) | **Reviewed** | State-locked saved plan verified with 13 creates, 0 changes, and 0 destructions. [Saved plan evidence](CURRENT_STATE.md#december-3-runtime-planning-review) |
| Runtime `terraform apply` of `terraform/wazuh-project/` in **Lab** (`10.0.0.0/16` VPC + EC2 from the shared AMI) | **Applied** | 13 added, 0 changed, 0 destroyed. [Deployment evidence](CURRENT_STATE.md#december-3-lab-runtime-deployment) |
| Remove the superseded `ecr.tf` / `storage.tf` from `terraform/wazuh-project/` | **Done** | resources removed; the root now consumes Security-owned ECR/S3 via explicit variables instead of owning them. `stash@{0}` still exists and now targets a deleted file — do not pop/apply/drop it; see [CURRENT_STATE.md](CURRENT_STATE.md) |
| Lab first boot and service health | **Validated in Lab** | EC2 and SSM online. Cloud-init, ECR/S3, certificates, credentials, Manager processes, Indexer green, and Dashboard loopback TLS passed. |
| Working Wazuh dashboard via SSM port forwarding | **Validated in Lab** | Operator verified the SSM tunnel, administrator sign-in, and Overview. A separate probe verified authenticated Manager API connectivity from the Dashboard container. |
| Runtime-only teardown plan | **Reviewed** | Locked saved plan shows 0 additions, 0 changes, and 13 destructions. [Teardown plan evidence](CURRENT_STATE.md#december-3-lab-runtime-teardown-plan) |
| Full deploy → validate → destroy run of the runtime, recorded | **Validated in Lab** | 13 resources removed, runtime state empty, and persistent Lab and Security resources reverified. [Teardown results](CURRENT_STATE.md#december-3-lab-runtime-teardown-results) |

### Phase 1 exit criteria

**Done:** `terraform apply` of `terraform/packer-build/` in **Security** → `packer build`
(assumes the execution role) → a new **Security-owned** base AMI built and smoke-tested →
shared to **Lab** by launch permission and **smoke-tested there** (operator-reported —
[CURRENT_STATE.md](CURRENT_STATE.md#migration-and-retirement-evidence)). The original Management-account
run of this same sequence (`ami-0b1bf8942dfc0daf1`, 2026-09-07) is now superseded evidence.

**Also done (this and the prior revision, repository-only):** `terraform/wazuh-project/` no
longer owns the ECR repositories, the S3 artifact bucket, or the EC2 IAM role — it consumes
all three from the Security artifact root and the new persistent Lab identity root
(`terraform/wazuh-runtime-identity/`, D-018) via explicit variables; the cross-account grant
in `terraform/wazuh-artifacts/` is now unconditional (single apply, no re-apply); the runtime
bootstrap no longer derives the ECR registry from its own (Lab) account identity; the runtime
EC2 gained a dedicated SG, IMDSv2, an encrypted root volume, and real outputs (D-019). **No
Terraform/Packer was run for this part.**

**Verified in Lab:** The locked saved plan deployed 13 resources. Bootstrap, cross-account
artifacts, offline certificates, generated credentials, and service health passed through SSM.

**Exit criteria met:** The runtime teardown removed all 13 resources. Persistent Lab and
Security resources and the retained Management rollback artifacts were verified afterward.
[Current State](CURRENT_STATE.md#exact-next-logical-task)

---

## Phase 2A — Multi-Account Governance & Identity Engineering

**Objective.** Establish governed accounts, least-privilege access, and verifiable guardrails.

**Prerequisites and dependencies.**
- Completed Phase 0 and Phase 1 foundation and the approved six-account direction.
- 2A.1, 2A.2, 2A.4, 2A.5, and 2A.6 are complete, and the 2A.3 gate is met. The order below follows
  [D-023](DECISIONS.md#d-023--organization-ou-structure-and-workload-placement),
  [D-024](DECISIONS.md#d-024--centralized-root-access-and-iam-delegated-administration), and
  [D-025](DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a).
- Each remaining work item needs its own authorization.

| Work item | Deliverable |
| --- | --- |
| **2A.1 Read-only organizational discovery — Complete** | Verified caller and a sanitized inventory of accounts, root, OUs, policy types and attachments, delegated administration, trusted services, IAM Identity Center, cross-account roles, and gaps. Ran 2026-12-07 under `CloudGuardReadOnly`. [Summary](CURRENT_STATE.md#phase-2a1-read-only-discovery-december-7) |
| **2A.2 OU design and decisions — Complete** | OU structure, SCP inheritance, pilot target, and workload placement (D-023). Centralized root access and IAM delegation (D-024). Minimal organization trail (D-025). |
| **2A.3 IaC safety baseline — Gate met** | Backup verified, [D-026](DECISIONS.md#d-026--per-account-terraform-state-backends) backends live in Security, Lab, and Management, and CI required on `main` (2026-12-07, [record](CURRENT_STATE.md#d-026-state-backends-bootstrapped-2026-12-07)). New Phase 2A roots may now be applied, each with its own authorization. Follow-ups stay open; see the bullets below this table. |
| **2A.4 Minimal organization trail (D-025) — Complete (2026-12-08)** | Two roots on the new state backends: first [terraform/org-trail/log-bucket/](../terraform/org-trail/log-bucket/README.md) in Security, then [terraform/org-trail/trail/](../terraform/org-trail/trail/README.md) in Management. Applied by the operator from reviewed saved plans; the trail `cloudguard-org-trail` has been logging since 2026-12-08T03:39:53Z. Logging, delivery from all three accounts, member-account visibility, digest validation, and two deny tests are verified ([record](CURRENT_STATE.md#phase-2a4-organization-trail-applied-2026-12-0708), [procedure](RUNBOOK.md#phase-2a4--organization-trail)). The `validate-logs` re-run over all three accounts passed on 2026-12-09 ([record](CURRENT_STATE.md#2a4-and-2a5-follow-ups-recorded-2026-12-09)). Open follow-up, separately authorized: retire the stopped `app-logging` trail and its bucket, key, and log group (runbook step 6). |
| **2A.5 Organization structure (D-023, D-027) — Complete (2026-12-08)** | Created the Security, Sandbox, Workloads, NonProduction, and Production OUs. Moved Security to the Security OU and Lab to the Sandbox OU; Management stays at the root. Enabled the SCP policy type, with only `FullAWSAccess` attached. Applied by the operator from a reviewed saved plan with root [terraform/organization/structure/](../terraform/organization/structure/README.md) (Security and Lab imported), plus a reviewed CLI step for the policy type. [D-027](DECISIONS.md#d-027--organization-management-boundary) keeps `aws_organizations_organization` out of Terraform. Structure, attachments, access, D-024 and D-025 verified ([record](CURRENT_STATE.md#phase-2a5-organization-structure-applied-2026-12-0708), [procedure](RUNBOOK.md#phase-2a5--organization-structure), rollback in runbook step 7). The trail's `EnablePolicyType` event was confirmed on 2026-12-09 ([record](CURRENT_STATE.md#2a4-and-2a5-follow-ups-recorded-2026-12-09)); no follow-up is open. |
| **2A.6 Root access verification and break-glass (D-024, D-028) — Complete (2026-12-09)** | Lab and Security have no standing root credentials (audited through `assume-root` from Security, the IAM delegated administrator). [D-028](DECISIONS.md#d-028--organizationaccountaccessrole-trust-posture) is Accepted and applied: `OrganizationAccountAccessRole` in Lab and Security is trusted only by the Management SSO administrator and a reserved break-glass role, verified by read-back, allow, deny, regression, and trail evidence. The Management IAM user's inactive access key is deleted and an account password policy is set. Break-glass through the Management root user with MFA is tested. Run by the operator ([record](CURRENT_STATE.md#phase-2a6-root-access-and-break-glass-applied-2026-12-09), [procedure](RUNBOOK.md#phase-2a6--root-access-and-break-glass)), with the trail reader [scripts/trail_events.py](../scripts/trail_events.py). Still open, an operator decision: a second MFA device for the Management root user. |
| **2A.7 Baseline SCP pilot — Design accepted (2026-12-16)** | Reviewed deny-style baseline guardrails, piloted on the Sandbox OU (Lab). Record inheritance, exceptions, allow and deny results, and the rollback procedure. Must be complete before 2A.8. [Design](designs/2A7-scp-baseline.md) and [D-029](DECISIONS.md#d-029--baseline-scps-2a7) (Accepted 2026-12-16, after the architect review): three deny-only SCPs (baseline, Region `us-east-2`, member root long-term credentials) on the Sandbox OU in a new Management root, `terraform/organization/scps/`. Account-settings protection is wave 2; security-services protection comes with 2B. Later attachments: baseline and root once at Workloads, Region per leaf OU. Next: the read-only operator checks, then the code PR. **The apply waits for the code PR.** Its migration precondition, the two Lab Phase 1 roots on S3, is met (2026-12-21). Nothing is applied. |
| 2A.8 Development, QA, and Production provisioning | Three member accounts with reviewed owners, created directly into their target OUs with the validated baseline guardrails already attached. `CreateAccount` gives each new account an `OrganizationAccountAccessRole` with an unconditioned trust, so **applying the [D-028](DECISIONS.md#d-028--organizationaccountaccessrole-trust-posture) trust is the first step after each account is created**, before any other baseline. |
| 2A.9 IAM Identity Center and account access design | Workforce access matrix, scoped permission sets and assignments, recovery access, and validated account separation. Decide whether permission sets need permissions boundaries. |
| 2A.10 RCP design and validation | Supported resource coverage, tested internal and external access outcomes, and rollback procedure. |
| 2A.11 IAM permissions boundaries | Boundaries for selected roles and positive and negative permission tests. |
| 2A.12 Delegated IAM administration | Scoped role creation, policy and trust management, Access Analyzer review, and escalation-prevention evidence. Starts from the existing IAM delegation to Security (D-024). |
| 2A.13 Cross-account deployment identities | Least-privilege STS trust and environment-specific role design, with allow and deny tests. Phase 5 adds the release workflow. |
| 2A.14 Cost controls | Cost allocation, Budget alerts, Cost Explorer views, scoped preventive controls, and positive and negative test results. The operator reads the billing baseline in the Billing console, because `CloudGuardReadOnly` can't read Cost Explorer. |
| 2A.15 Closeout | Approved design, policy and access test records, account inventory, and runbook or handoff updates. |

**2A.3 IaC safety baseline deliverables.** Status as of 2026-12-07. **The gate is met:** the
backup is verified, the backend design and live backends are in place, and CI is enforced.
- [x] A verified off-machine backup of the existing local Terraform state. Done by the
  operator: gpg AES-256, full decrypt verified. That 2026-12-06 backup can't be decrypted
  now: its passphrase wasn't retained. The 2026-12-17 backup is the baseline, verified on
  2026-12-21. Backups are kept in Security's state bucket under `manual-backups/`
  ([D-030](DECISIONS.md#d-030--encrypted-manual-state-backups-in-securitys-state-bucket)).
- [x] State management, recovery, and migration plan: ownership, backend choice, encryption,
  locking, scoped access, backups, a recovery drill plan, and a migration or rollback
  sequence. Written as
  [D-026](DECISIONS.md#d-026--per-account-terraform-state-backends), with the
  [bootstrap root](../terraform/bootstrap/state-backend/README.md).
- [x] Baseline CI that needs no AWS credentials, running on every change
  ([ci.yml](../.github/workflows/ci.yml)). All eight jobs are green on `main` and required
  by the "Protect Main" ruleset.
  - `terraform fmt -check` and `terraform validate`
  - tflint
  - a static IaC security scanner (checkov, soft-fail until the
    [baseline](designs/checkov-baseline.md) is accepted)
  - `packer validate`
  - shellcheck
  - the Python unit tests
  - secret scanning (gitleaks)
  - the account-ID guard
- [x] Designs in [2A3-iac-safety-baseline.md](designs/2A3-iac-safety-baseline.md). The code
  and account-setting changes are separate authorized tasks.
  - Provider account guards (`allowed_account_ids`) and `prevent_destroy` on persistent
    resources.
  - Tag conditions for the Packer execution role's EC2 and image or snapshot permissions.
  - Account settings:
    - Snapshot block-public-access set to `block-all-sharing` in all accounts. It blocks
      only public sharing, so the explicit Lab share keeps working.
    - The account-level S3 public access block. In Management, only after confirming no
      bucket is publicly served. The
      [2026-12-07 inventory](CURRENT_STATE.md#management-workload-inventory-2026-12-07)
      found none. Recheck immediately before applying.
    - EBS default encryption in Lab, Development, QA, and Production, but **not** in
      Security until a customer-managed KMS key design exists
      ([D-015](DECISIONS.md#d-015--golden-ami-owned-by-security-shared-to-lab-by-launch-permission)).
    - Image block-public-access is already `block-new-sharing` in all three existing
      accounts. Keep it, and apply it to new accounts.
- [x] The D-026 bootstrap apply in Security, Lab, and Management (operator, 2026-12-07),
  with self-migration, a no-change plan, and an allow and a deny check in each account.
  [Record](CURRENT_STATE.md#d-026-state-backends-bootstrapped-2026-12-07)

**2A.3 follow-ups.** Each is a separately authorized task. None of them blocks 2A.4.
- [x] Phase 1 state migration, one root at a time. **Complete (2026-12-21): all four Phase 1
  roots are on the D-026 S3 backends.** **Root 1, `wazuh-runtime-identity`
  (Lab): migrated and verified on 2026-12-17 (UTC)**
  ([record](CURRENT_STATE.md#phase-1-state-migration-root-1-migrated-and-verified-2026-12-17)).
  **Root 2, `wazuh-project` (Lab): migrated and verified on 2026-12-21 (UTC)**
  ([record](CURRENT_STATE.md#phase-1-state-migration-root-2-migrated-and-verified-2026-12-21)),
  after the architect moved it up the same day so that both Lab roots migrate first. Its
  state was empty, so the S3 key has no object yet. With both Lab roots on S3, the 2A.7
  apply's precondition "Lab Phase 1 roots migrated" is met. **Roots 3 `wazuh-artifacts` and
  4 `packer-build` (Security): migrated and verified on 2026-12-21 PT (2026-12-22 UTC)**, in
  one session after one backup, each with a no-change plan
  ([record](CURRENT_STATE.md#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)).
  Root 4 first promoted its `security` workspace state to the default workspace, and its
  plan ran there. Their PR #20 merges once its CI passes.
- [ ] The Phase 1 code changes: provider account guards, `prevent_destroy`, and the empty
  default security group for `packer-build`
  ([checkov triage](designs/checkov-baseline.md)). Done for `wazuh-runtime-identity`
  (2026-12-16). Done for `wazuh-project` (2026-12-21): the account guard only, because
  the disposable runtime gets no `prevent_destroy`. Its empty default security group (triage
  #17) is an open decision. Done for `wazuh-artifacts` and `packer-build` in the roots 3 and 4
  PR #20 (2026-12-21), merged as `0b0db4b` after their verified run: the account guard, and
  `prevent_destroy` on the ECR repositories and the artifact bucket, and on the build VPC,
  the subnet and the Packer execution role. `packer-build`'s empty default security group
  (triage #16) stays out of that PR, because it would change resources. It is an open
  decision, like #17.
- [ ] The Packer execution role tag conditions and their test build.
- [ ] The account settings in Management, Security, and Lab.
- [ ] The recovery drill on Lab `wazuh-project`, possible now that the root is on S3. The
  key has no object yet, so the drill writes the first version itself.
- [ ] Switch checkov to enforcing mode after the baseline is accepted.
- [x] The desktop decommission, done 2026-12-21 PT: a final backup verified and uploaded to
  `manual-backups/`, then the plaintext state removed from the desktop. Any workstation set
  up per [WORKSTATION_SETUP.md](WORKSTATION_SETUP.md) can run every task
  ([record](CURRENT_STATE.md#desktop-decommission-completed-2026-12-21)).

**Exit criteria.**
- Discovery inventory reviewed and the OU, root-access, and trail decisions recorded
  (D-023–D-025).
- 2A.3 gate: the state backup is verified, the backend and recovery plan is reviewed, and
  baseline CI runs on the repository before any new 2A root is applied. **Met 2026-12-07.**
- Organization trail recording before the first OU or policy-type change. **Met 2026-12-08.**
- OUs created, Security and Lab placed, and the SCP policy type enabled with
  `FullAWSAccess` retained. **Met 2026-12-08.**
- Member-account root credential state verified, the `OrganizationAccountAccessRole`
  posture decided, and the break-glass procedure tested.
- Baseline SCPs validated in the Sandbox OU pilot before Development, QA, and Production
  are created directly in their target OUs.
- All six accounts and their approved placement verified. The Management-hosted workload
  is recorded as an exception until its Phase 5 migration.
- A passing allow case and deny case recorded for each guardrail class and for cross-account
  role access.
- Existing Phase 1 cross-account access confirmed to still work.
- Restricted delegation and recovery access demonstrated in a pilot.
- Cost views, alert routing, and approved exceptions reviewed before closeout.

[Authorization validation matrix](ARCHITECTURE.md#23-governance-and-identity-controls)

## Phase 2B — AWS Security Sources & Centralized Telemetry

**Objective.** Establish continuous AWS-native telemetry, authoritative findings, and persistent
log ownership. **Prerequisites and dependencies.** Phase 2A account and access baseline.
Approve enrollment, regional scope, delegated administration, retention, and cost envelope.

**Deliverables.** CloudTrail delivery to encrypted centralized S3, GuardDuty findings
in Security Hub, selected Config recording/rules and CloudWatch signals, restrictive log
access, and S3 lifecycle policies. Define WAF and CloudFront log intake for validation
with Phase 5 websites. Establish collection volume and cost monitoring.

**Exit criteria.** For the approved accounts and regions, trace a test API event to its
central log and a test GuardDuty finding to Security Hub. Verify selected Config and
CloudWatch signals, encrypted storage and retention, and one successful authorized log
read and one denied unapproved read. Record a measured ingestion baseline.

## Phase 3 — Hybrid Security Data Integration

**Objective.** Support on-demand investigation across AWS-native telemetry and Wazuh.
**Prerequisites and dependencies.** Phase 2B sources, authorized representative samples,
and the validated Phase 1 Lab runtime. Restore the runtime only for authorized tests.

**Deliverables.** Review the existing EventBridge → Firehose → S3 → SQS → Wazuh design
against Security Lake, including OCSF mapping, source coverage, latency, subscriber and
Wazuh compatibility, replay, and cost. Record the selected approach in a decision.
Implement the approved delivery path and scoped Athena workgroup access.

**Exit criteria.** Trace at least one representative AWS finding from Security Hub to
the approved analyst workflow, run an Athena investigation query with bounded scan cost,
and prove recovery or replay after a controlled delivery interruption. Record schema,
latency, cost and recovery measurements. Verify Security Hub remains authoritative.

## Phase 4 — Selective Automated Response

**Objective.** Respond to a small set of qualified findings with traceable action.
**Prerequisites and dependencies.** Phases 2B and 3 findings and integration validation.
Review action permissions, authorization, evidence, and recovery before use.

**Deliverables.** EventBridge rule that filters for qualified findings before Step Functions,
a workflow that checks authorization, scoped Lambda actions, SNS notifications, and audit records. Validate in Lab
or QA before any production use. Production remediation requires explicit authorization.

**Exit criteria.** Record one qualified action and one unmatched or unauthorized event
that takes no action. Verify the authorized action targets only the intended resource.
Test retry or duplicate handling and demonstrate recovery, notification, and audit
correlation from finding through outcome.

## Phase 5 — Lab & Production Workloads

**Objective.** Exercise the security platform with isolated Lab workloads and deliver the
initial low-traffic websites. **Prerequisites and dependencies.** Phase 2A access, Phase 2B
continuous telemetry, and Phase 3–4 analyst and response controls. Approve the workload
architecture and release gates before deployment.

**Deliverables.** Temporary Linux and Windows Lab hosts with Wazuh agents and controlled
signals. IaC and GitHub Actions pipelines using AWS OIDC and environment-specific
roles. Development → QA → Production releases with automated tests, security checks,
rollback, and up to two low-traffic websites comparable to Chillstepdudes. Migrate the
Chillstepdudes website from the Management account to Production and SprintOps to
Development (D-023). Then retire the Management-hosted workload exception and the
Management IAM user (D-024). Collect AWS WAF and CloudFront logs for production websites.

**Exit criteria.** Verify endpoint telemetry from both Lab hosts. Promote a reviewed
release through all three environments, prove a failed security check blocks promotion,
and demonstrate rollback and central edge log delivery. Verify that no workload remains in
the Management account. Verify independent Lab cleanup.

## Phase 6 — End-to-End Validation & Portfolio Completion

**Objective.** Prove the integrated platform and capture reproducible portfolio evidence.
**Prerequisites and dependencies.** Phase 5 workloads and Phase 2A–4 controls and
validation records. Agree on the evidence and recovery scenarios to exercise.

**Deliverables.** A versioned evidence record covering governance, deployment, telemetry,
investigation, response, recovery, spend, and cleanup. Publish the final architecture
and handoff within the repository.

**Exit criteria.** Reproduce and document one governance allow/deny pair, an end-to-end
detection and investigation, qualified and no-action response outcomes, a release
rollback, and Lab teardown with persistent resources intact. Compare measured costs and
telemetry volumes with the provisional estimates and record resulting decisions.

## Phase 7 — Engineering Maturity

**Objective.** Improve reliability, maintainability, and cost efficiency where measured
results justify the work. **Prerequisites and dependencies.** Phase 6 evidence and a
reviewed improvement goal and cost.

**Deliverables.** Expansions beyond the 2A baseline only:
- policy as code
- drift detection
- recurring recovery drills
- deeper CI/CD pipelines
- artifact versioning or pruning after a retention decision
- improvements driven by operational evidence

Baseline CI checks and state backup, backend, and recovery are Phase 2A.3 work, not part of
this optional phase. Public Wazuh, Wazuh HA, and full malware or vulnerability-management
pipelines remain deferred.

**Exit criteria.** For each selected improvement, record baseline and target, verify
the new behavior against that target, and update the operating instructions and evidence.
