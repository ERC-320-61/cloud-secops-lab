# CloudGuard (`cloud-secops-lab`)

A **reusable AWS cloud security operations lab** for detection engineering, investigation,
and selective automated response, built with Infrastructure as Code so an AWS environment
can be **deployed, tested, validated, documented, and destroyed** on demand.

The **repository is the permanent artifact**. Deployed AWS environments are **temporary and
cost-controlled** by design.

> [!info] **Status:** Phase 1 // Private Wazuh Platform // **IN PROGRESS**.
> > [!success] The Packer prerequisite phase is **complete**.
>
> - CloudGuard uses the **Management / Security / Lab** account model ([docs/DECISIONS.md](docs/DECISIONS.md) D-014).
> - The legacy Management Packer stack was retired (12 resources destroyed). Its historical AMI and snapshot were retained.
> - The persistent Security Packer stack is live, and Lab can see Security AMI `ami-0c65176e77736e736`.
> - The persistent Lab runtime identity is deployed and verified (5 resources).
> - The Security ECR/S3 artifact layer and Lab grants are deployed and verified (10 resources). The post-apply plan found no drift.
> > [!warning] Remaining Phase 1 work
> - The three Wazuh **4.14.7** images (B2) and 14 configuration objects (B3) were published and verified in Security on November 30, 2026.
> - The disposable **Lab** runtime is undeployed. Runtime plan review and deployment require separate authorization.
> ---
> See [docs/CURRENT_STATE.md](docs/CURRENT_STATE.md).

---

## What exists today vs. what is planned

| Layer | State | Notes |
| --- | --- | --- |
| Private VPC, single private subnet, private route table | **Defined, deployment pending** | Code for the disposable Lab runtime (`us-east-2`, `10.0.0.0/16`). Deployment awaits Lab authorization. |
| VPC endpoints: S3 gateway + `ssm`/`ssmmessages`/`ec2messages`/`ecr.api`/`ecr.dkr` | **Defined, deployment pending** | Endpoint security group allows 443 from the subnet only |
| 3 private immutable ECR repos (manager / indexer / dashboard) | **Published and verified** | Security owns the repositories (D-016). All three Wazuh `4.14.7` manifest digests match the reviewed B2 pins. |
| Private S3 artifact bucket (SSE-S3, block-public-access, TLS-deny policy) | **Published and verified** | Security owns the bucket (D-016). B3 verified all 14 configuration objects under `wazuh/`. |
| Lab EC2 IAM role and instance profile | **Applied and verified** | Persistent, Lab-owned (D-018). Includes the SSM attachment and scoped ECR and S3 policies. |
| Wazuh EC2 Terraform definition + templated user-data (Lab) | **Partial (hardened)** | Dedicated SG, IMDSv2, encrypted `gp3` root volume, real outputs all done (D-019); **runtime not applied**; consumes the shared Security AMI, the Lab identity, and Security ECR/S3 via explicit variables |
| Persistent Packer build network + least-privilege execution role (`terraform/packer-build/`) | **Applied in Security (live verified)** | VPC `10.10.0.0/24`, subnet, IGW, no-ingress SG, SSM builder profile, execution role (D-012/D-013). Code is account-agnostic; originally applied in Management |
| Packer base AMI (Ubuntu 24.04 + Docker/Compose/AWS CLI v2/`vm.max_map_count`/SSM) | **Available (live verified)** | Security owns `ami-0c65176e77736e736` in `us-east-2`. The bake and smoke test are operator-reported. |
| Golden AMI cross-account share to Lab | **Live verified** | Lab visibility, launch permission, and access to the backing snapshot are verified. The Lab launch and SSM smoke test are operator-reported. |
| Persistent ECR + S3 artifact layer + cross-account access (`terraform/wazuh-artifacts/`, Security) | **Applied and verified** | 3 private `IMMUTABLE` ECR repos + artifact bucket (block-public-access, SSE-S3, TLS-deny policy) — D-016; **plus** unconditional cross-account ECR/S3 policies granted to the Lab identity root's role, single apply (D-018) |
| End-to-end **runtime** Wazuh deploy validated via SSM (Lab) | **Pending** | The next step is a separately authorized runtime plan review and SSM validation after deployment. |
| Multi-account model (Management / Security / Lab) | **Accepted (D-014); build path live verified** | Accounts + SSO permission sets exist; Security owns the build stack, AMI, and deployed artifact destinations. Lab runtime is pending. |
| CloudTrail, Security Hub, GuardDuty, Config, CloudWatch | **Planned** | Not present |
| `Security Hub → EventBridge → Firehose → S3 → SQS → Wazuh` ingestion | **Planned** | Not present |
| `Security Hub/EventBridge → Step Functions → selective response` (Lambda/SNS) | **Planned** | Not present |
| Lab-account workloads + Wazuh agents + SprintOps Tracker | **Planned** | Not present |
| Public dashboard (ALB + ACM) | **Deferred** | SSM port forwarding is the intended access path |
| Malware-analysis / vulnerability-management pipelines | **Deferred** | Explicitly out of MVP scope |

