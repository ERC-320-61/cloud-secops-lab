# CloudGuard — Secure Cloud Platform Engineering

## Project Charter

> Revision: 2026-12-06 — six-account scope amendment, recorded in [DECISIONS.md](DECISIONS.md) D-020, D-021 and D-022. This is the long-lived definition of the project, not a deployment-status document. See [CURRENT_STATE.md](CURRENT_STATE.md) for implementation status and [DECISIONS.md](DECISIONS.md) for accepted architecture decisions. The six-account expansion and inclusion of RCPs are approved directions; implementation details remain subject to design review. This amendment does not reopen completed Phase 1 work.

## 1. Purpose

CloudGuard is a reusable, security-first, multi-account AWS cloud platform that demonstrates how cloud infrastructure is governed, provisioned, secured, monitored, operated, and improved throughout the software development lifecycle.

It serves two complementary purposes: a practical engineering portfolio and a reusable foundation for real websites, applications, and future customer-facing products. It maintains an isolated security research lab while enabling continuous protection of production workloads using cost-conscious AWS-native services.

## 2. Problem statement

Small-scale cloud projects often begin as manually configured, isolated deployments. As applications and environments multiply, inconsistent access controls, limited visibility, duplicated infrastructure, untested changes, uncontrolled costs, and weak separation between experimentation and production become significant operational risks.

A dedicated security lab alone cannot solve these problems for live workloads. Conversely, a permanently running enterprise-style security stack may be unnecessarily expensive for a small organization.

CloudGuard addresses these gaps with a governed AWS organization, repeatable Infrastructure as Code, explicit environment boundaries, centralized security telemetry, on-demand investigation, controlled automation, and a clear separation between persistent production foundations and disposable test infrastructure.

## 3. Objectives

| Domain | Objective |
| --- | --- |
| Cloud architecture | Design a multi-account landing zone with explicit ownership, environment isolation, and documented trade-offs. |
| Cloud governance | Manage AWS Organizations, OUs, SCPs, RCPs, and account baselines through reviewed, repeatable processes. |
| Identity engineering | Implement least-privilege IAM, Identity Center permission sets, permissions boundaries, resource and trust policies, delegated administration, and temporary cross-account credentials. |
| Infrastructure engineering | Provision reproducible resources using Terraform, Packer, container images, and secure artifact delivery. |
| DevSecOps | Establish controlled Development → QA → Production release workflows with automated checks, environment-specific identities, approval gates, and rollback procedures. |
| Cloud security | Continuously monitor production workloads using selected AWS-native security services. |
| Security data engineering | Centralize security telemetry; evaluate normalized data ingestion, retention, cross-account data access, and on-demand analytics. |
| Security operations | Use Wazuh for isolated endpoint telemetry, detection engineering, and investigation; retain AWS Security Hub as the authoritative AWS-native findings source. |
| Security automation | Build selective, auditable response workflows with narrowly scoped permissions and safe failure behavior. |
| FinOps and operations | Measure costs, constrain unnecessary resource provisioning, track spend by environment, and document operating and recovery procedures. |

## 4. Target account model

D-020 records the six-account model and supersedes the original Management / Security / Lab model (D-014) as the target. D-014 remains the Phase 1 historical record. Account names below are logical responsibilities, not evidence of provisioning. The OU design and account placement still require read-only discovery and a separate reviewed decision before implementation.

| Account | Responsibility | Status at scope amendment |
| --- | --- | --- |
| Management | Organizations, OU management, billing, governance, and IAM Identity Center administration. No ordinary workloads. | Existing |
| Security | Centralized AWS security administration, security telemetry and analytics, approved response automation, and persistent Phase 1 build/artifact infrastructure. | Existing |
| Lab | Isolated research, disposable Wazuh runtime, Windows/Linux test endpoints, controlled attack simulations, and experimental infrastructure. | Existing |
| Development | Application and infrastructure development, integration, and development-stage deployments. | Approved direction; not provisioned |
| QA | Functional, integration, security, and release validation in a controlled pre-production environment. | Approved direction; not provisioned |
| Production | Live websites and future customer-facing applications. Initially no more than two small websites. | Approved direction; not provisioned |

