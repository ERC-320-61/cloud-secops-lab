# CloudGuard — Secure Cloud Platform Engineering

CloudGuard is a reusable, security-first, multi-account AWS cloud platform. It demonstrates
cloud engineering, security engineering, platform engineering, DevSecOps, and architecture
through work that can also support real websites, applications, and future customer-facing
products. The repository remains `cloud-secops-lab`.

**Phases 0 and 1 are complete. Phase 2A is under way.** Read-only organizational discovery
(2A.1) ran on December 7, 2026. The OU structure, root-access posture, and a minimal
organization CloudTrail trail are now decided (2A.2:
[D-023–D-025](docs/DECISIONS.md#d-023--organization-ou-structure-and-workload-placement)).
**The 2A.3 IaC safety baseline gate is met.** Per-account S3 state backends
([D-026](docs/DECISIONS.md#d-026--per-account-terraform-state-backends)) are live in Security,
Lab, and Management, and baseline CI is required on `main`. **The Phase 1 state migration is
complete:** all four Phase 1 roots are on S3, the Lab roots `wazuh-runtime-identity` since
2026-12-17 and `wazuh-project` since 2026-12-21 (UTC), and the Security roots
`wazuh-artifacts` and `packer-build` since 2026-12-21 PT (2026-12-22 UTC). The account
settings from the [guard and account-settings design](docs/designs/2A3-iac-safety-baseline.md)
and the other 2A.3 follow-ups remain separately authorized. **2A.4 is complete:** the minimal
organization CloudTrail trail has been logging to a Security log bucket since December 8,
2026, with delivery, digest validation, and deny tests verified. **2A.5 is complete:** since
December 8, 2026, Security sits in the Security OU and Lab in the Sandbox OU, Management stays
at the root, and the SCP policy type is enabled with only `FullAWSAccess` attached
([D-023](docs/DECISIONS.md#d-023--organization-ou-structure-and-workload-placement),
[D-027](docs/DECISIONS.md#d-027--organization-management-boundary)). **2A.6 is complete:** on
December 9, 2026 the member-account root credentials were audited (none standing), the
`OrganizationAccountAccessRole` trust was restricted
([D-028](docs/DECISIONS.md#d-028--organizationaccountaccessrole-trust-posture)), and break-glass
through the Management root user with MFA was tested.
The December 3, 2026 Lab run proved private Wazuh deployment, first boot, Dashboard sign-in
through SSM, authenticated Manager API connectivity, and runtime-only teardown. All 13
runtime resources were removed and the persistent resources were reverified.
[Phase 1 evidence and next task](docs/CURRENT_STATE.md)

## Current foundation and approved direction

| Layer | Current foundation | Approved direction |
| --- | --- | --- |
| Accounts | Management, Security, and Lab exist. Management stays at the organization root; Security is in the Security OU and Lab in the Sandbox OU. The Workloads OU, with NonProduction and Production under it, is empty. The Chillstepdudes website currently runs in Management as a recorded exception. | Add Development, QA, and Production into the D-023 OU structure: Security, Sandbox, and Workloads, with NonProduction and Production under Workloads. Move Chillstepdudes to Production and SprintOps to Development. |
| Governance and identity | IAM Identity Center access, scoped Phase 1 cross-account roles and grants, and centralized member-account root access delegated to Security (D-024). An organization CloudTrail trail logs management events to a Security log bucket (D-025). The D-023 OUs exist and the SCP policy type is enabled with only `FullAWSAccess`; no custom SCPs yet. | Organizations and OU administration, SCPs, RCPs, IAM boundaries, delegated administration, and environment-specific deployment roles. |
| Shared security infrastructure | Security owns the Packer build stack, shared AMI, three immutable ECR repositories, and S3 artifacts. The Wazuh 4.14.7 images and 14 bundle objects were verified. | Central security monitoring, logging, analytics, and selective response. |
| Wazuh | Persistent Lab IAM identity. The private single-node runtime was validated and removed. | On-demand endpoint security, detection engineering, investigation, and experiments. |
| AWS-native monitoring | Planned capabilities await implementation. | Continuous production monitoring with CloudTrail, GuardDuty, Security Hub, selected Config, CloudWatch, and centralized S3. Evaluate Security Lake and use Athena for on-demand analytics. |
| Workloads | Production and its release path await implementation. | Up to two small websites initially, with Development → QA → Production promotion, security validation, and rollback. |

Security Hub is authoritative for AWS-native findings. Wazuh administration uses SSM.
Governance, production, retained logs, and shared security services are persistent. Lab test
resources and the Wazuh runtime are disposable. Development and QA resources can be temporary
where practical. Lab teardown is limited to its runtime root.
[Architecture and lifecycle](docs/ARCHITECTURE.md)

```mermaid
flowchart LR
    M["Management · existing"] --> S["Security · existing"]
    M --> L["Lab · existing"]
    M -.-> D["Development · target"]
    M -.-> Q["QA · target"]
    M -.-> P["Production · target"]
    S -->|"Shared Wazuh AMI and artifacts"| L
    D -. "release" .-> Q
    Q -. "qualified release" .-> P
    P -. "planned security telemetry" .-> S
```

## Documentation map

| Document | Purpose |
| --- | --- |
| [AGENTS.md](AGENTS.md) | Required reading order, scope, and contributor guidance. |
| [Project charter](docs/PROJECT_CHARTER.md) | Canonical project definition: purpose, problem statement, objectives, target account model and candidate OUs, governance and identity principles, security and data architecture, workload delivery, design and lifecycle principles, cost philosophy, roadmap acceptance criteria, non-goals, and success measures. |
| [Current state](docs/CURRENT_STATE.md) | Implementation status, deployment evidence, open decisions, and the exact next task. |
| [Architecture](docs/ARCHITECTURE.md) | Current infrastructure, six-account target, proposed OU layout, and security data paths. |
| [Roadmap](docs/ROADMAP.md) | Phases 0–7, dependencies, deliverables, and measurable exit criteria. |
| [Decision log](docs/DECISIONS.md) | Current and historical architecture decisions. |
| [Workstation setup](docs/WORKSTATION_SETUP.md) | Set up any macOS arm64 or Ubuntu/WSL workstation to run every task, with an acceptance test and `scripts/check_workstation.sh`. No task needs a specific machine. |
| [Runbook](docs/RUNBOOK.md) | Validated Phase 1 procedures, Phase 2A discovery scope, and the Phase 2A.4 organization trail and Phase 2A.5 organization structure procedures. |
| [Designs](docs/designs/) | Detailed designs behind roadmap items: the [2A.3 IaC safety baseline](docs/designs/2A3-iac-safety-baseline.md) and the [checkov baseline triage](docs/designs/checkov-baseline.md). |

## Repository layout

```text
README.md                     project entry point (this file)
AGENTS.md                     contributor guide — reading order, source-of-truth, handoff rules
CLAUDE.md                     tool-specific instruction file (defers to AGENTS.md)
docs/                         project record (charter, architecture, state, roadmap, decisions, runbook)
  designs/                    detailed designs (2A.3 IaC safety baseline, checkov baseline)
.github/workflows/ci.yml      baseline CI — fmt/validate, tflint, checkov, packer, shellcheck, unit tests, gitleaks, account-ID guard
wazuh/                        Wazuh 4.14.7 single-node Compose inputs, image pins, and offline bootstrap helpers
scripts/                      local Wazuh artifact staging, publication, verification, and tests
  check_account_ids.sh        CI guard: no 12-digit account IDs in tracked files outside the allowlist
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
terraform/wazuh-project/      Terraform root - disposable Wazuh runtime — LAB account (D-006/D-014/D-017/D-019)   validated and torn down
  providers.tf variables.tf networking.tf endpoints.tf security.tf ec2.tf outputs.tf  apply LAST; owns no IAM/ECR/S3
  scripts/install-wazuh.sh.tftpl    EC2 user-data template — ECR registry passed in explicitly (D-017)
terraform/bootstrap/state-backend/  Terraform root - per-account S3 state bucket (D-026), applied once per account   APPLIED (Security, Lab, Management)
terraform/org-trail/log-bucket/     Terraform root - persistent organization trail log bucket — SECURITY account (D-025)   APPLIED (2026-12-07/08)
terraform/org-trail/trail/          Terraform root - persistent organization CloudTrail trail — MANAGEMENT account (D-025)   APPLIED (2026-12-08); applied AFTER log-bucket
terraform/organization/structure/   Terraform root - OUs + imported Security/Lab placement — MANAGEMENT account (D-023/D-027)   APPLIED (2026-12-08); applied AFTER the trail
```

No longer present: `terraform/wazuh-project/roles.tf` — moved to
`terraform/wazuh-runtime-identity/iam.tf` (D-018), so this root creates no IAM role of its
own.

No longer present: `terraform/wazuh-project/ecr.tf` / `storage.tf` — removed (D-017); those
resources now live only in `terraform/wazuh-artifacts/`.
