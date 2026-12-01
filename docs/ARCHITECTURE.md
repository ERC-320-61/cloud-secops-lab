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

> **Account model (D-014).** The persistent Packer build stack is live in Security
> (`security` workspace), and the private golden AMI `ami-0c65176e77736e736` is available
> to Lab in `us-east-2`. Management's legacy Packer stack was retired on November 22, 2026.
> The historical AMI and snapshot remain in Management. The persistent Lab IAM identity,
> Security artifact infrastructure, and Lab access policies are live verified. Publication
> and the Lab runtime are pending.
> See [RUNBOOK.md](RUNBOOK.md).

### 1.1 Component status

| Component | State | Evidence |
| --- | --- | --- |
| AWS account model | **Accepted: Management / Security / Lab (D-014); build path verified, Management stack retired, Lab identity and Security artifacts live, Lab runtime pending** | Four account-agnostic roots applied with the target account's credentials. |
| Region `us-east-2` | **Current** | `var.aws_region` default in [variables.tf](../terraform/wazuh-project/variables.tf); Packer default in [variables.pkr.hcl](../packer/variables.pkr.hcl) |
| VPC `10.0.0.0/16` (DNS support + hostnames) | **Defined, deployment pending** | `aws_vpc.secops_lab_vpc` in [networking.tf](../terraform/wazuh-project/networking.tf) |
| One private subnet `10.0.1.0/24` (`us-east-2a`) | **Defined, deployment pending** | `aws_subnet.private_1` in [networking.tf](../terraform/wazuh-project/networking.tf) |
| Private route table + association | **Defined, deployment pending** | `aws_route_table.private_1_rt`, `aws_route_table_association.private_1` |
| Lab runtime Internet Gateway | **Excluded by design** | The disposable runtime has private endpoints. The separate Security build VPC uses an Internet Gateway. |
| No NAT Gateway | **Current (by design)** | no `aws_nat_gateway` anywhere — see [DECISIONS.md](DECISIONS.md) D-002 |
| S3 gateway VPC endpoint (on the private route table) | **Defined, deployment pending** | `aws_vpc_endpoint.s3_gateway` in [endpoints.tf](../terraform/wazuh-project/endpoints.tf) |
| Interface endpoints: `ssm`, `ssmmessages`, `ec2messages`, `ecr.api`, `ecr.dkr` | **Defined, deployment pending** | `aws_vpc_endpoint.interface_endpoints` (`for_each` over `local.interface_services`) |
| Endpoint security group (443 from `subnet_cidr` only) | **Defined, deployment pending** | `aws_security_group.vpc_endpoints` in [endpoints.tf](../terraform/wazuh-project/endpoints.tf) |
| EC2 IAM role + instance profile (persistent, **Lab** — D-018) | **Applied and verified** | `aws_iam_role.wazuh_ec2`, `aws_iam_instance_profile.wazuh_ec2` in [terraform/wazuh-runtime-identity/iam.tf](../terraform/wazuh-runtime-identity/iam.tf) — moved out of `wazuh-project/roles.tf` (removed, D-018) so it can be applied before `wazuh-artifacts` |
| `AmazonSSMManagedInstanceCore` attached | **Applied and verified** | `aws_iam_role_policy_attachment.wazuh_ssm` in [terraform/wazuh-runtime-identity/iam.tf](../terraform/wazuh-runtime-identity/iam.tf) |
| Scoped cross-account ECR pull policy (auth `*`; pull scoped to deterministic repo ARNs built from `var.security_account_id`) | **Applied and verified** | `aws_iam_role_policy.wazuh_ecr_pull` in [terraform/wazuh-runtime-identity/iam.tf](../terraform/wazuh-runtime-identity/iam.tf) (D-018) |
| Scoped cross-account S3 read policy (`wazuh/*` prefix of a deterministic bucket ARN) | **Applied and verified** | `aws_iam_role_policy.wazuh_s3_config_read` in [terraform/wazuh-runtime-identity/iam.tf](../terraform/wazuh-runtime-identity/iam.tf) (D-018) |
| 3 private ECR repos, `IMMUTABLE`, scan-on-push (persistent, Security, D-016) | **Published and verified** | [ECR resources](../terraform/wazuh-artifacts/ecr.tf). B2 verified all three pinned Wazuh `4.14.7` digests. |
| S3 artifact bucket (`...-artifacts-<account_id>`, block-public-access, SSE-S3, TLS-deny policy) (persistent, Security, D-016) | **Published and verified** | [S3 resources](../terraform/wazuh-artifacts/storage.tf). B3 verified the exact 14-object bundle under `wazuh/`. |
| Cross-account ECR repo policy + S3 bucket policy for the Lab runtime | **Applied and verified** | [terraform/wazuh-artifacts/ecr.tf](../terraform/wazuh-artifacts/ecr.tf) `aws_ecr_repository_policy.lab_pull` + [storage.tf](../terraform/wazuh-artifacts/storage.tf) Lab-read statements, both granted to `var.lab_runtime_role_arn` (**required**, no default — sourced from `terraform/wazuh-runtime-identity/`, applied first). D-018 — single apply, no re-apply |
| Wazuh EC2 instance (`c5a.xlarge`, private subnet, existing instance profile, templated user-data) | **Partial (hardened, not applied)** | [ec2.tf](../terraform/wazuh-project/ec2.tf) — dedicated security group (zero ingress), `associate_public_ip_address = false`, `metadata_options` (IMDSv2 required), encrypted `gp3` `root_block_device` (D-019), depends on `var.wazuh_ami_id` (no default) |
| Packer Ubuntu 24.04 base AMI | **Available in Security (live verified)** | `ami-0c65176e77736e736` in `us-east-2`. The bake and smoke test are operator-reported. |
| Golden AMI cross-account share to Lab | **Permissions and visibility verified** | Lab has launch permission and direct access to the unencrypted backing snapshot (D-015). The Lab launch and SSM smoke test are operator-reported. |
| EC2 user-data bootstrap | **Implemented locally; Lab validation pending** | [Bootstrap](../terraform/wazuh-project/scripts/install-wazuh.sh.tftpl) verifies the S3 bundle, pulls the pinned ECR stack, loads the S3 generator image, and generates local certificates and credentials before Compose starts. |
| Wazuh Compose and configuration artifact set | **Implemented and staged locally** | [Wazuh source tree](../wazuh/). The generator has networking disabled. Only the dashboard is bound to a host port, on loopback for SSM. |
| Terraform outputs (runtime root) | **Defined, pending deployment** | [outputs.tf](../terraform/wazuh-project/outputs.tf) defines instance ID, SSM command, and security group ID (D-019). |
| Remote state backend | **Not present** | no `backend` block; local state (git-ignored) |
| Runtime Wazuh `terraform apply` (`terraform/wazuh-project/`) | **Not applied** | the `10.0.0.0/16` runtime VPC and all runtime resources exist only as code — nothing runtime-side is deployed |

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