Legend: **Current** = implementation proves it exists (not necessarily deployed) · **Partial**
= scaffolding exists but the capability is incomplete/unvalidated · **Validated** = exercised
end-to-end and recorded · **Planned** = accepted direction, not implemented · **Deferred** =
intentionally excluded from the current phase. The Packer build path (build network,
execution role, base AMI, Lab share) and persistent artifact infrastructure were verified
through live AWS reads. End-to-end Wazuh runtime validation remains pending.
See [docs/ROADMAP.md](docs/ROADMAP.md).

---

## Design principles

- **Private administrative access.** The Wazuh host is not publicly exposed for administration;
  AWS Systems Manager (Session Manager / port forwarding) is the access path.
- **No NAT Gateway for the current MVP.** Use VPC endpoints where practical — cheaper for a
  temporary lab.
- **Public Wazuh dashboard deferred.** ALB + ACM is not required for this phase.
- **AWS Security Hub stays authoritative** for AWS-native findings. Wazuh is the analyst /
  investigation surface, not the system of record for AWS findings.
- **Automated response is selective.** Not every finding triggers remediation.
- **Temporary environments.** `deploy → test → validate → document → destroy`.
- **Keep it reasonable.** The least infrastructure and code needed to be secure, clear,
  maintainable, and repeatable. Avoid unnecessary abstractions.

Decision records: [docs/DECISIONS.md](docs/DECISIONS.md).

---

## High-level architecture

```mermaid
flowchart LR

    subgraph Sec["Security account"]
        PB["Packer build network<br/>+ golden AMI (live)"]
        ART["Persistent ECR repos + S3 bucket (published and verified)"]
    end

    subgraph Lab["Lab account (Phase 1 — pending apply)"]
        RT["Private VPC + VPC endpoints<br/>Wazuh EC2 reached via SSM"]
    end

    subgraph Planned["Planned - Phases 2 to 5 (Security account)"]
        CT["CloudTrail"] --> LOG["Central logging / investigation"]
        GD["GuardDuty"] --> SH["Security Hub<br/>authoritative AWS findings"]
        SH --> ING["EventBridge / Firehose / S3 / SQS"]
        ING --> WZ["Wazuh analyst view"]
        SH --> RESP["Step Functions<br/>selective response"]
    end

    PB -. "AMI launch permission (D-015)" .-> RT
    ART -. "images + config (cross-account)" .-> RT
    Lab -. "foundation for" .-> Planned
```

