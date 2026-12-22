# CloudGuard — Architecture

> Distinguishes **Current** (implementation proves it exists), **Partial** (scaffolding exists,
> capability incomplete/unvalidated), **Planned** (accepted direction, not implemented), and
> **Deferred** (intentionally excluded from the current phase).
>
> Diagrams that show planned components label them explicitly. Do not read a planned box as
> existing infrastructure.

---

## 1. Current architecture (Phase 1 foundation)

**Scope:** region `us-east-2`, **four Terraform roots** —
[terraform/wazuh-project/](../terraform/wazuh-project/) (disposable Wazuh runtime, **Lab**
account), [terraform/wazuh-runtime-identity/](../terraform/wazuh-runtime-identity/)
(persistent Lab EC2 IAM identity, **Lab** account, [DECISIONS.md](DECISIONS.md) D-018),
[terraform/packer-build/](../terraform/packer-build/) (persistent Packer build network,
**Security** account, [DECISIONS.md](DECISIONS.md) D-012), and
[terraform/wazuh-artifacts/](../terraform/wazuh-artifacts/) (persistent ECR + S3 artifact
layer, **Security** account, [DECISIONS.md](DECISIONS.md) D-016) — plus one Packer build
([packer/](../packer/)).

**Phase 2A roots.** These are separate from the Phase 1 foundation above.