### 1.2 Current foundation diagram

```mermaid
flowchart TB
    Analyst["Analyst workstation<br/>aws ssm start-session"]

    subgraph LABACC["Lab account - us-east-2"]
        SSM["AWS Systems Manager<br/>Session Manager / port forwarding<br/>(Current)"]
        IDENT["EC2 role + instance profile (live verified)<br/>terraform/wazuh-runtime-identity/ (D-018)<br/>PERSISTENT — applied before wazuh-artifacts"]

        subgraph VPC["VPC 10.0.0.0/16 (Current)"]
            RT["Private route table<br/>no IGW, no NAT (Current)"]
            S3E["S3 gateway endpoint (Current)"]
            IE["Interface endpoints (Current)<br/>ssm, ssmmessages, ec2messages<br/>ecr.api, ecr.dkr"]

            subgraph SUB["Private subnet 10.0.1.0/24 (Current)"]
                EC2["Wazuh EC2 - c5a.xlarge (Partial, hardened D-019)<br/>dedicated SG (zero ingress) + IMDSv2 + encrypted gp3 root vol<br/>uses IDENT's instance profile by name<br/>user-data: install-wazuh.sh.tftpl"]
            end
        end
    end

    subgraph SECACC["Security account - us-east-2 (D-016)"]
        ECR["ECR repos (4.14.7 published and verified)<br/>wazuh-manager / wazuh-indexer / wazuh-dashboard<br/>owner: Security"]
        S3B["S3 artifact bucket (14 objects verified)<br/>cloud-secops-lab-artifacts-641328361976<br/>owner: Security"]
    end

    Analyst --> SSM --> EC2
    IDENT -.->|"cross-account grant target (D-018, required var, single apply)"| ECR
    IDENT -.->|"cross-account grant target (D-018, required var, single apply)"| S3B
    EC2 -->|"pull images (cross-account)"| IE --> ECR
    EC2 -->|"sync wazuh/ config (cross-account)"| S3E --> S3B
    EC2 -. "base AMI (Validated, Security-owned) — see §1.4" .-> PACKER["Packer AMI build (Security account, separate build VPC)"]
```