Detailed diagrams (current + target): [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

---

## Current phase summary

**Phase 1 — Private Wazuh Platform.** Goal: make the single-node Wazuh deployment
successfully deployable and validate it through SSM **before** starting any AWS
detection/ingestion work.

**Done:** the Packer prerequisite phase — a secure, isolated, persistent Packer build
network; a least-privilege execution role; the fixed bake script; and a **validated base
AMI**. The repository restructure for the three-account model (D-014/D-015/D-016/D-017),
including making the Lab runtime consume Security-owned ECR/S3 instead of owning its own —
then a follow-up pass (D-018/D-019) that split the Lab EC2 IAM identity into its own
persistent root (fixing a circular Terraform dependency the first pass had introduced) and
hardened the runtime EC2 (dedicated SG, IMDSv2, encrypted root volume, real outputs).
The Security build stack and golden AMI share were verified after retiring the Management
build stack. The operator reported a successful Lab launch and SSM smoke test. The
Lab runtime identity and the Security artifact infrastructure and grants were deployed
and verified against Terraform state.

**Remaining Phase 1 work.** Review the [Lab runtime handoff](docs/CURRENT_STATE.md#exact-next-logical-task)
after separately authorizing the plan. Deploy the runtime, validate Wazuh through SSM,
and verify teardown after testing.

Canonical breakdown — remaining work, completion gaps, open decisions, and the exact next
task: **[docs/CURRENT_STATE.md](docs/CURRENT_STATE.md)** (kept current; not duplicated here).

---

## Documentation map

| Document | Purpose |
| --- | --- |
| [docs/PROJECT_CHARTER.md](docs/PROJECT_CHARTER.md) | Long-lived purpose, goals, principles, MVP definition, non-goals. |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Current vs. target architecture, with diagrams. |
| [docs/CURRENT_STATE.md](docs/CURRENT_STATE.md) | **Primary development-handoff document.** Phase status, blockers, next task. |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Phased plan (Phase 0–6) with status labels. |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Lightweight architecture decision log. |
| [docs/RUNBOOK.md](docs/RUNBOOK.md) | Operational skeleton for deploy/validate/destroy (steps marked *Not yet operational* where applicable). |

Before contributing, read [AGENTS.md](AGENTS.md) — it defines the documentation reading
order, the source-of-truth hierarchy, and the handoff requirements every change must follow.

---

## Repository layout

```text
README.md                     project entry point (this file)
AGENTS.md                     contributor guide — reading order, source-of-truth, handoff rules
CLAUDE.md                     tool-specific instruction file (defers to AGENTS.md)
docs/                         project record (charter, architecture, state, roadmap, decisions, runbook)
wazuh/                        Wazuh 4.14.7 single-node Compose inputs, image pins, and offline bootstrap helpers
scripts/                      local Wazuh artifact staging, publication, verification, and tests
packer/                       Ubuntu 24.04 Wazuh base AMI build — owned by the Security account (D-014)
  wazuh-ami.pkr.hcl                 source: build-network filters + assume_role + ami_users/snapshot_users (D-012/13/15)
  ami-sharing.pkr.hcl              required lab_account_id var (cross-account AMI share — D-015)
  build-identity.pkr.hcl           required packer_execution_role_arn var (from TF output)
  variables.pkr.hcl
  scripts/install-wazuh-base.sh    bake-time host provisioner (B1 done)
terraform/packer-build/       Terraform root - persistent Packer build network — SECURITY account (D-012/D-014)
  providers.tf variables.tf network.tf iam.tf packer-execution-role.tf outputs.tf   APPLIED (Security, live verified)
terraform/wazuh-runtime-identity/  Terraform root - persistent Lab EC2 IAM identity — LAB account (D-018)   APPLIED (live verified)
  providers.tf variables.tf iam.tf outputs.tf                                       apply BEFORE wazuh-artifacts
terraform/wazuh-artifacts/    Terraform root - persistent ECR + S3 artifact layer + cross-account policies — SECURITY account (D-016/D-018)   APPLIED (live verified)
  providers.tf variables.tf ecr.tf storage.tf outputs.tf                            apply AFTER wazuh-runtime-identity
terraform/wazuh-project/      Terraform root - disposable Wazuh runtime — LAB account (D-006/D-014/D-017/D-019)   NOT applied
  providers.tf variables.tf networking.tf endpoints.tf security.tf ec2.tf outputs.tf  apply LAST; owns no IAM/ECR/S3
  scripts/install-wazuh.sh.tftpl    EC2 user-data template — ECR registry passed in explicitly (D-017)
```

No longer present: `terraform/wazuh-project/roles.tf` — moved to
`terraform/wazuh-runtime-identity/iam.tf` (D-018), so this root creates no IAM role of its
own.

No longer present: `terraform/wazuh-project/ecr.tf` / `storage.tf` — removed (D-017); those
resources now live only in `terraform/wazuh-artifacts/`. `git stash@{0}` still references
the deleted `ecr.tf` — left untouched, will conflict if popped (expected).