| Root | Account | Lifecycle | State |
| --- | --- | --- | --- |
| [terraform/bootstrap/state-backend/](../terraform/bootstrap/state-backend/README.md) | Each account, run once ([D-026](DECISIONS.md#d-026--per-account-terraform-state-backends)) | Persistent | Applied in Security, Lab, and Management |
| [terraform/org-trail/log-bucket/](../terraform/org-trail/log-bucket/README.md) | **Security** ([D-025](DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a)) | Persistent | Applied and verified (2026-12-07/08) |
| [terraform/org-trail/trail/](../terraform/org-trail/trail/README.md) | **Management** (D-025) | Persistent. Applied after the log bucket. | Applied and verified (2026-12-08) |
| [terraform/organization/structure/](../terraform/organization/structure/README.md) | **Management** ([D-023](DECISIONS.md#d-023--organization-ou-structure-and-workload-placement), [D-027](DECISIONS.md#d-027--organization-management-boundary)) | Persistent. Applied after the trail is recording. | Applied and verified (2026-12-08) |

All four keep their state in the owning account's D-026 state bucket.

> **Phase 1 account foundation (historical D-014).** The persistent Packer build stack is live in Security
> (state on Security's S3 backend, default workspace, since 2026-12-21; it was the local
> `security` workspace), and the private golden AMI `ami-0c65176e77736e736` is available
> to Lab in `us-east-2`. Management's legacy Packer stack was retired on November 22, 2026.
> The historical AMI and snapshot remain in Management. The persistent Lab IAM identity,
> Security artifact infrastructure, and Lab access policies are live verified. B2 and B3
> were published and verified in Security. The disposable Lab runtime was deployed from
> its reviewed saved plan, validated, and removed. [Lab teardown evidence](CURRENT_STATE.md#december-3-lab-runtime-teardown-results)
> See [RUNBOOK.md](RUNBOOK.md).

### 1.1 Component status

| Component | State | Evidence |
| --- | --- | --- |
| Existing AWS accounts | **Management, Security, and Lab** | Security owns build and artifacts. Lab owns the runtime and runtime identity. The Management build stack was retired. |
| Region `us-east-2` | **Current** | `var.aws_region` default in [variables.tf](../terraform/wazuh-project/variables.tf); Packer default in [variables.pkr.hcl](../packer/variables.pkr.hcl) |
| VPC `10.0.0.0/16` (DNS support + hostnames) | **Deployed and removed in Lab** | `aws_vpc.secops_lab_vpc` in [networking.tf](../terraform/wazuh-project/networking.tf) |
| One private subnet `10.0.1.0/24` (`us-east-2a`) | **Deployed and removed in Lab** | `aws_subnet.private_1` in [networking.tf](../terraform/wazuh-project/networking.tf) |
| Private route table + association | **Deployed and removed in Lab** | `aws_route_table.private_1_rt`, `aws_route_table_association.private_1` |
| Lab runtime Internet Gateway | **Excluded by design** | The disposable runtime has private endpoints. The separate Security build VPC uses an Internet Gateway. |
| No NAT Gateway | **Current (by design)** | no `aws_nat_gateway` anywhere — see [DECISIONS.md](DECISIONS.md) D-002 |
| S3 gateway VPC endpoint (on the private route table) | **Deployed and removed in Lab** | `aws_vpc_endpoint.s3_gateway` in [endpoints.tf](../terraform/wazuh-project/endpoints.tf) |
| Interface endpoints: `ssm`, `ssmmessages`, `ec2messages`, `ecr.api`, `ecr.dkr` | **Deployed and removed in Lab** | `aws_vpc_endpoint.interface_endpoints` (`for_each` over `local.interface_services`) |
| Endpoint security group (443 from `subnet_cidr` only) | **Deployed and removed in Lab** | `aws_security_group.vpc_endpoints` in [endpoints.tf](../terraform/wazuh-project/endpoints.tf) |
| EC2 IAM role + instance profile (persistent, **Lab** — D-018) | **Applied and verified** | `aws_iam_role.wazuh_ec2`, `aws_iam_instance_profile.wazuh_ec2` in [terraform/wazuh-runtime-identity/iam.tf](../terraform/wazuh-runtime-identity/iam.tf) — moved out of `wazuh-project/roles.tf` (removed, D-018) so it can be applied before `wazuh-artifacts` |
| `AmazonSSMManagedInstanceCore` attached | **Applied and verified** | `aws_iam_role_policy_attachment.wazuh_ssm` in [terraform/wazuh-runtime-identity/iam.tf](../terraform/wazuh-runtime-identity/iam.tf) |
| Scoped cross-account ECR pull policy (auth `*`; pull scoped to deterministic repo ARNs built from `var.security_account_id`) | **Applied and verified** | `aws_iam_role_policy.wazuh_ecr_pull` in [terraform/wazuh-runtime-identity/iam.tf](../terraform/wazuh-runtime-identity/iam.tf) (D-018) |
| Scoped cross-account S3 read policy (`wazuh/*` prefix of a deterministic bucket ARN) | **Applied and verified** | `aws_iam_role_policy.wazuh_s3_config_read` in [terraform/wazuh-runtime-identity/iam.tf](../terraform/wazuh-runtime-identity/iam.tf) (D-018) |
| 3 private ECR repos, `IMMUTABLE`, scan-on-push (persistent, Security, D-016) | **Published and verified** | [ECR resources](../terraform/wazuh-artifacts/ecr.tf). B2 verified all three pinned Wazuh `4.14.7` digests. |
| S3 artifact bucket (`...-artifacts-<account_id>`, block-public-access, SSE-S3, TLS-deny policy) (persistent, Security, D-016) | **Published and verified** | [S3 resources](../terraform/wazuh-artifacts/storage.tf). B3 verified the exact 14-object bundle under `wazuh/`. |
| Cross-account ECR repo policy + S3 bucket policy for the Lab runtime | **Applied and verified** | [terraform/wazuh-artifacts/ecr.tf](../terraform/wazuh-artifacts/ecr.tf) `aws_ecr_repository_policy.lab_pull` + [storage.tf](../terraform/wazuh-artifacts/storage.tf) Lab-read statements, both granted to `var.lab_runtime_role_arn` (**required**, no default — sourced from `terraform/wazuh-runtime-identity/`, applied first). D-018 — single apply, no re-apply |
| Wazuh EC2 instance (`c5a.xlarge`, private subnet, existing instance profile, templated user-data) | **Validated and removed in Lab** | [ec2.tf](../terraform/wazuh-project/ec2.tf) — no public IP, IMDSv2 required, encrypted `gp3` root volume, and dedicated security group with zero ingress. |
| Packer Ubuntu 24.04 base AMI | **Available in Security (live verified)** | `ami-0c65176e77736e736` in `us-east-2`. The bake and smoke test are operator-reported. |
| Golden AMI cross-account share to Lab | **Permissions and visibility verified** | Lab has launch permission and direct access to the unencrypted backing snapshot (D-015). The Lab launch and SSM smoke test are operator-reported. |
| EC2 user-data bootstrap | **Validated in Lab** | [Bootstrap](../terraform/wazuh-project/scripts/install-wazuh.sh.tftpl) verified the S3 bundle, pulled pinned images, generated certificates and credentials, and started Compose. [Lab evidence](CURRENT_STATE.md#december-3-lab-runtime-deployment) |
| Wazuh Compose and configuration artifact set | **Published and verified** | [Wazuh source tree](../wazuh/). Security hosts the 14 objects. The generator has networking disabled, and the dashboard binds to loopback for SSM. |
| Terraform outputs (runtime root) | **Captured from Lab state** | [Instance ID, SSM command, and security group ID](CURRENT_STATE.md#december-3-lab-runtime-deployment). |
| Remote state backend | **Migrated (all four Phase 1 roots)** | D-026 S3 backends are live in Security, Lab and Management (2026-12-07). Both Lab roots are on the Lab bucket: `terraform/wazuh-runtime-identity/` since 2026-12-17 (UTC), verified with a no-change plan, and `terraform/wazuh-project/` since 2026-12-21 (UTC), verified with the empty-state check (no state object yet). Both Security roots are on the Security bucket since 2026-12-21 PT (2026-12-22 UTC), each verified with a no-change plan: `terraform/wazuh-artifacts/`, and `terraform/packer-build/`, whose `security` workspace state was promoted to the default workspace. The retired Management `packer-build` state was archived, not migrated. [Record](CURRENT_STATE.md#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21) |
| Runtime lifecycle (`terraform/wazuh-project/`) | **Validated in Lab** | The two reviewed saved plans created and then removed the same 13 resources. Runtime state is empty, on the Lab S3 backend since 2026-12-21 (UTC). |

**Packer build network** ([terraform/packer-build/](../terraform/packer-build/), [DECISIONS.md](DECISIONS.md) D-012) — **applied in AWS; exercised by a successful `packer build`**:

| Component | State | Evidence |
| --- | --- | --- |
| Dedicated build VPC `10.10.0.0/24` (isolated from the runtime `10.0.0.0/16` — no peering / TGW / connectivity), DNS on | **Applied** | `aws_vpc.build` in [network.tf](../terraform/packer-build/network.tf) |
| One build subnet, `map_public_ip_on_launch = false` | **Applied** | `aws_subnet.build` |
| Internet Gateway + `0.0.0.0/0` route + association | **Applied** | `aws_internet_gateway.build`, `aws_route.build_default` |
| Builder security group — **no ingress**; egress TCP 80 + 443 only | **Applied** | `aws_security_group.build` |
| Builder IAM role + `AmazonSSMManagedInstanceCore` **only** + instance profile | **Applied** | [iam.tf](../terraform/packer-build/iam.tf) |
| Packer **execution role** + least-privilege inline policy (assumed from `CloudGuardOperator`) | **Applied** | [packer-execution-role.tf](../terraform/packer-build/packer-execution-role.tf), [DECISIONS.md](DECISIONS.md) D-013 |
| Deterministic resource-specific `Name` tags on the VPC / subnet / SG (`cloud-secops-lab-packer-build-{vpc,subnet,sg}`) | **Applied** | `locals` in [network.tf](../terraform/packer-build/network.tf) |
| Packer source wired to the build network via **fail-closed** `Project`+`Purpose`+`Name` filters (no `most_free`/`random`), `assume_role`, SSM interface, IMDSv2, explicit public IP | **Validated** | [packer/wazuh-ami.pkr.hcl](../packer/wazuh-ami.pkr.hcl) — a build selected the network, tunnelled over SSM (`AWS-StartPortForwardingSession`), baked, and produced a validated AMI |
| NAT Gateway in the build network | **Not present (by design)** | IGW only; egress is public, no hourly NAT charge |

### 1.2 Validated Phase 1 runtime and persistent dependencies

```mermaid
flowchart TB
    Analyst["Analyst workstation<br/>aws ssm start-session"]

    subgraph LABACC["Lab account - us-east-2"]
        SSM["AWS Systems Manager<br/>Session Manager / port forwarding<br/>(Current)"]
        IDENT["EC2 role + instance profile (live verified)<br/>terraform/wazuh-runtime-identity/ (D-018)<br/>PERSISTENT — applied before wazuh-artifacts"]

        subgraph VPC["Disposable VPC 10.0.0.0/16 (removed)"]
            RT["Private route table<br/>no IGW, no NAT"]
            S3E["S3 gateway endpoint"]
            IE["Interface endpoints<br/>ssm, ssmmessages, ec2messages<br/>ecr.api, ecr.dkr"]

            subgraph SUB["Private subnet 10.0.1.0/24"]
                EC2["Wazuh EC2 - c5a.xlarge (validated, removed)<br/>dedicated SG (zero ingress) + IMDSv2 + encrypted gp3 root vol<br/>uses IDENT's instance profile by name<br/>user-data: install-wazuh.sh.tftpl"]
            end
        end
    end

    subgraph SECACC["Security account - us-east-2 (D-016)"]
        ECR["ECR repos (4.14.7 published and verified)<br/>wazuh-manager / wazuh-indexer / wazuh-dashboard<br/>owner: Security"]
        S3B["S3 artifact bucket (14 objects verified)<br/>cloud-secops-lab-artifacts-#lt;SECURITY_ACCOUNT_ID#gt;<br/>owner: Security"]
    end

    Analyst --> SSM --> EC2
    IDENT -.->|"cross-account grant target (D-018, required var, single apply)"| ECR
    IDENT -.->|"cross-account grant target (D-018, required var, single apply)"| S3B
    EC2 -->|"pull images (cross-account)"| IE --> ECR
    EC2 -->|"sync wazuh/ config (cross-account)"| S3E --> S3B
    EC2 -. "base AMI (Validated, Security-owned) — see §1.4" .-> PACKER["Packer AMI build (Security account, separate build VPC)"]
```

> The diagram depicts the tested runtime configuration. The runtime VPC was removed
> after validation. The isolated Packer build VPC (§1.4) remains in Security.

### 1.3 Verified Phase 1 Wazuh prerequisites and hardening

The Phase 1 prerequisites and hardening below were exercised in the Lab lifecycle.
[Validation and teardown evidence](CURRENT_STATE.md#december-3-lab-runtime-teardown-results)

**Verified deployment prerequisites**

| ID | Prerequisite | Evidence |
| --- | --- | --- |
| B1 | Host prerequisites baked into the base AMI | [Packer provisioner](../packer/scripts/install-wazuh-base.sh). Build and smoke test passed. |
| B2 | Three Security ECR images published and verified | Lab first boot pulled all three reviewed manifests. |
| B3 | Fourteen Security S3 objects published and verified | Lab first boot verified all 14 objects and used the offline generator. |

**Completed hardening**

| Gap | Effect |
| --- | --- |
| ~~No validated AMI~~ | **DONE.** Security AMI `ami-0c65176e77736e736` and Lab visibility were live verified. The Lab launch and smoke test were operator-reported. `var.wazuh_ami_id` takes an explicit value. |
| ~~EC2 has no dedicated security group~~ | **DONE (D-019).** [security.tf](../terraform/wazuh-project/security.tf) — zero ingress; egress limited to the VPC interface endpoints (SG-to-SG) and the S3 gateway endpoint (prefix list). |
| ~~EC2 has no explicit `root_block_device`~~ | **DONE (D-019).** `gp3`, 50 GB (reference size, revisit under real indexer load), encrypted. |
| ~~EC2 has no `metadata_options`~~ | **DONE (D-019).** IMDSv2 required (`http_tokens = "required"`, hop limit 1). |
| ~~[outputs.tf](../terraform/wazuh-project/outputs.tf) mostly empty~~ | **DONE (D-019).** `instance_id`, `ssm_start_session_command`, `security_group_id`. |
| **New:** circular Terraform dependency between `wazuh-artifacts` and `wazuh-project` | **DONE (D-018).** Fixed by splitting the EC2 IAM role into a persistent `terraform/wazuh-runtime-identity/` root, applied before `wazuh-artifacts`. See §1.4-adjacent note and [DECISIONS.md](DECISIONS.md) D-018. |

Historical note: an earlier design used `t3.large` with an explicit ~50 GB EBS root volume.
Current Terraform uses `c5a.xlarge` with an explicit `gp3` root volume matching that ~50 GB
reference (D-019) — no longer left to the AMI default.

### 1.4 Packer build path (re-homed to Security — D-014, operator-reported)

The AMI is baked in a **persistent, isolated build network** ([DECISIONS.md](DECISIONS.md)
D-012) that is separate from the Wazuh runtime (no peering, no transit gateway, no
connectivity between the two VPCs) and outlives individual builds. Persistent =
control-plane only (no hourly cost). The builder itself is ephemeral and Packer-managed.
The path was first proven end-to-end in the **Management** account (2026-09-07); per the
operator it has since run again, unchanged, in the **Security** account: operator (`security`)
→ `assume_role` `cloud-secops-lab-packer-execution-role` → build network → SSM
port-forwarding tunnel → bake → AMI → builder + key-pair cleanup — then **shares the
resulting AMI to the Lab account** by launch permission (D-015), confirmed launchable and
SSM-smoke-tested there. The Security build stack, AMI, and Lab share were later verified
through AWS reads. See [CURRENT_STATE.md](CURRENT_STATE.md#migration-and-retirement-evidence).

```mermaid
flowchart TB
    OP["Operator (security → CloudGuardOperator via IAM Identity Center)<br/>packer build → sts:AssumeRole<br/>cloud-secops-lab-packer-execution-role"]

    subgraph SEC["Security account - us-east-2"]
        SSMSVC["AWS Systems Manager<br/>Session Manager (AWS-StartPortForwardingSession)"]

        subgraph BVPC["Build VPC 10.10.0.0/24 (PERSISTENT, isolated)"]
            IGW["Internet Gateway (no hourly cost)"]
            SG["Builder SG (PERSISTENT)<br/>ingress: NONE<br/>egress: TCP 80 + 443 only"]
            subgraph BSUB["Build subnet (PERSISTENT)<br/>map_public_ip_on_launch = false"]
                BLD["Temporary Packer builder (EPHEMERAL)<br/>Ubuntu 24.04 · IMDSv2 required<br/>explicit public IPv4 (egress only)<br/>instance profile: SSM core only"]
            end
        end

        AMI["golden base AMI (REUSABLE ARTIFACT)<br/>owned by Security · persists after the build"]
    end

    LAB["Lab account<br/>launches runtime from the shared AMI"]

    OP -->|"manage builder (SSH tunnelled over SSM)"| SSMSVC --> BLD
    BLD -->|"outbound only: Docker repo, AWS CLI v2, apt"| IGW
    BLD -.->|"Packer creates, bakes, then terminates"| AMI
    AMI -.->|"ami_users / snapshot_users (private Lab grants)"| LAB
```

Key points: no public inbound to the builder; management is SSM-only; the public IPv4 is a
deliberate, scoped opt-in for egress; no NAT Gateway. Packer finds the network by
deterministic `Project`+`Purpose`+`Name` tag filters and the instance profile by exact name
(no generated IDs in source); the filters **identify** the resources and the build is
**fail-closed** — an ambiguous match aborts rather than picking one. The AMI is shared to
exactly one named account (`var.lab_account_id`, required, no default) — never public, never
wildcard, no copy into Lab.

---

## 2. Approved target architecture

### 2.1 Six-account model

[D-020](DECISIONS.md#d-020--adopt-the-six-account-cloudguard-platform) expands the
Phase 1 account foundation. Development, QA, and Production are approved target accounts
awaiting provisioning.

| Account | Responsibility | State |
| --- | --- | --- |
| Management | AWS Organizations, organizational governance, billing, IAM Identity Center | Existing |
| Security | Centralized security monitoring, logging, analytics, response automation, shared security artifacts | Existing account. Central services are planned. |
| Lab | Isolated research, Wazuh, experimental infrastructure, controlled security testing | Existing account. Runtime validated and removed. |
| Development | Application and infrastructure development | Approved target |
| QA | Functional and integration testing, security validation, release qualification | Approved target |
| Production | Live websites, applications, customer-facing services | Approved target |

Phase 1 profiles and permission sets remain documented in the
[Runbook](RUNBOOK.md#0-prerequisites). The future workforce and deployment access matrix
builds on the completed Phase 2A.1 read-only discovery and the 2A.9 access design.
The Chillstepdudes website is currently live in the Management account. It moves to
Production, and SprintOps moves to Development, in Phase 5. Until then it's a recorded
exception
([D-023](DECISIONS.md#d-023--organization-ou-structure-and-workload-placement)).

### 2.2 OU hierarchy (D-023)

[D-023](DECISIONS.md#d-023--organization-ou-structure-and-workload-placement) accepts this
layout. On 2026-12-07 all three existing accounts sat directly under the root, with no OUs
and no enabled policy types.

**Current placement (applied 2026-12-08).** The five OUs exist. Security is in the Security
OU and Lab in the Sandbox OU. Management stays at the root. The Workloads, NonProduction, and
Production OUs are empty until 2A.8. The SCP policy type is enabled, with only AWS's
`FullAWSAccess` attached to the root, every OU, and every account, so effective permissions
are unchanged. The diagram marks which accounts exist and which are targets.
- 2A.4 put the [D-025](DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a)
  organization trail in place first. It has been logging since 2026-12-08.
- 2A.5 creates the OUs, moves Security and Lab, and enables the SCP policy type. AWS's
  `FullAWSAccess` stays attached, and baseline guardrails are added as deny-style SCPs.
  Applied and verified on 2026-12-08.
- **Management boundary
  ([D-027](DECISIONS.md#d-027--organization-management-boundary)).** Terraform
  (`terraform/organization/structure/`) owns the OUs and the OU placement of member accounts.
  Existing accounts are imported with `prevent_destroy`. The organization resource itself
  isn't in Terraform: trusted service access, enabled policy types, and the feature set
  change only through reviewed CLI steps. That keeps the `cloudtrail`, `iam`, and `sso`
  trusted principals out of any Terraform list that could disable them.
- 2A.7 pilots the baseline SCPs on the Sandbox OU.
- 2A.8 creates Development, QA, and Production directly into their OUs.
- The Management account stays at the root. SCPs and RCPs don't apply to it.

```mermaid
flowchart TD
    ROOT["AWS Organizations root"] --> M["Management account · existing"]
    ROOT --> SECOU["Security OU"]
    SECOU --> S["Security account · existing"]
    ROOT --> SBOU["Sandbox OU"]
    SBOU --> L["Lab account · existing"]
    ROOT --> WOU["Workloads OU"]
    WOU --> NPOU["NonProduction OU"]
    NPOU --> D["Development account · target"]
    NPOU --> Q["QA account · target"]
    WOU --> POU["Production OU"]
    POU --> P["Production account · target"]
```

### 2.3 Governance and identity controls

| Control | Responsibility and limits |
| --- | --- |
| SCP | Sets the maximum available permissions for principals in member accounts in scope, including member-account root users. It grants no permissions and does not restrict Management account principals or service-linked roles. |
| RCP | Sets a resource-side ceiling for supported services and actions in member accounts in scope, including access by external principals. It grants no permissions. Management account resources and calls made by service-linked roles are outside its scope. |
| IAM permissions boundary | Caps what identity policies can grant to an individual IAM user or role. It grants no permissions and is not an organization-wide or resource perimeter. Some same-account resource policy grants made directly to a user or role session are unaffected by implicit boundary denies. Applicable explicit denies still take precedence. |
| Identity-based IAM policy | Grants or denies actions for the identity it is attached to, subject to applicable controls. |
| Resource-based IAM policy | Grants or denies named principals access to a resource. Service support and the principal type affect evaluation. |
| IAM role trust policy and STS | The trust policy is a resource-based policy on the role that defines who may assume it and under which conditions. Cross-account role assumption requires authorization on both sides. STS issues temporary credentials and the resulting session is constrained by role permissions and applicable policy controls. |
| IAM Identity Center | Permission sets define workforce access in assigned accounts. Review the assignments, role scope, and operator versus administrator separation. |

[AWS SCP evaluation](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps_evaluation.html) · [AWS RCPs](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_rcps.html) · [AWS IAM policy evaluation](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_evaluation-logic_policy-eval-reqcontext.html) · [AWS permissions boundaries](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_boundaries.html)

Delegated IAM administration should constrain role paths, approved policies and trust,
required boundaries, and `iam:PassRole` targets. Protect boundary policies themselves
and test changes that could widen access. Use IAM Access Analyzer for policy validation
and external-access review. Separate human and deployment identities and scope STS trust
by caller and intended account. Review delegated administrators for AWS services
separately from IAM administration rights.

**Future authorization validation.** Use isolated test accounts or OUs and owned test
resources. Record the principal, target, action, applicable policy versions, expected
and observed result, and audit evidence. Review policies before attachment, verify
recovery access in the pilot, and retain a reviewed rollback path.

| Control | Expected allow | Expected deny |
| --- | --- | --- |
| SCP | Workload role can use an approved service or region with an IAM grant. | The same role cannot run the blocked action even with an IAM allow. |
| RCP | Authorized principal can read a test object under a supported resource policy and RCP. | Owned test principal outside the allowed organization cannot access the protected test object despite a test resource policy grant. |
| Boundary and delegated IAM | Delegate creates a scoped test role with the required boundary. An allowed action in the role succeeds. | Creating the role without the boundary, removing it, editing its policy to widen the ceiling, passing an unapproved role, and using a permission outside the boundary fail. |
| Identity Center and STS trust | Assigned user can reach the intended account. Approved deployment identity can assume the intended role. | Unassigned user, unapproved caller, and Development identity targeting Production are denied. |

### 2.4 Planned security data and response paths

```mermaid
flowchart LR
    A["Enrolled member accounts · planned sources"] --> CT["CloudTrail"]
    A --> GD["GuardDuty"]
    A --> CFG["Selected Config and CloudWatch"]
    P["Production websites · target"] --> EDGE["CloudFront and AWS WAF logs"]
    subgraph S["Central security capabilities · planned"]
        CT --> LOG["Encrypted central S3 logs"]
        CFG --> LOG
        EDGE --> LOG
        GD --> SH["Security Hub · authoritative AWS findings"]
        LOG --> ATH["Athena · on-demand investigation"]
        SH --> EB["EventBridge · finding filters"]
        EB --> SF["Step Functions · authorization and workflow"]
        SF --> ACT["Scoped Lambda actions"]
        SF --> SNS["SNS notifications"]
        SH -. "evaluate source coverage" .-> EVAL["Security Lake feasibility · proposed"]
    end
    EB -. "baseline candidate" .-> PIPE["Firehose → S3 → SQS"]
    PIPE -. "candidate ingestion" .-> WZ["Lab Wazuh · on demand"]
    EVAL -. "evaluate subscriber and parser" .-> WZ
    EVAL -. "evaluate OCSF queries" .-> ATH
    EP["Lab endpoint agents · planned"] -.-> WZ
```

Phase 2A.4 delivers one piece of this early. A minimal organization CloudTrail trail
records management events from all regions to a dedicated Security log bucket with
365-day expiry ([D-025](DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a)).
The code is in `terraform/org-trail/log-bucket/` and `terraform/org-trail/trail/`. It was
applied and verified on 2026-12-07/08.
Phase 2B extends it rather than duplicating it.

Lines from Config and CloudWatch to centralized storage represent selected exports or
deliveries. Source coverage, account enrollment, delivery and regional scope, encryption,
log access, and retention require Phase 2B design and validation. The persistent S3 log
destination is separate in purpose from the existing Wazuh configuration bucket.

Phase 3 compares two approaches before selecting a data path. D-003 remains in force
for findings authority. OCSF (Open Cybersecurity Schema Framework) is used where it
fits the selected sources and consumers.

| Approach | What to evaluate |
| --- | --- |
| Established design — Security Hub → EventBridge → Firehose → S3 → SQS → Wazuh | Controls event filtering and the payload delivered to analysts. Validate permissions, payload schema, retention, retry and dead-letter behavior, deduplication, replay, and operation while the Lab runtime is offline. |
| Security Lake feasibility | Assess available source and regional coverage, including the Security Hub CSPM findings feed, OCSF and Parquet compatibility, S3 storage, Athena access through Lake Formation, subscriber notifications, and any Wazuh parser or bridge. Check gaps against the baseline and quantify duplicate ingestion, storage, query, and operating costs. |

Record latency, source coverage, recovery behavior, investigation usability, and costs
for each candidate. Keep Security Lake unselected until review. A dedicated OpenSearch
deployment requires a documented requirement Athena and existing tools cannot meet.
[AWS Security Lake sources](https://docs.aws.amazon.com/security-lake/latest/userguide/source-management.html) · [Security Hub CSPM source](https://docs.aws.amazon.com/security-lake/latest/userguide/security-hub-findings.html) · [Subscriber options](https://docs.aws.amazon.com/security-lake/latest/userguide/subscriber-management.html)

Phase 4 filters for a small set of actionable findings before invoking Step Functions.
Require explicit production
authorization, narrowly scoped action and resource permissions, an auditable decision
and outcome, and validation in Lab or QA before production use. Record the expected
no-action path and recovery behavior. Keep the response trigger and transport decision
independent of the analytics store.

### 2.5 Workloads, state, and lifecycle

Development → QA → Production promotion will use IaC, automated tests, GitHub Actions
OIDC, scoped deployment roles per environment, release approval, and rollback. Limit
initial production to two relatively low-traffic websites comparable to Chillstepdudes.
The workload architecture, release gates, and recovery objectives are open. Public
website entry points and private administrative access serve different functions.

Persistent ownership covers Organizations and OU configuration, identity and governance,
shared build and artifact infrastructure, central logs and retained data, required
production monitoring, and production workloads. Wazuh runtime and test systems in
Lab are disposable. Development and QA deployments can be temporary where practical.
Maintain independent account, role, and state scope for the Lab runtime teardown. Preserve
the Phase 1 roots, their state, and apply order. Phase 2A.3 (IaC safety baseline) must
deliver a verified off-machine state backup, the state backend and recovery design, and
baseline CI before any new Phase 2A Terraform root is applied. The Phase 1 state migration
ran as separately authorized tasks. [D-026](DECISIONS.md#d-026--per-account-terraform-state-backends)
defines the target: one versioned `cloudguard-tfstate-<account-id>` bucket per account with
native S3 locking, created by `terraform/bootstrap/state-backend/`. Those buckets exist in
Security, Lab, and Management (2026-12-07). All four Phase 1 roots now use them. Both Lab
roots moved to the Lab bucket: `terraform/wazuh-runtime-identity/` on 2026-12-17 and
`terraform/wazuh-project/` on 2026-12-21 (UTC). Both Security roots, `terraform/wazuh-artifacts/`
and `terraform/packer-build/`, moved to the Security bucket on 2026-12-21 PT (2026-12-22 UTC).
[D-021](DECISIONS.md#d-021--separate-persistent-and-temporary-infrastructure)

Cost controls include AWS Budgets, Cost Explorer, cost allocation tags, separate
persistent and temporary usage views, telemetry volume checks, S3 retention and
lifecycle controls, Athena workgroup query limits, and scoped preventive SCPs where
appropriate. Track costs by environment and prefer on-demand services where feasible.
[Cost philosophy](PROJECT_CHARTER.md#9-cost-philosophy)

---

## 3. Cross-cutting architectural decisions

See [DECISIONS.md](DECISIONS.md) for full records. Summary:

| ID | Decision | Status |
| --- | --- | --- |
| D-001 | Private administrative access via AWS Systems Manager; no public admin surface. | Accepted |
| D-002 | No NAT Gateway for the current MVP; use VPC endpoints where practical. | Accepted |
| D-003 | AWS Security Hub is authoritative for AWS-native findings; Wazuh is analyst/investigation only. | Accepted |
| D-004 | Automated response is selective, not universal. | Accepted |
| D-005 | Public Wazuh dashboard (ALB/ACM) deferred; SSM port forwarding is the access path. | Accepted |
| D-006 | Temporary lifecycle remains applicable to the Lab runtime. | Platform-wide scope superseded by D-021 |
| D-007 | Multi-account transition point (was open). | Superseded by D-014 |
| D-008 | Keep implementation minimal and maintainable; avoid unnecessary abstractions. | Accepted |
| D-009 | Wazuh delivery via private ECR + S3 config without a runtime internet dependency. Validated in Lab. | Accepted |
| D-010 | Artifact bucket encryption — SSE-S3 at rest + enforced TLS in transit for Phase 1; SSE-KMS (CMK) deferred. | Accepted |
| D-011 | Custom AMI = stable host prerequisites only; runtime layer owns Wazuh deployment state (version, images, config, certs). | Accepted |
| D-012 | Persistent dedicated Packer build network (own Terraform root); ephemeral builder with explicit public egress, no public admin ingress, SSM Session Manager management, IMDSv2; deterministic fail-closed resource selection. **PB-1 COMPLETE** — applied + build-validated. | Accepted |
| D-013 | Least-privilege IAM identity for running Packer: `cloud-secops-lab-packer-execution-role` trusted only by the `CloudGuardOperator` IAM Identity Center role (resilient `ArnLike` pattern), assumed by Packer; separate from the builder instance role; bootstrap apply via `AdministratorAccess`. **PB-4 COMPLETE** — first build-validated in Management, then applied and used for the Security-owned AMI build. Its image and snapshot attribute permissions are broader than the share requires (see D-013). | Accepted |
| D-014 | Three-account Phase 1 foundation and access model. Migration steps 1–9 are complete. | Target model superseded by D-020 |
| D-015 | Golden AMI owned by Security, privately shared to Lab with explicit AMI and snapshot grants (`ami_users` / `snapshot_users` = required `var.lab_account_id`); never public, no wildcard, no copy; unencrypted boot volume so no KMS today (CMK deferred if encryption is added). Exercised, operator-reported. | Accepted |
| D-016 | Persistent Wazuh artifact layer (ECR + S3) is its own Terraform root `terraform/wazuh-artifacts/` in the Security account; SSE-S3 + TLS-deny bucket policy. Applied and verified. | Accepted |
| D-017 | `terraform/wazuh-project/` consumes Security-owned ECR and S3 via required inputs. D-018 defines IAM ownership and apply order. | Accepted |
| D-018 | The persistent Lab IAM root owns the EC2 role and instance profile. The Security artifact root grants access to the Lab role ARN. Identity → artifacts → runtime was applied in that order. | Accepted |
| D-019 | The Wazuh EC2 instance uses a dedicated security group, has no public IP, requires IMDSv2, and has an encrypted 50 GiB `gp3` root volume. Terraform outputs were captured from Lab state. | Accepted |
| D-020 | Six-account platform. OU structure in D-023. | Accepted |
| D-021 | Separate persistent and disposable infrastructure. | Accepted |
| D-022 | Hybrid security with AWS-native primary production monitoring and an open integration decision. | Accepted |
| D-023 | OU tree: Security, Sandbox, and Workloads (NonProduction, Production), with Management at the root. `FullAWSAccess` retained plus deny-style SCPs. SCP pilot on the Sandbox OU. Chillstepdudes moves from Management to Production, and SprintOps to Development. | Accepted |
| D-024 | Keep centralized member-account root access with Security as IAM delegated administrator. The Management root user is the final break-glass. The Management IAM user is retired after the workload migrations. | Accepted |
| D-025 | Minimal organization CloudTrail trail (management events, all regions) to a Security log bucket with 365-day expiry, recording before the first OU or policy-type change. | Accepted |