> The Wazuh runtime VPC above is **code only — not applied**. The Packer build VPC (§1.4) is
> a separate, isolated network; there is no connectivity between the two.

### 1.3 Known-incomplete parts of the current Wazuh path

[CURRENT_STATE.md](CURRENT_STATE.md) is canonical for the blocker/gap model. Summary:

**Hard deployment blockers** (the deployment cannot succeed until these are resolved):

| ID | Gap | Effect |
| --- | --- | --- |
| ~~B1~~ | **DONE.** [packer/scripts/install-wazuh-base.sh](../packer/scripts/install-wazuh-base.sh) installs host prerequisites only and was proven by a successful build + AMI smoke test (2026-09-07). |
| B2 | Three Security ECR images published and verified | Lab first boot must pull all three reviewed manifests. |
| B3 | Fourteen Security S3 objects published and verified | Lab first boot checks the S3 payload before loading the offline generator and starting Compose. |

**Phase 1 completion / hardening gaps** (needed to *finish* Phase 1):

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

## 2. Target architecture

Everything in this section is **Planned** unless a box is explicitly marked otherwise.

### 2.1 Account model (Accepted — D-014; build path migrated, rest pending)

> **Migration steps 1–8 are complete.** The Security build and artifact stacks, Lab AMI
> share, and Lab runtime identity are live verified. Step 8 published and verified the artifacts.
> Step 9 covers the separately authorized disposable Lab runtime (D-018).

```mermaid
flowchart TB
    subgraph MGMT["Management account"]
        ORG["AWS Organizations · IAM Identity Center<br/>billing / cost / governance"]
        LEG["Retained historical AMI and snapshot"]
    end

    subgraph SEC["Security account"]
        PB["Persistent Packer build network + execution role<br/>(D-012 / D-013 — live verified)"]
        GAMI["Golden Wazuh base AMI — OWNER<br/>(AMI available, live verified)"]
        ART["Persistent Wazuh artifact layer<br/>ECR + S3 + cross-account policies<br/>B2/B3 published and verified (D-016/D-018)"]
        NATIVE["CloudTrail, Security Hub, GuardDuty,<br/>selected Config + CloudWatch (Planned)"]
        PIPE["EventBridge, Firehose, SQS,<br/>Step Functions, Lambda, SNS (Planned)"]
        LOG["Central security / logging storage (Planned)"]
    end

    subgraph LAB["Lab account"]
        IDENT["Persistent EC2 IAM identity<br/>(terraform/wazuh-runtime-identity/, D-018 — live verified)<br/>applied BEFORE Security's grant"]
        RT["Disposable Wazuh runtime<br/>(terraform/wazuh-project/, D-006 — coded, apply pending)"]
        HOSTS["Windows + Linux test hosts · Wazuh agents<br/>security test scenarios (Planned)"]
        SPRINT["SprintOps Tracker dev/test (Planned)"]
    end

    ORG --> SEC
    ORG --> LAB
    IDENT -->|"role ARN (required var, one-directional)"| ART
    IDENT -->|"instance profile"| RT
    GAMI -.->|"private launch share to Lab (D-015), live verified"| RT
    ART -.->|"images (ECR) + config (S3), cross-account — granted unconditionally once ART is applied (D-018)"| RT
    HOSTS -->|"agent telemetry"| RT
    NATIVE --> PIPE
    PIPE --> RT
    NATIVE --> LOG
```

