# CloudGuard — Roadmap

> **Status labels** (evidence-based — do not upgrade a status without the evidence it names):
>
> | Label | Meaning |
> | --- | --- |
> | **Implemented** | Code exists and the implementation for that item is materially present in the repo. Says nothing about whether it has been run. |
> | **Partial** | Some code/scaffolding exists but the capability is incomplete. |
> | **Validated** | Successfully exercised end-to-end through the documented workflow ([RUNBOOK.md](RUNBOOK.md)), with the run recorded. |
> | **Planned** | Accepted direction, not started. |
> | **Deferred** | Intentionally excluded from the current scope. |
>
> "Code exists but has never been deployed" is **Implemented** or **Partial**, never
> **Validated**. Phase exit criteria require **Validated**.

**Phase 1 — Private Wazuh Platform is complete.** The Packer prerequisites and
build-path migration are complete. The Management Packer stack was retired on November 22,
2026. The Security build and artifact stacks, Lab AMI share, and persistent Lab EC2
identity were verified live. B2 and B3 were published and verified on November 30, 2026.
The disposable Lab runtime was deployed, validated, and torn down on December 3, 2026.
Post-teardown checks verified Lab and Security persistent resources and Management rollback artifacts.

| Phase | Title | Status |
| --- | --- | --- |
| 0 | Repository / Project Foundation | Complete (merged) |
| 1 | Private Wazuh Platform | **Complete.** Deploy, validate, and teardown passed. Pull request review remains. |
| 2 | AWS Security Sources | Planned |
| 3 | AWS Findings → Wazuh Integration | Planned |
| 4 | Selective Automated Response | Planned |
| 5 | Lab Workloads / Agents | Planned |
| 6 | End-to-End Validation / Portfolio Completion | Planned |

---

## Phase 0 — Repository / Project Foundation

Goal: the repository is self-describing — a new contributor can orient and resume work from
version control alone.

**Core deliverable — merged to `main`:**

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

Engineering-hygiene items below are **backlog**, not Phase 0 blockers — see [Backlog](#backlog).

---

## Phase 1 — Private Wazuh Platform *(complete)*

Goal: **the private single-node Wazuh deployment is deployable and Validated through SSM.**
Nothing in Phase 2+ starts until this is done. Canonical blocker/gap detail:
[CURRENT_STATE.md](CURRENT_STATE.md).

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

## Phase 2 — AWS Security Sources

Goal: enable AWS-native detection and authoritative findings from code.

| Item | Status |
| --- | --- |
| CloudTrail (org/account trail to encrypted central bucket) | Planned |
| GuardDuty enabled | Planned |
| Security Hub enabled (authoritative aggregator) | Planned |
| Selected AWS Config (targeted rules only — not a conformance pack) | Planned |
| Appropriate logging / retention / encryption | Planned |
| Central security/logging storage layout + prefixes | Planned |

Non-goal for Phase 2: full compliance program; full Config coverage.

---

## Phase 3 — AWS Findings → Wazuh Integration

Goal: `Security Hub → EventBridge → Firehose → S3 → SQS → Wazuh`.

| Item | Status |
| --- | --- |
| EventBridge rule on Security Hub findings | Planned |
| Firehose delivery stream | Planned |
| S3 findings bucket (encrypted, lifecycle) | Planned |
| SQS queue (+ DLQ) | Planned |
| Wazuh-side ingestion of the queued findings | Planned |
| Validation: a real finding appears in Wazuh for analyst investigation | Planned |

Constraint: Wazuh presents findings for analysts; Security Hub stays authoritative
([DECISIONS.md](DECISIONS.md) D-003).

---

## Phase 4 — Selective Automated Response

Goal: `Security Hub/EventBridge → qualification/filter → Step Functions → controlled response`.

| Item | Status |
| --- | --- |
| EventBridge rule(s) for response triggers | Planned |
| Finding qualification / filter (small set of actionable types) | Planned |
| Step Functions workflow | Planned |
| Lambda remediation action(s) | Planned |
| SNS notification / approval path | Planned |
| Audit trail of automated actions | Planned |
| Validation: qualified finding remediated; non-qualified finding takes no automated action | Planned |

Constraint: response is selective, never universal ([DECISIONS.md](DECISIONS.md) D-004).

---

## Phase 5 — Lab Workloads / Agents

Goal: a disposable lab account (or, interim, lab resources) that generates telemetry.

| Item | Status |
| --- | --- |
| Windows test host | Planned |
| Linux test host | Planned |
| Wazuh agents enrolled to the manager | Planned |
| Test scenarios that generate endpoint telemetry and AWS findings | Planned |

---

## Phase 6 — End-to-End Validation / Portfolio Completion

Goal: prove the whole thing and capture portfolio evidence.

| Item | Status |
| --- | --- |
| Detection scenarios (documented + evidenced) | Planned |
| Investigation scenarios (CloudTrail + Wazuh) | Planned |
| Automated-response scenarios (selective) | Planned |
| Cost validation against the cost philosophy | Planned |
| Screenshots / evidence artifacts | Planned |
| Final architecture + portfolio documentation | Planned |

---

## Backlog

Engineering-hygiene work that is **not** a phase blocker. Pick up opportunistically; does not
gate Phase 0 completion or Phase 1 exit.

| Item | Notes |
| --- | --- |
| CI checks (`terraform fmt -check`, `validate`, `tflint`) | Low cost, high value; add when convenient — now **three** roots to cover |
| Contributor guide / PR checklist | Optional |
| Remote Terraform state backend + locking | Local state today; three roots and multiple accounts make this more attractive — revisit when the migration is done |
| S3 artifact bucket: versioning | The TLS-deny policy is now in `terraform/wazuh-artifacts/` (D-010); object versioning is still optional hardening |

---

## Deferred (not scheduled in any phase)

| Item | Reason |
| --- | --- |
| Public Wazuh dashboard (ALB + ACM + public DNS) | Not needed; SSM port forwarding suffices; avoids public exposure and recurring cost ([DECISIONS.md](DECISIONS.md) D-005) |
| Malware-analysis pipeline | Out of MVP scope ([PROJECT_CHARTER.md](PROJECT_CHARTER.md)); possible future expansion |
| Vulnerability-management pipeline | Out of MVP scope; possible future expansion |
| Multi-AZ / HA / multi-node Wazuh | Unnecessary complexity/cost for a temporary lab |

## Open (decision required, not yet Deferred or Planned)

| Item | Tracked in |
| --- | --- |
| Remote Terraform state backend (now 4 roots, 2 accounts) | [CURRENT_STATE.md](CURRENT_STATE.md) Open decision #2 |
| Artifact/image retention between lab sessions | [CURRENT_STATE.md](CURRENT_STATE.md) Open decision #3 |

**Resolved since the last revision:** multi-account transition → D-014 (was D-007);
separate artifact root/state → D-016; artifact-bucket encryption → D-010 (SSE-S3 + TLS,
CMK deferred); Wazuh version pin → 4.14.7 (D-009); circular Terraform dependency between
`wazuh-artifacts` and `wazuh-project` → D-018 (new persistent identity root, one-directional
apply order); EC2 hardening (SG, root volume, IMDSv2, outputs) → D-019.