### Candidate OU hierarchy

```text
Organization root
├── Management account
├── Security OU
│   └── Security account
├── Sandbox OU
│   └── Lab account
└── Workloads OU
    ├── NonProduction OU
    │   ├── Development account
    │   └── QA account
    └── Production OU
        └── Production account
```

The exact OU names, nesting, account placement and policy attachments require read-only discovery and review. Discovery ran on 2026-12-07. [D-023](DECISIONS.md#d-023--organization-ou-structure-and-workload-placement) accepts this hierarchy, with the Management account at the root. Lab is independent of the application release path. Production data, credentials and deployment permissions must not be exposed to Lab. QA uses synthetic or approved sanitized data by default.

## 5. Governance and identity principles

- Use AWS Organizations and OUs to establish consistent guardrails according to each environment's purpose.
- Practice SCPs as organizational ceilings on member-account principal permissions and RCPs as organizational resource-side guardrails for supported resources and services. Neither grants access. Validate coverage and exceptions before relying on either control.
- Use IAM permissions boundaries to limit delegated identity-based permissions; protect boundary policy changes and role creation paths against bypass. Evaluate resource policies, trust policies, session policies and explicit denies as part of authorization design.
- Use IAM Identity Center and temporary credentials for human access; use narrowly scoped workload and deployment roles, including federation/OIDC where suitable, for automation. Use a dedicated read-only permission set for discovery and audit work, so read-only access is enforced by AWS rather than by instructions.
- Protect central security logging, IAM administration, and production change paths without breaking authorized service operations or existing Phase 1 cross-account access.
- Manage member-account root users deliberately: remove standing root credentials where AWS Organizations centralized root access supports it, and keep a documented, tested break-glass path with MFA and alerting on use.
- Maintain a tested emergency-access and rollback procedure. Introduce guardrails in isolated test scope first; verify both expected allows and denies before broad attachment. Avoid assuming management-account principals or service-linked roles are constrained by SCPs/RCPs.
- Place new accounts directly into their target OUs with baseline guardrails already validated, rather than adding guardrails after accounts exist.
- Treat account creation, OU moves, policy attachments, identity changes, and organization-wide service enrollment as reviewed changes, not disposable lab actions.

## 6. Security and data architecture

The target is a hybrid architecture with distinct production and research responsibilities (D-022).

### AWS-native security plane (persistent or usage-based)

- CloudTrail: authoritative AWS API activity records and central audit logging.
- GuardDuty: threat detection; Security Hub: authoritative AWS-native findings and centralized posture visibility.
- Selected AWS Config and CloudWatch coverage: configuration and operational signals, not a comprehensive compliance program.
- CloudFront and WAF: appropriate edge protection and website logging, with private origins where applicable.
- Central S3 storage: encrypted, access-controlled logs with deliberate retention and lifecycle policies.
- Evaluate Amazon Security Lake, OCSF, Parquet, Glue, Lake Formation, and Athena as a managed security data and on-demand investigation layer. Validate supported sources, regional requirements, access paths, cost, and data format compatibility before selection.
- Evaluate the existing EventBridge → Firehose → S3 → SQS → Wazuh ingestion design against a Security Lake subscriber integration. Preserve the accepted design until an alternative is reviewed and recorded; avoid unnecessary duplicate ingestion.
- Selective response through EventBridge, Step Functions, Lambda, and SNS. Default to lab validation and production alert-only behavior until explicit authorization, safeguards, approvals, rollback, and audit evidence are in place.

### Wazuh and research plane (disposable by default)

Retain the Phase 1 private Wazuh deployment in Lab, including its existing Security-owned Packer golden AMI, ECR/S3 artifacts, persistent Lab runtime identity and private SSM access. Wazuh supports endpoint security, detection research and analyst investigations. Production monitoring must not depend on the availability of the Lab Wazuh runtime. Any production telemetry integration into a research environment requires a separate approved data-access design; synthetic or sanitized data is preferred for experiments.

A separately deployed OpenSearch cluster is not a baseline requirement. Consider it only if Athena and Wazuh cannot meet a documented use case, and verify feature availability, network requirements and standing costs first.

## 7. Workload delivery and production operations

The initial workload scope is up to two small websites, with static S3/CloudFront hosting considered where appropriate. More complex SaaS products, APIs, databases, and client services are future extensions, not MVP requirements.

```text
Development → QA → approved release → Production
```

Use distinct deployment identities, infrastructure state, configuration and secrets per environment. Promote reviewed, versioned artifacts where practical rather than rebuilding unreviewed releases for production. Validate changes in QA and maintain production rollback procedures. Use HTTPS, minimal public exposure, least privilege, and appropriate logging and alerting. Production remains operational independently of Lab experiments and teardown.

## 8. Design principles and infrastructure lifecycle

| Principle | Application |
| --- | --- |
| Security by design | Private administrative access through SSM where applicable; no public admin surfaces. Public website endpoints are deliberate exceptions for customer access, not administration. |
| Least reasonable footprint | Avoid unnecessary services and abstractions; prefer managed or serverless services when justified by cost, security and operational requirements. |
| Infrastructure as Code | Maintain account- and lifecycle-aware Terraform roots; review changes and keep state, secrets and sensitive evidence out of source control. Supply account IDs and environment-specific identifiers at run time rather than writing them into this public repository. Run baseline automated checks that need no AWS credentials (formatting, validation, static security scanning, secret scanning) on every change before governance or account code is introduced. Establish remote state, locking and recovery before new organization-wide roots are applied. |
| Persistent foundation | Retain organization governance, identities, required security telemetry, production resources, build artifacts and state. Protect against accidental deletion. |
| Disposable research | Deploy, test, validate, document and destroy temporary Lab infrastructure; Development and QA resources may also be temporary when appropriate. |
| Production continuity | Deploy, monitor, maintain, update and recover live workloads; never include production or shared governance in routine Lab teardown. |
| Auditability | Record accepted decisions, change approvals, test results, deployment evidence and recovery procedures in the appropriate project record. |
| Reproducibility | A new contributor can resume work from version control and approved operational records. Preserve Phase 1 deployment and teardown evidence. |

Lifecycle ownership follows D-021: persistent governance, identity, shared security services, retained logs, production monitoring and production workloads; temporary Wazuh runtime, Lab experiments, and Development and QA environments where practical.

## 9. Cost philosophy

Keep CloudGuard affordable while maintaining necessary production security. Separate persistent, usage-based and disposable costs. Maintain cost allocation by account and workload, budget alerts, anomaly monitoring where appropriate, and documented retention. Measure actual charges before enabling additional telemetry sources or regions.

The existing no-NAT-Gateway design remains in force for the Phase 1 Lab runtime; any exceptions elsewhere require a justified design decision. Avoid unnecessary always-on search clusters, duplicate logs, excessive data-event collection and unattended interface endpoints. Budget alerts are not spending caps. A combined $60/month planning target and separate $50 security alert were discussed previously; treat these as provisional, not approved limits or a forecast. Confirm production traffic, service scope and actual costs before setting the operating budget.

## 10. Proposed roadmap and MVP acceptance criteria

The following sequencing reflects the approved expansion of scope. Detailed work packages live in ROADMAP.md and accepted architecture choices in DECISIONS.md.

| Phase | Deliverable and acceptance criteria |
| --- | --- |
| 0 — Repository foundation | Complete. Repository and documentation support repeatable development handoffs. |
| 1 — Private Wazuh platform | Complete. Preserve the validated private deploy → validate → destroy lifecycle and persistent artifacts/identity. |
| 2A — Multi-account governance and identity | Inventory the current organization under a read-only permission set; design OUs; establish state management, recovery and baseline CI before new governance roots are applied; secure member-account root access and break-glass; validate baseline guardrails before creating Development, QA and Production directly into their OUs; validate Identity Center, SCP, RCP, IAM boundary, delegated administration and cross-account access controls; verify existing Phase 1 access still works. |
| 2B — AWS security sources and centralized telemetry | Deploy selected native monitoring and audit sources from code, establish delegated administration and central storage, validate production monitoring independent of Wazuh, evaluate Security Lake and cost implications. |
| 3 — Hybrid security data integration | Compare ingestion designs, select and validate an approved Wazuh integration and on-demand AWS investigation path; verify access, retention, latency and reliability. |
| 4 — Selective automated response | Validate at least one qualified response in Lab, negative cases, audit evidence, safe failure and rollback; production automation requires separate approval. |
| 5 — Lab and application workloads | Enroll Windows/Linux test agents; establish Development → QA → Production promotion; validate a representative website deployment and production security telemetry. A second website is optional within the initial scope. |
| 6 — End-to-end validation and portfolio completion | Demonstrate governance allow/deny tests, deployment and rollback, detection, investigation, selective response, cost reporting, and isolated lab teardown; prove production and persistent resources are unaffected. |
| Optional 7 — Engineering maturity | Expand CI/CD, policy as code, recovery exercises, drift detection and platform improvements beyond the MVP. Foundational security and state safeguards, including baseline CI checks and state recovery, are not deferred to this optional phase. |

The MVP is complete only when the applicable acceptance criteria are evidenced. Account existence, code presence or architecture diagrams alone do not establish successful validation.

## 11. Non-goals and deferred scope

- Not a commercial managed security service, 24/7 staffed SOC, or claim of enterprise compliance certification.
- Not a full compliance program, malware-analysis pipeline or vulnerability-management platform.
- Not a replacement for AWS-native authoritative findings with Wazuh.
- No public Wazuh dashboard, multi-AZ/high-availability Wazuh cluster, or permanently running Lab runtime in the MVP.
- No unnecessary duplicate SIEM or data pipeline, dedicated OpenSearch deployment, Kubernetes/EKS, or Control Tower implementation unless separately justified.
- No requirement to develop complex SaaS, host sensitive client data, or automatically remediate production without a reviewed design.

## 12. Success measures

CloudGuard succeeds when the operator can show, using reproducible code and recorded evidence, that the organization is governed, environments are isolated, approved application changes reach production safely, production activity is continuously monitored, security data is searchable on demand, controlled response works without unauthorized side effects, and temporary infrastructure can be removed without impacting production or shared services. Costs and residual risks are measured and documented.

## 13. Next action and documentation alignment

This amendment is recorded in D-020 (six-account target, superseding D-014 as the target model), D-021 (persistent and temporary lifecycle, superseding D-006 platform-wide) and D-022 (hybrid monitoring; integration path open). D-014 remains the Phase 1 historical record. D-015 through D-019 and the Phase 1 implementation remain in force unless a later reviewed change explicitly supersedes them.

Phase 2A.1 read-only organizational discovery ran on 2026-12-07 under the dedicated `CloudGuardReadOnly` permission set. It created no accounts, moved no OUs, attached no policies, changed no identities and enrolled no services. Phase 2A.2 recorded the OU structure and workload placement (D-023), centralized root access and IAM delegation (D-024), and a minimal organization CloudTrail trail (D-025). The exact next task is kept in CURRENT_STATE.md.

Before any new Phase 2A Terraform root is applied, the existing local state must have an off-machine backup, a reviewed state backend and recovery design must exist, and baseline CI checks must run on the repository.

README.md, CURRENT_STATE.md, ARCHITECTURE.md, ROADMAP.md, DECISIONS.md, AGENTS.md and RUNBOOK.md must stay consistent with this charter. Do not modify live AWS infrastructure as part of this charter amendment.