Logical responsibilities:

| Account | Responsibility | Access (IAM Identity Center) |
| --- | --- | --- |
| Management | AWS Organizations, IAM Identity Center, billing / cost / governance. No normal workload or security tooling after migration. | `cloudguard-admin` → AdministratorAccess |
| Security | Persistent Packer build infrastructure + execution role; **golden AMI owner**; persistent Wazuh ECR/S3 artifact layer; future centralized security tooling (AWS-native detection, ingestion + response pipelines, central logging, security VPC). | `security-admin` → AdministratorAccess · `security` → `CloudGuardOperator` |
| Lab | Disposable Wazuh runtime; security-test workloads and Wazuh agents; SprintOps Tracker dev/test. | `lab-admin` → AdministratorAccess · `lab` → `LabOperator` |

### 2.2 Target findings ingestion

```mermaid
flowchart LR
    SH["Security Hub<br/>(Planned - authoritative)"] --> EB["EventBridge rule<br/>(Planned)"]
    EB --> FH["Firehose delivery stream<br/>(Planned)"]
    FH --> S3F["S3 findings bucket<br/>(Planned)"]
    S3F --> SQSq["SQS queue<br/>(Planned)"]
    SQSq --> WZ["Wazuh ingestion<br/>(Planned integration)<br/>analyst investigation surface"]
```

Purpose: give analysts AWS findings inside Wazuh **without** making Wazuh authoritative for
those findings. Security Hub remains the system of record — see [DECISIONS.md](DECISIONS.md)
D-003.

### 2.3 Target selective automated response

```mermaid
flowchart LR
    SRC["Security Hub / EventBridge<br/>(Planned)"] --> QUAL["Finding qualification / filter<br/>(Planned)<br/>match a small set of actionable finding types"]
    QUAL -->|"selected findings only"| SFN["Step Functions workflow<br/>(Planned)"]
    SFN --> LAM["Lambda remediation actions<br/>(Planned)"]
    SFN --> SNSn["SNS notifications / approvals<br/>(Planned)"]
    QUAL -->|"everything else"| NOOP["No automated action<br/>(analyst handles in Wazuh / Security Hub)"]
```

Response is **selective** by design — see [DECISIONS.md](DECISIONS.md) D-004.

### 2.4 Target end-state (conceptual)

> All boxes **Planned** unless noted. Account placement follows the accepted
> Management / Security / Lab model (D-014); the detection/ingestion/response tooling shown
> here is not built yet.
>
> Note the finding paths: **CloudTrail feeds central logging / investigation**, not Security
> Hub directly. **GuardDuty** (and other supported finding integrations) feed Security Hub.
> Security Hub stays authoritative for AWS-native findings (D-003) and is the source for both
> the Wazuh ingestion pipeline and the selective-response pipeline.

```mermaid
flowchart TB
    subgraph LABX["Lab account (D-014)"]
        HOSTS["Windows + Linux hosts<br/>Wazuh agents (Planned)"]
        WZX["Disposable Wazuh runtime<br/>Phase 1: private networking + SSM only (pending apply)"]
    end
    subgraph SECX["Security account (D-014)"]
        GAMIX["Golden AMI owner + persistent ECR/S3 (D-015/D-016)"]
        CT["CloudTrail (Planned)"]
        GD["GuardDuty (Planned)"]
        INTEG["Other supported finding<br/>integrations (Planned)"]
        SHX["Security Hub (Planned)<br/>authoritative for AWS-native findings"]
        INGEST["Ingestion pipeline (Planned)<br/>EventBridge -> Firehose -> S3 -> SQS"]
        RESP["Selective response pipeline (Planned)<br/>EventBridge -> qualify -> Step Functions -> Lambda / SNS"]
        LOGX["Central logging / investigation storage (Planned)"]
    end

    GAMIX -.->|"AMI + images + config"| WZX
    HOSTS -->|"agent telemetry"| WZX
    CT --> LOGX
    GD --> SHX
    INTEG --> SHX
    SHX --> INGEST --> WZX
    SHX --> RESP
    RESP -->|"action outcomes / notifications"| WZX
    LOGX -.->|"investigation queries"| WZX
```

> Whether the analyst-facing Wazuh platform stays a per-session Lab runtime or later becomes
> persistent in Security (once it consumes ingested findings continuously) is a **later
> decision**, out of scope for D-014. Phase 1 places it in Lab as the disposable runtime.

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
| D-006 | Temporary environment lifecycle: deploy → test → validate → document → destroy. | Accepted |
| D-007 | Multi-account transition point (was open). | Superseded by D-014 |
| D-008 | Keep implementation minimal and maintainable; avoid unnecessary abstractions. | Accepted |
| D-009 | Wazuh delivery via private ECR + S3 config, no runtime internet dependency (implementation incomplete). | Accepted |
| D-010 | Artifact bucket encryption — SSE-S3 at rest + enforced TLS in transit for Phase 1; SSE-KMS (CMK) deferred. | Accepted |
| D-011 | Custom AMI = stable host prerequisites only; runtime layer owns Wazuh deployment state (version, images, config, certs). | Accepted |
| D-012 | Persistent dedicated Packer build network (own Terraform root); ephemeral builder with explicit public egress, no public admin ingress, SSM Session Manager management, IMDSv2; deterministic fail-closed resource selection. **PB-1 COMPLETE** — applied + build-validated. | Accepted |
| D-013 | Least-privilege IAM identity for running Packer: `cloud-secops-lab-packer-execution-role` trusted only by the `CloudGuardOperator` IAM Identity Center role (resilient `ArnLike` pattern), assumed by Packer; separate from the builder instance role; bootstrap apply via `AdministratorAccess`. **PB-4 COMPLETE** — applied + build-validated (in Management). | Accepted |
| D-014 | Adopt the three-account model (Management / Security / Lab) with named permission sets. Terraform stays account-agnostic. Supersedes D-007. Migration steps 1–8 are complete. The Security build stack, AMI share, and artifact publication are verified. | Accepted |
| D-015 | Golden AMI owned by Security, privately shared to Lab with explicit AMI and snapshot grants (`ami_users` / `snapshot_users` = required `var.lab_account_id`); never public, no wildcard, no copy; unencrypted boot volume so no KMS today (CMK deferred if encryption is added). Exercised, operator-reported. | Accepted |
| D-016 | Persistent Wazuh artifact layer (ECR + S3) is its own Terraform root `terraform/wazuh-artifacts/` in the Security account; SSE-S3 + TLS-deny bucket policy. Applied and verified. | Accepted |
| D-017 | `terraform/wazuh-project/` no longer owns ECR/S3 — consumes Security-owned resources via explicit, required variables (never `data.aws_caller_identity`). IAM-ownership and apply-order details **revised by D-018**. Code only, not applied. | Accepted |
| D-018 | The persistent Lab IAM root owns the EC2 role and instance profile. Its ECR/S3 policy derives from `var.security_account_id`. The Security artifact root uses the Lab role ARN to grant access in one apply. Apply order is identity → artifacts → runtime. Identity, grants, and publication are verified. The Lab runtime is pending. | Accepted |
| D-019 | Wazuh runtime EC2 hardening: dedicated security group (zero ingress; egress scoped to the VPC interface endpoints + S3 gateway endpoint prefix list), no public IP, IMDSv2 required, encrypted `gp3` root volume (50 GB reference), and real outputs (`instance_id`, `ssm_start_session_command`, `security_group_id`). Code only, not applied. | Accepted |
