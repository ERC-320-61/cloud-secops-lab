# CloudGuard — Decision Log

> Lightweight architecture decision records. Not a formal ADR framework.
>
> Structure per entry: **ID · Decision · Status · Context · Rationale · Consequences.**
> Status is one of: Accepted · Superseded · Reversed · Proposed.
>
> An **Accepted** decision must not be silently reversed. To change one, add a new entry
> that supersedes it and update [ARCHITECTURE.md](ARCHITECTURE.md) / [ROADMAP.md](ROADMAP.md)
> as needed.

---

## D-001 — Private administrative access via AWS Systems Manager

- **Status:** Accepted
- **Context:** The Wazuh host runs in a private subnet with no public IP. Operators still
  need shell and dashboard access.
- **Decision:** Administrative access is via AWS Systems Manager — Session Manager for
  shell, SSM port forwarding for the dashboard. No public SSH, no bastion, no public admin
  endpoint.
- **Rationale:** Removes a public attack surface; no key management; auditable; works with
  the private-subnet + VPC-endpoint design.
- **Consequences:** Requires `ssm`, `ssmmessages`, `ec2messages` interface endpoints
  (present) and `AmazonSSMManagedInstanceCore` on the instance role (present). Operators need
  AWS credentials + the SSM plugin. Evidence: [endpoints.tf](../terraform/wazuh-project/endpoints.tf),
  [persistent Lab role](../terraform/wazuh-runtime-identity/iam.tf) (D-018).

---

## D-002 — No NAT Gateway for the current MVP

- **Status:** Accepted
- **Context:** The private subnet needs access to a limited set of AWS services (SSM, ECR,
  S3). A NAT Gateway would provide general egress but carries recurring hourly and
  data-processing cost that is unnecessary for a temporary lab.
- **Decision:** No NAT Gateway. Use VPC endpoints (S3 gateway + `ssm`/`ssmmessages`/
  `ec2messages`/`ecr.api`/`ecr.dkr` interface endpoints) for the required services.
- **Rationale:** Matches the temporary, cost-conscious lab model; keeps egress explicitly
  scoped to named services.
- **Consequences:** Anything the instance needs from the internet (e.g. pulling Wazuh
  container images or OS packages at runtime) must instead be pre-baked into the AMI or
  staged in ECR/S3. This drove the B1–B3 deployment blockers. They were resolved by the
  baked AMI and the Security ECR and S3 artifacts, and the December 3, 2026 Lab run
  validated the result (see [CURRENT_STATE.md](CURRENT_STATE.md)). Interface endpoints themselves carry recurring
  hourly and data-processing cost, so the environment is temporary by design and should be
  destroyed after each validation session (see D-006).

---

## D-003 — AWS Security Hub is authoritative for AWS-native findings

- **Status:** Accepted
- **Context:** Wazuh can ingest and display many signal types. It would be tempting to make
  it the single pane for everything, including AWS findings.
- **Decision:** AWS Security Hub (fed by GuardDuty, etc.) remains the authoritative system of
  record for AWS-native findings. Wazuh receives a copy of findings for analyst
  investigation only.
- **Rationale:** Keeps AWS-native tooling authoritative and well-integrated; avoids building
  a fragile reimplementation of AWS security services inside Wazuh; clearer portfolio story.
- **Consequences:** The Phase 3 ingestion path
  (`Security Hub → EventBridge → Firehose → S3 → SQS → Wazuh`) is one-directional into
  Wazuh. Wazuh is not expected to write findings back or to be queried as the source of
  truth. D-022 retains findings authority and evaluates the delivery path before implementation.

---

## D-004 — Automated response is selective, not universal

- **Status:** Accepted
- **Context:** Every Security Hub finding could theoretically trigger automation.
- **Decision:** Only a small, explicitly qualified set of actionable finding types flows to
  an automated response workflow. Everything else is left for analyst handling.
- **Rationale:** Safety (automation acting on noisy/low-confidence findings is dangerous);
  auditability; realistic operations practice.
- **Consequences:** Phase 4 must include a qualification/filter stage before Step Functions,
  plus an audit trail and (where appropriate) SNS notification/approval. Response actions
  should be reversible or clearly bounded.

---

## D-005 — Public Wazuh dashboard (ALB + ACM) is deferred

- **Status:** Accepted
- **Context:** A public HTTPS dashboard (ALB + ACM certificate + public DNS) is a common
  Wazuh pattern.
- **Decision:** Deferred. For the current phase the dashboard is reached only via SSM port
  forwarding.
- **Rationale:** No public exposure; no ALB/ACM cost; sufficient for a single-analyst lab.
- **Consequences:** No `aws_lb*` / `aws_acm_*` / public subnet resources. If multi-user
  access is later needed, revisit with a new decision.

---

## D-006 — Temporary environment lifecycle

- **Status:** Superseded by **D-021** for platform-wide lifecycle (2026-12-06).
  The disposable Lab runtime continues to use this lifecycle.
- **Context:** Running the full lab continuously is expensive and unnecessary.
- **Decision:** Operate on `deploy → test → validate → document → destroy`. The repository is
  permanent; deployed environments are short-lived.
- **Rationale:** Cost control while retaining a realistic architecture.
- **Consequences:** All infrastructure must be reproducible from code and safe to
  `terraform destroy`. Validation results and any manual steps must be written into the docs
  (especially [RUNBOOK.md](RUNBOOK.md) and [CURRENT_STATE.md](CURRENT_STATE.md)) because the
  environment itself will not persist.

---

## D-007 — Multi-account transition point (superseded by D-014)

- **Status:** Superseded by **D-014** (2026-09-08)
- **Context:** The charter describes a management / security / lab account model. When this
  entry was written the repository proved only that the Phase 1 implementation was
  single-account, and it did not establish *when* the project should move.
- **Original decision (proposed, not settled):** stay single-account through the Phase 1
  Wazuh repair; treat multi-account as target architecture; do not pull an Organizations
  refactor into the near-term work; leave the transition phase open.
- **Why superseded:** the Management / Security / Lab accounts and their IAM Identity Center
  permission sets now exist, and the project has accepted the concrete placement of every
  CloudGuard component across them. **D-014** records that model and the migration sequence.
- **Consequences:** the "Open decision — multi-account transition point" is closed. The
  remaining Phase 1 runtime work (B2/B3, hardening, first runtime apply) now happens in the
  three-account layout.

---

## D-008 — Keep implementation minimal and maintainable

- **Status:** Accepted
- **Context:** Security labs tend to accumulate modules, wrappers, and abstractions.
- **Decision:** Prefer the least reasonable amount of code and infrastructure to be secure,
  clear, maintainable, and repeatable. One Terraform root module until there is a concrete
  reason to split. Avoid speculative abstraction.
- **Rationale:** Readability and continuity — a new contributor should grasp the whole module
  quickly.
- **Consequences:** Resist premature `modules/`, multi-env scaffolding, or generic wrappers.
  Revisit only when duplication or multi-account work makes it clearly worthwhile.

---

## D-009 — Wazuh delivery via private ECR + S3 config (not runtime internet pull)

- **Status:** Accepted
- **Context:** The original `install-wazuh.sh` (commit `cca2387`) did a runtime
  `git clone` of `wazuh/wazuh-docker@v4.14.7` and pulled images from the internet. That is
  incompatible with D-002 (no NAT). Commit `333460c` moved toward an ECR + S3 delivery
  model; this entry explicitly ratifies that architecture.
- **Decision:** The Wazuh stack is delivered with **no runtime internet dependency** for the
  private host:
  - Wazuh **container images** come from **private ECR**;
  - the Wazuh **Compose file + configuration** come from the **S3 artifact bucket**;
  - both are pulled over VPC endpoints.
- **Rationale:** Consistent with the no-NAT private design; immutable, scannable images;
  reproducible.
- **Pinned Wazuh version (2026-09-08):** **4.14.7**. This is the version the B2 image mirror
  and the B3 artifact set target. (It matches the version the original `cca2387`
  `install-wazuh.sh` used; the pin is now a deliberate choice, not carried over by
  accident.) The base AMI stays version-independent (D-011); the version lives only in the
  runtime/artifact layer.
- **Step 8 implementation (2026-11-23):** Mirror the three stack images to immutable ECR
  tags by `linux/amd64` manifest digest. Deliver the checksum-verified certificate
  generator image archive and pinned certificate tool through the existing S3 `wazuh/`
  prefix. The generator runs without networking and creates keys on the disposable host.
  Generate credentials on the host before starting Compose. The dashboard binds to
  loopback for SSM port forwarding. The existing Security destinations, Lab grants, and
  version-independent AMI support this flow.
- **Consequences:** The Wazuh 4.14.7 images and bundle were published and verified in
  Security on November 30, 2026. The December 3 Lab runtime verified cross-account
  delivery, offline certificate generation, and service health. The artifacts were
  reverified after runtime-only teardown. [Publication evidence](CURRENT_STATE.md#november-30-security-publication-evidence) · [Teardown evidence](CURRENT_STATE.md#december-3-lab-runtime-teardown-results)
  Evidence: [terraform/wazuh-artifacts/ecr.tf](../terraform/wazuh-artifacts/ecr.tf),
  [scripts/install-wazuh.sh.tftpl](../terraform/wazuh-project/scripts/install-wazuh.sh.tftpl).

---

## D-010 — Artifact bucket encryption: SSE-S3 + TLS for Phase 1; CMK deferred

- **Status:** Accepted (2026-09-08) — the resolution is carried and restated in **D-016**
- **Decision:** The persistent Wazuh artifact bucket uses **SSE-S3 (AES256)** at rest and a
  bucket policy that **denies any request with `aws:SecureTransport = false`** (TLS enforced
  in transit). A customer-managed KMS key (SSE-KMS / CMK) is **deferred** as a later
  hardening exercise.
- **Rationale:** The bucket holds non-secret Wazuh Compose/config, not credentials or
  findings data. SSE-S3 + enforced TLS is adequate for Phase 1 and has no key management or
  key charges. A CMK becomes relevant only if the bucket must enforce key-policy-based
  cross-account access, or when Phase 2 central/cross-account logging sets its own
  encryption requirements — at which point a superseding decision is expected.
- **Consequences:** Implemented in the new artifact root
  [terraform/wazuh-artifacts/storage.tf](../terraform/wazuh-artifacts/storage.tf)
  (`aws_s3_bucket_server_side_encryption_configuration` + `aws_s3_bucket_policy` deny-non-TLS).
  The legacy bucket definition in
  `terraform/wazuh-project/storage.tf` had SSE-S3 without a TLS-deny policy. D-016
  superseded it, and D-017 removed the file.

---

## D-011 — Custom AMI = stable host prerequisites; runtime = Wazuh deployment state

- **Status:** Accepted
- **Context:** The single `install-wazuh.sh` from `cca2387` mixed host setup (Docker,
  kernel tuning) with deployment actions (image pulls, cert generation, `docker compose up`).
  Commit `333460c` split it into a Packer provisioner and a Terraform user-data template but
  left the *same* runtime content in both (hard blocker B1). B1 repair makes the boundary
  explicit.
- **Decision:**
  - **The custom AMI** (`packer/scripts/install-wazuh-base.sh`) contains only stable,
    deployment-independent host prerequisites: Ubuntu 24.04 base, Docker Engine + Compose
    plugin, AWS CLI v2, supporting utilities, persisted `vm.max_map_count=262144`, Docker
    enabled at boot, the `ubuntu` user in the `docker` group, and a verified SSM agent. It is
    **Wazuh-version-independent** and carries no Wazuh images, compose file, config, or
    certificates.
  - **Runtime** (`terraform/wazuh-project/scripts/install-wazuh.sh.tftpl`, plus the B2/B3
    workflows) owns everything deployment-specific: the Wazuh version, image pulls from
    private ECR, the compose file and config from S3, certificate generation, and
    `docker compose up`.
- **Rationale:** A generic base image is reusable across Wazuh versions and deployments,
  builds rarely, and keeps deployment state in the layer that is meant to be disposable
  (D-006). Consistent with D-002 (no runtime internet) and D-009 (ECR + S3 delivery).
- **Consequences:** No Wazuh-version variable belongs in Packer. B2/B3 must supply the
  runtime pieces the AMI intentionally omits. Evidence:
  [packer/scripts/install-wazuh-base.sh](../packer/scripts/install-wazuh-base.sh),
  [scripts/install-wazuh.sh.tftpl](../terraform/wazuh-project/scripts/install-wazuh.sh.tftpl).
- **Validated (2026-09-07):** the first successful build + AMI smoke test confirmed the base
  image carries exactly the intended host prerequisites (Docker 29.8.0, Docker Compose
  v5.5.1, AWS CLI v2.36.40, `vm.max_map_count = 262144`, Docker enabled, `ubuntu` in the
  `docker` group, `amazon-ssm-agent` enabled + active) and no Wazuh deployment state.

---

## D-012 — Persistent dedicated Packer build network; ephemeral builder via SSM

- **Status:** Accepted
- **Resolves:** pre-build item **PB-1** (temporary-builder networking) — **COMPLETE**:
  implemented, locally validated, `terraform apply`-d, and exercised by a successful
  `packer build`.
- **Context:** The Packer source previously relied on the account's default VPC and on
  ambient public-IP / temporary-security-group behaviour. That is undependable (many
  accounts have no default VPC) and gives the builder an implicit public SSH surface. The
  AMI bake needs outbound Internet (Docker apt repo, AWS CLI v2 installer); D-002 keeps the
  Wazuh *runtime* private with no NAT.
- **Decision:**
  - **A dedicated, persistent Packer build network** exists as its **own Terraform root** at
    [terraform/packer-build/](../terraform/packer-build/), separate from the disposable
    Wazuh runtime root. Persistent resources: one build VPC (`10.10.0.0/24`, non-overlapping
    with the runtime `10.0.0.0/16`), one build subnet, an Internet Gateway + default route,
    a dedicated builder security group, and a dedicated EC2 IAM role / instance profile for
    SSM. These stay between builds and are **not** part of the Wazuh
    deploy→test→validate→destroy cycle.
  - **The build subnet does not auto-assign public IPs** (`map_public_ip_on_launch = false`).
  - **The ephemeral builder is Packer-managed**: Packer launches it, it receives an
    ephemeral public IPv4 **explicitly requested** by the Packer config
    (`associate_public_ip_address = true`) for outbound access only, and Packer terminates
    it after the AMI is produced.
  - **No public administrative ingress.** The builder security group has **zero ingress
    rules**. Packer manages the builder through **AWS Systems Manager Session Manager**
    (`ssh_interface = "session_manager"`; the SSH communicator is tunnelled through SSM).
  - **IMDSv2 is required** on the temporary builder.
  - Packer locates the persistent resources by **deterministic tag filters** — `Project` +
    `Purpose` identify the packer-build lifecycle boundary, and a **resource-specific
    `Name`** (`cloud-secops-lab-packer-build-vpc` / `-subnet` / `-sg`) pins each lookup to
    one resource — and the instance profile by its exact name
    (`cloud-secops-lab-packer-build-ssm-profile`). No generated `vpc-…` / `subnet-…` /
    `sg-…` IDs in source control. These filters **identify** the intended resources; they
    are not a uniqueness guarantee, so the design is **fail-closed**: `subnet_filter` has no
    `most_free` / `random` fallback and the Amazon builder errors if any filter matches more
    than one resource rather than silently choosing.
- **Secure-by-design properties** (controls-aligned language, not a compliance claim):
  least-privilege builder identity (SSM-only); controlled, minimal external egress
  (TCP 80/443 only, no all-protocol rule); no unnecessary inbound administrative exposure;
  a dedicated build segment separate from runtime; ephemeral build compute; an explicit,
  documented infrastructure lifecycle; and an auditable, reproducible build path.
- **Relationship to other decisions:**
  - **D-002 (no NAT):** unaffected. The IGW here is confined to the isolated build VPC and
    carries no hourly/data-processing charge; the Wazuh runtime subnet still has no IGW/NAT.
  - **D-006 (temporary lifecycle):** the Wazuh runtime is still deploy→test→validate→destroy.
    The build network is a **deliberate, bounded exception** — it is only no-hourly-cost
    control-plane objects (VPC/subnet/IGW/route table/SG/IAM); the cost-bearing pieces
    (builder EC2, its EBS, its temporary public IPv4, the resulting AMI/snapshot storage)
    remain ephemeral or are normal AMI storage.
  - **D-008 (minimal footprint / one root until a concrete reason):** this is that concrete
    reason. The materially different lifecycle (persistent vs. disposable) justifies the
    second Terraform root. (A **third** root for the persistent ECR/S3 artifact layer was
    later justified on the same lifecycle grounds plus cross-account ownership — see
    **D-016**.)
- **Account placement (D-014):** this root belongs in the **Security** account. Bootstrap
  apply uses the `security-admin` permission set; routine builds run as `security`
  (CloudGuardOperator). The code is account-agnostic (account discovered at apply time), so
  the migration is "apply it in Security, then destroy the legacy copy in Management" — no
  code change. The historical build that produced `ami-0b1bf8942dfc0daf1` ran against the
  **Management-account** copy and is validation evidence only.
- **Consequences:**
  - `terraform/packer-build/` must be `terraform apply`-d before the first `packer build`.
  - The Packer **caller** runs as a dedicated least-privilege execution role — see **D-013**
    (PB-4, COMPLETE). It is scoped to: the amazon-ebs builder EC2/AMI lifecycle this config
    uses; the describe/discovery calls the source-AMI and vpc/subnet/sg filters make;
    **`iam:PassRole` restricted to `cloud-secops-lab-packer-build-ssm-role`**; SSM session
    use for the tunnel via the `AWS-StartPortForwardingSession` and `AWS-StartSSHSession`
    documents. **Not** `AdministratorAccess` or `ec2:*`.
  - The workstation running Packer needs Terraform, Packer, AWS CLI v2 and the **AWS
    Session Manager plugin** on PATH — verified present on the operator workstation
    (2026-09-06).
  - `terraform/packer-build/.terraform.lock.hcl` is committed. The build network is
    **applied** in AWS and a successful `packer build` used it end-to-end (VPC/subnet/SG
    selected by tag, ephemeral builder launched, reached over Session Manager, AMI produced,
    builder + key pair cleaned up).
  - Evidence: [terraform/packer-build/](../terraform/packer-build/),
    [packer/wazuh-ami.pkr.hcl](../packer/wazuh-ami.pkr.hcl).

---

## D-013 — Least-privilege IAM identity for running Packer (PB-4)

- **Status:** Accepted
- **Resolves:** pre-build item **PB-4** (least-privilege Packer execution IAM) —
  **COMPLETE**: implemented, `terraform apply`-d, and validated by a successful `packer build`
  that ran entirely through the assumed execution role (the first build exposed exactly one
  missing entry — `ssm:StartSession` on `AWS-StartPortForwardingSession` — which was added
  narrowly).
- **Context:** Human access to the CloudGuard AWS account is via **IAM Identity Center**
  (instance in `us-east-2`). The normal CLI identity is the **`CloudGuardOperator`**
  permission set, which resolves to an `AWSReservedSSO_CloudGuardOperator_<suffix>` role
  whose suffix is regenerated on every permission-set re-provisioning. Packer needs more
  than SSM but far less than the operator's day-to-day access, and the credentials it uses
  must be attributable and bounded. Terraform discovers the account ID at apply time
  (`data.aws_caller_identity`). Other account IDs come from variables or the Git-ignored
  local `.env.local`, and the documentation does not include them. The known exception is
  `wazuh/images.json`, which pins the Security account for artifact publication. Git
  history before the December 6, 2026 cleanup still contains account IDs.
- **Decision:**
  - **Access model:**

    | Layer | Identity (Security account — D-014) |
    | --- | --- |
    | Human access | IAM Identity Center |
    | Normal CloudGuard access | `security` permission set → `CloudGuardOperator` |
    | Privileged build workflow | `CloudGuardOperator` → `cloud-secops-lab-packer-execution-role` |
    | Bootstrap administration | `security-admin` permission set (AdministratorAccess in Security) — deliberate, one-off use only |

  - **`cloud-secops-lab-packer-execution-role`** (new, in
    [terraform/packer-build/packer-execution-role.tf](../terraform/packer-build/packer-execution-role.tf))
    is the identity `packer build` assumes. Its **trust policy** uses the AWS-recommended
    resilient Identity Center pattern: `Principal` = `arn:aws:iam::<account>:root` (account
    from `data.aws_caller_identity.current.account_id`) with a `Condition ArnLike` on
    `aws:PrincipalArn` matching
    `…:role/aws-reserved/sso.amazonaws.com/<identity_center_region>/AWSReservedSSO_<operator_permission_set_name>_*`.
    The generated suffix is **never hard-coded**; the account ID is **discovered at apply
    time** (no account ID in source); `identity_center_region` and
    `operator_permission_set_name` are Terraform variables (defaults `us-east-2` /
    `CloudGuardOperator`). It does **not** trust arbitrary users, `AdministratorAccess`, all
    account roles, or external accounts.
  - Its **inline permission policy** is derived from the actual `amazon-ebs` config
    ([packer/wazuh-ami.pkr.hcl](../packer/wazuh-ami.pkr.hcl)) — EC2 discovery, one-builder
    lifecycle, EBS-AMI creation, a temporary SSH key pair, `iam:PassRole` **only** on
    `cloud-secops-lab-packer-build-ssm-role` (`iam:PassedToService = ec2.amazonaws.com`),
    `iam:GetInstanceProfile` on the builder profile, SSM SSH-session actions, and — added
    for **D-015** — `ec2:ModifyImageAttribute` + `ec2:ModifySnapshotAttribute` on this
    region's `image/*` and `snapshot/*`, used for the launch-permission share to Lab.
    **Correction (2026-12-06):** these two actions have no conditions and apply to every
    image and snapshot in the account and region. IAM therefore does not prevent the role
    from making an image or snapshot public or sharing it with another account. Only the
    Packer configuration limits the share to `var.lab_account_id`. The EC2 lifecycle
    actions (`RunInstances`, `StopInstances`, `TerminateInstances`, `CreateImage`, key
    pair, and `CreateTags`) are also granted on `*` without conditions. Planned fix,
    tracked for Phase 2A.3: add tag conditions to these statements and enable account-level
    AMI and EBS snapshot block-public-access. The code and account-setting changes are
    separate authorized tasks. **Not** granted: `ec2:*`, security-group
    create/modify/authorize, spot/fleet, KMS, ECR/S3 application access, Security
    Hub/GuardDuty, Terraform-management, AMI copy/deregister, or IAM role create/delete.
    The full action list is in
    [terraform/packer-build/packer-execution-role.tf](../terraform/packer-build/packer-execution-role.tf).
  - **The builder instance role** (`cloud-secops-lab-packer-build-ssm-role`,
    `AmazonSSMManagedInstanceCore` only) stays **separate** from the execution role.
  - **Packer wiring:** `packer/wazuh-ami.pkr.hcl` has an `assume_role` block referencing
    `var.packer_execution_role_arn`, which is **required and has no default** — the operator
    supplies it from the Terraform output
    (`PKR_VAR_packer_execution_role_arn="$(terraform -chdir=terraform/packer-build output -raw packer_execution_role_arn)"`).
    Base credentials come from the operator's Security-account profile
    (`AWS_PROFILE=security` / active SSO session for the `security` permission set). A second
    required var, `lab_account_id`, carries the Lab account id for the AMI share (D-015). No
    keys, secrets, usernames, or account IDs are embedded.
- **Bootstrap boundary:** the execution role has **no** permission to create or modify its
  own IAM role, or the build VPC / subnet / IGW / SG / route table. `terraform apply` of
  `terraform/packer-build/` (which creates all of that, including the execution role) is
  bootstrap infrastructure and may be run deliberately with the `security-admin` permission
  set (AdministratorAccess in the Security account — D-014). After that, normal Packer
  execution uses the dedicated role. This task does **not** create a general
  Terraform-execution role.
- **Consequences:** Implemented / **AWS-applied** / **validated by a successful build**.
  The first build reached the SSM tunnel and showed Packer's `session_manager` interface
  opens the tunnel with **`AWS-StartPortForwardingSession`** (not `AWS-StartSSHSession`);
  `ssm:StartSession` now allows that document (both are kept, scoped to the builder instance
  + the two named documents). A subsequent build ran end-to-end through the assumed role and
  produced a validated AMI. If the Packer config later changes (new source options, new
  interface), re-derive: add only the specific denied action per real `AccessDenied` — never
  widen to `ssm:*` / `ec2:*` / all documents.
- **Plugin pin (2026-12-07):** the Packer amazon plugin is pinned to exactly `1.8.2`
  (HCSEC-2026-64). See [CURRENT_STATE](CURRENT_STATE.md#hcsec-2026-64-response-2026-12-07).
- **Evidence:**
  [terraform/packer-build/packer-execution-role.tf](../terraform/packer-build/packer-execution-role.tf),
  [terraform/packer-build/variables.tf](../terraform/packer-build/variables.tf),
  [packer/build-identity.pkr.hcl](../packer/build-identity.pkr.hcl),
  [packer/wazuh-ami.pkr.hcl](../packer/wazuh-ami.pkr.hcl).

---

## D-014 — Adopt the three-account model (Management / Security / Lab)

- **Status:** Superseded by **D-020** as the target account model (2026-12-06).
  Originally accepted on 2026-09-08 and superseded **D-007**. Retained as the Phase 1 record.
- **Context:** The charter always described a Management / Security / Lab account model as
  the target. That model is now real: the three accounts exist under AWS Organizations, and
  IAM Identity Center (in Management) provisions permission sets into each. CloudGuard has
  outgrown the single-account placement — the persistent Packer build infrastructure and a
  validated base AMI currently sit in the Management account, which is the wrong home for
  workload/security tooling.
- **Decision — component placement:**

  | Account | Owns |
  | --- | --- |
  | **Management** | AWS Organizations, IAM Identity Center, billing / cost / governance. **No** normal workload or security tooling after migration. (The legacy Packer stack was retired. The historical AMI and its snapshot remain available for rollback.) |
  | **Security** | Persistent Packer build infrastructure (`terraform/packer-build/`) and the Packer execution role; **owner of the golden Wazuh AMI**; persistent Wazuh artifact layer (`terraform/wazuh-artifacts/` — ECR + S3, D-016); future centralized security tooling (CloudTrail, Security Hub, GuardDuty, ingestion + response pipelines, central logging). |
  | **Lab** | Disposable Wazuh runtime (`terraform/wazuh-project/`); security-test workloads and Wazuh agents; SprintOps Tracker dev/test. |

- **Decision — access model (IAM Identity Center permission sets):**

  | Account | Permission sets |
  | --- | --- |
  | Management | `cloudguard-admin` → AdministratorAccess |
  | Security | `security-admin` → AdministratorAccess · `security` → `CloudGuardOperator` |
  | Lab | `lab-admin` → AdministratorAccess · `lab` → `LabOperator` |

  Routine Packer runs use `security`; bootstrap/`terraform apply` of the Security roots uses
  `security-admin`; the Lab runtime uses `lab-admin` (or a dedicated runtime execution role
  later).
- **Decision — Terraform code stays account-agnostic.** The Terraform code contains no
  account IDs. Account IDs come from variables or the Git-ignored local `.env.local`, and
  the documentation does not include them. The known exception is `wazuh/images.json`.
  Git history before the December 6, 2026 cleanup still contains account IDs. Each
  root discovers its account at apply time (`data.aws_caller_identity`); "which account"
  is chosen entirely by which profile/permission set runs the apply. The one genuine
  cross-account value — the Lab account ID for AMI sharing — is an explicit required Packer
  variable with no default (`PKR_VAR_lab_account_id`), documented as non-secret account
  metadata (**D-015**).
- **Migration sequence:**
  1. Apply `terraform/packer-build/` in **Security** (`security-admin`). — **Done** (operator-reported, 2026-09-16)
  2. Build and validate a **new** Security-owned base AMI (`security`, Packer assumes the
     execution role). — **Done** (operator-reported)
  3. Share that AMI to **Lab** by launch permission (**D-015**). — **Done** (operator-reported)
  4. Confirm Lab can launch the shared AMI (and SSM smoke test). — **Done** (operator-reported)
  5. Retire the legacy Packer build infrastructure in **Management**. — **Done and live verified on 2026-11-22**
  6. Apply `terraform/wazuh-runtime-identity/` in **Lab** (`lab-admin`). — **Done and live verified on 2026-11-22** (D-018)
  7. Apply `terraform/wazuh-artifacts/` in **Security** (`security-admin`) with the Lab role ARN. — **Done and live verified on 2026-11-22**
  8. Complete B3 (artifact set + S3 publish) and B2 (ECR image mirror). — Published and verified on 2026-11-30
  9. Deploy the disposable Wazuh runtime in **Lab**. — Deployed, validated, and torn down on 2026-12-03.
     [Runtime lifecycle evidence](CURRENT_STATE.md#december-3-lab-runtime-teardown-results)
- **Deployment evidence (2026-11-22).** The authorized Management destroy removed all
  12 resources from the `default` workspace. The historical AMI `ami-0b1bf8942dfc0daf1`
  and snapshot `snap-06190f206958fd70a` were retained. The Security `security` workspace
  still tracks 12 live resources. The Security AMI `ami-0c65176e77736e736` is available
  and visible to Lab. The original Security bake and Lab launch and SSM smoke test remain
  operator-reported. See [CURRENT_STATE.md](CURRENT_STATE.md) for verification details.
- **Original consequences:** [ARCHITECTURE.md](ARCHITECTURE.md) target account model moves from
  Planned to Accepted (migration pending). [PROJECT_CHARTER.md](PROJECT_CHARTER.md) target
  account model is updated. The multi-account transition is now Phase 1 work, tracked in
  [CURRENT_STATE.md](CURRENT_STATE.md) and [ROADMAP.md](ROADMAP.md). D-007's open decision is
  closed.

---

## D-015 — Golden AMI owned by Security, shared to Lab by launch permission

- **Status:** Accepted (2026-09-08)
- **Context:** The base AMI is built in the Security account (D-014). The disposable Wazuh
  runtime runs in the Lab account and must launch from that AMI. The options were: (a) copy
  the AMI into Lab, (b) make the AMI public, (c) share launch permission with the specific
  Lab account.
- **Decision:**
  - Security owns the private AMI and grants launch permission explicitly to Lab.
    Packer also grants Lab direct access to the backing snapshot. Both grants are scoped
    to the Lab account, and Security retains ownership.
  - Packer's `amazon-ebs` configuration sets `ami_users = [var.lab_account_id]` and
    `snapshot_users = [var.lab_account_id]`. The latter is a separate
    `createVolumePermission` grant. EC2 supplies access to the referenced snapshot during
    shared AMI launch. [Packer configuration](../packer/wazuh-ami.pkr.hcl) ·
    [AWS AMI sharing behavior](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/sharingamis-explicit.html)
  - `lab_account_id` is a **required Packer variable with no default**
    ([packer/ami-sharing.pkr.hcl](../packer/ami-sharing.pkr.hcl)), supplied via
    `PKR_VAR_lab_account_id`. It is **non-secret account metadata** (a 12-digit account
    number). Operators set it from `CLOUDGUARD_LAB_ACCOUNT_ID` in the Git-ignored local
    `.env.local`. The Packer files and documentation do not contain it. Git history before the
    December 6, 2026 cleanup still contains account IDs. The known exception in current
    source is `wazuh/images.json`, which contains the Security account ID.
  - A Terraform-managed `aws_ami_launch_permission` step was **rejected**: it would have to
    reference a Packer-built AMI id, coupling Terraform state to a Packer artifact — the
    fragile coupling the design avoids. Packer already owns the AMI lifecycle, so the share
    belongs there.
  - The Packer execution role (D-013) gains exactly two narrowly scoped actions —
    `ec2:ModifyImageAttribute` and `ec2:ModifySnapshotAttribute` on this region's
    `image/*` / `snapshot/*`. They are the whole sharing mechanism, and they do not allow
    copying. **Correction (2026-12-06):** they are not scoped to one image or to the Lab
    account. The role could make any image or snapshot in the region public or share it
    elsewhere. The Packer configuration, not IAM, restricts the share to Lab. Planned fix,
    tracked for Phase 2A.3: tag conditions plus account-level AMI and EBS snapshot
    block-public-access (see D-013). No code was changed by this correction.
- **EBS snapshot / KMS implications:**
  - The deployed AMI uses an unencrypted backing snapshot. Lab has AMI launch permission,
    and the current share has no KMS key dependency.
  - **If boot-volume encryption is added later**, cross-account launch additionally requires
    a **customer-managed KMS key** shared with the Lab account (the default `aws/ebs` key
    **cannot** be shared). Introducing that CMK is **deferred** — out of scope here, and not
    added unless/until boot encryption is adopted.
- **Consequences:** `packer build` in Security now needs `PKR_VAR_lab_account_id` set (and
  `packer validate` needs any 12-digit value). The Security build has since used the two
  share actions. The bake is operator-reported. AWS reads on November 22, 2026 verified
  the Lab launch permission and the snapshot share. No additional IAM action was recorded
  as needed. If a future change produces an `AccessDenied`, add **only** the denied action,
  per the D-013 rule. Evidence:
  [packer/wazuh-ami.pkr.hcl](../packer/wazuh-ami.pkr.hcl),
  [packer/ami-sharing.pkr.hcl](../packer/ami-sharing.pkr.hcl),
  [terraform/packer-build/packer-execution-role.tf](../terraform/packer-build/packer-execution-role.tf).
  **Added 2026-12-07:** Don't enable account-level EBS default encryption in Security until
  a customer-managed KMS key design exists. Default encryption uses the AWS-managed EBS key,
  and snapshots encrypted with that key can't be shared to Lab, so it would break the AMI
  share. Default encryption in Lab is compatible.

---

## D-016 — Persistent Wazuh artifact infrastructure is its own Terraform root in Security

- **Status:** Accepted (2026-09-08)
- **Resolves:** the former open decision "does the artifact/bootstrap infrastructure need a
  separate Terraform lifecycle/state from the ephemeral runtime?" (**yes**), and narrows the
  artifact-persistence-vs-`terraform destroy` question — see
  [CURRENT_STATE.md](CURRENT_STATE.md) → Open decisions.
- **Context:** The ECR repositories and the S3 artifact bucket were defined inside
  `terraform/wazuh-project/` — the same root/state as the disposable VPC/EC2 — so a plain
  `terraform destroy` of a validation session would take the registry and bucket (and any
  images/artifacts) with it. They are also now Security-account-owned (D-014) while the
  runtime is Lab-account-owned, so they cannot stay in the same root.
- **Decision:**
  - A **third Terraform root**, [terraform/wazuh-artifacts/](../terraform/wazuh-artifacts/),
    owns the **persistent** artifact layer in the **Security** account: the three private
    ECR repositories (`wazuh-manager` / `wazuh-indexer` / `wazuh-dashboard`, `IMMUTABLE`
    tags, scan-on-push) and the S3 artifact/config bucket (block-public-access, SSE-S3,
    bucket policy denying non-TLS — D-010). Tags: `Project = cloud-secops-lab`,
    `Purpose = wazuh-artifacts`. Region `us-east-2`. Separate state from
    `terraform/wazuh-project/`.
  - This root is **persistent** — it is **not** part of the runtime
    deploy → test → validate → destroy cycle (like `terraform/packer-build/`, D-012).
  - **Scope is the persistent infrastructure only.** It deliberately does **not** contain
    the B2 image-mirror workflow, the B3 Wazuh Compose/config artifact set, certificate
    generation, runtime bootstrap, runtime EC2, or any Security Hub / EventBridge wiring.
  - The **legacy** `ecr.tf` / `storage.tf` in `terraform/wazuh-project/` are **removed**
    (superseded by this root — see **D-017**). An unrelated stash ("preserve ecr comment
    changes") still modifies the now-deleted `ecr.tf`; it was left untouched (not popped,
    applied, or dropped) — popping it later will conflict on a deleted file, which is
    expected. See [CURRENT_STATE.md](CURRENT_STATE.md).
  - The ECR pull policies and S3 prefix read policy for the Lab runtime were applied and
    verified with the Security stack on November 22, 2026. See D-018 for the single-apply
    dependency order and [CURRENT_STATE.md](CURRENT_STATE.md) for live evidence.
- **Relationship to D-008:** the third root is justified by the same materially-different
  lifecycle argument as D-012, plus cross-account ownership. Not speculative abstraction.
- **Consequences:** the runbook gains a "apply `terraform/wazuh-artifacts/` in Security"
  step. `terraform/wazuh-project/` no longer owns the ECR/S3 resources it used to — see
  **D-017**. Evidence: [terraform/wazuh-artifacts/](../terraform/wazuh-artifacts/).

---

## D-017 — Lab consumes Security-owned ECR/S3 via explicit variables + narrow resource-based cross-account grants

- **Status:** Accepted (2026-09-16); **IAM ownership and apply ordering revised by D-018**
  (same day) — the Lab EC2 role moved out of `terraform/wazuh-project/` into a new
  persistent root, and the two-pass apply this entry describes is **no longer the design**.
  This entry is kept for the record of *why* explicit variables replace resource ownership
  and *why* `data.aws_caller_identity` is avoided — both of those points still hold. Read
  D-018 for the current apply order and IAM ownership.
- **Context:** D-016 moved the persistent ECR repositories and S3 bucket to
  `terraform/wazuh-artifacts/` in **Security**, but left the original resource definitions in
  `terraform/wazuh-project/` (Lab) untouched, and left cross-account pull/read access
  unimplemented. Two problems needed closing: (1) `terraform/wazuh-project/` still *owned*
  (would re-create) ECR repos and a bucket it should only *consume*; (2) even with the
  resources correctly owned by Security, cross-account access requires an explicit grant on
  **both** sides (the caller's identity-based policy AND the resource's resource-based
  policy) — neither existed.
- **Decision — `terraform/wazuh-project/` no longer owns these resources:**
  - `ecr.tf` and `storage.tf` (and the `aws_s3_bucket_public_access_block` /
    `aws_s3_bucket_server_side_encryption_configuration` resources in the latter) are
    **removed** from this root.
  - Three explicit, required (no-default) variables replace them:
    `wazuh_ecr_registry` (string — the Security ECR registry hostname, format-validated),
    `wazuh_ecr_repository_arns` (map(string), exactly 3 entries — the Security repository
    ARNs), `wazuh_artifact_bucket_name` (string — the Security bucket name). Each is sourced
    from the corresponding `terraform/wazuh-artifacts/` output; **none is discovered via
    `data.aws_caller_identity`**, which would resolve to Lab's own account, not Security's.
  - The former runtime `roles.tf` scoped its ECR-pull and S3-read identity policies
    using these variables (`values(var.wazuh_ecr_repository_arns)`,
    `arn:aws:s3:::${var.wazuh_artifact_bucket_name}`) instead of local resource references.
    `ecr:GetAuthorizationToken` uses `Resource = "*"` because that action has no
    repository-level resource type. The image-pull actions are independently scoped to the
    three Security repositories. [AWS ECR authorization reference](https://docs.aws.amazon.com/service-authorization/latest/reference/list_ecr.html)
  - ~~A new output, `wazuh_runtime_role_arn`, exposes the Lab EC2 role's ARN~~ — **superseded
    by D-018**: this root no longer creates that role at all, so it has no such output any
    more (see D-018 for where the role lives now).
- ~~**Decision — narrow, conditional cross-account grants in `terraform/wazuh-artifacts/`**~~
  **— superseded by D-018.** The original design gated the grant on an optional, default-null
  `lab_runtime_role_arn` and required re-applying `terraform/wazuh-artifacts/` after
  `terraform/wazuh-project/` created the role (a **two-pass apply** with a circular
  dependency between the two roots). D-018 replaced this with a required variable and a
  single, unconditional grant — read that entry for the current mechanism.
- **Rejected alternative (at the time):** deriving the ECR ARNs / registry from a
  `security_account_id` variable plus the repo-naming convention already used in
  `terraform/wazuh-artifacts/ecr.tf`. Rejected for *this* direction (Lab consuming Security's
  outputs) because passing the real outputs is more explicit and cannot silently drift — that
  reasoning still holds for `wazuh_ecr_registry` / `wazuh_artifact_bucket_name`. D-018 later
  accepted the same deterministic-construction pattern for a *different* purpose (breaking
  the circular dependency in the other direction) — see that entry for why the trade-off
  differs there.
- **AMI boundary unaffected.** No Wazuh application state was added to
  [packer/scripts/install-wazuh-base.sh](../packer/scripts/install-wazuh-base.sh) or
  `packer/wazuh-ami.pkr.hcl`; D-011 still holds.
- **Consequences (as later amended by D-018):** `terraform/wazuh-project/` requires
  `wazuh_ecr_registry` and `wazuh_artifact_bucket_name` (no longer
  `wazuh_ecr_repository_arns` — that scoping moved to the identity root) on every apply.
  **Applied and validated.** The Lab runtime consumed these inputs in the December 3, 2026
  deploy, validation, and teardown (see
  [CURRENT_STATE.md](CURRENT_STATE.md#december-3-lab-runtime-deployment)). Evidence:
  [terraform/wazuh-project/variables.tf](../terraform/wazuh-project/variables.tf),
  [terraform/wazuh-project/outputs.tf](../terraform/wazuh-project/outputs.tf),
  [terraform/wazuh-artifacts/variables.tf](../terraform/wazuh-artifacts/variables.tf),
  [terraform/wazuh-artifacts/ecr.tf](../terraform/wazuh-artifacts/ecr.tf),
  [terraform/wazuh-artifacts/storage.tf](../terraform/wazuh-artifacts/storage.tf),
  [terraform/wazuh-artifacts/outputs.tf](../terraform/wazuh-artifacts/outputs.tf).

---

## D-018 — Break the wazuh-artifacts ↔ wazuh-project circular dependency with a persistent Lab identity root

- **Status:** Accepted (2026-09-16)
- **Context:** D-017 left a genuine circular Terraform dependency: `terraform/wazuh-artifacts/`
  (Security) needed the Lab runtime role's ARN to grant it cross-account access, but that
  role was created by `terraform/wazuh-project/` (Lab), which in turn needed
  `terraform/wazuh-artifacts/`'s outputs (registry, bucket) to configure the runtime. Neither
  root could be applied first without the other having already run — hence the two-pass
  apply D-017 described (apply artifacts → apply runtime → re-apply artifacts). This is not
  an acceptable long-term shape: it is fragile (any redeploy of the disposable runtime that
  recreates the role invalidates the grant until re-applied) and it obscures the real
  dependency direction.
- **Decision — split the IAM identity into its own persistent root:**
  - A **fourth Terraform root**, [terraform/wazuh-runtime-identity/](../terraform/wazuh-runtime-identity/),
    owns the Wazuh EC2's `aws_iam_role` and `aws_iam_instance_profile` — moved out of
    `terraform/wazuh-project/`, which no longer creates any IAM role (**do not duplicate the
    role in both places**).
  - It is **persistent**, applied in the **Lab** account, and — unlike the disposable
    runtime — is **not** part of the deploy → test → validate → destroy cycle (D-006): the
    identity, and Security's grant to it, survive redeploying the disposable runtime.
  - Its own least-privilege ECR-pull / S3-read inline policy is built **deterministically**
    from an explicit, required, format-validated `security_account_id` variable (the same
    kind of non-secret, explicit account-id pattern already used as `lab_account_id` for the
    AMI share, D-015) plus the **known, shared naming convention** already fixed in
    `terraform/wazuh-artifacts/ecr.tf` / `storage.tf` (`"${project_name}/<repo>"` for ECR
    repos, `"${project_name}-artifacts-${account_id}"` for the bucket) — **not** from a live
    `terraform/wazuh-artifacts/` output. This is the one deliberate exception to D-017's
    "pass real outputs, don't derive from naming convention" preference: deriving is the
    only way to give this root zero Terraform dependency on `wazuh-artifacts`, which is the
    entire point. The coupling is explicit, commented in both roots' code, and scoped to
    exactly 3 repository names + 1 bucket-naming pattern — a small, reviewable surface.
- **Decision — accepted dependency order (one-directional):**

  ```
  1. terraform/wazuh-runtime-identity/   (Lab, persistent)     — creates the role + profile
  2. terraform/wazuh-artifacts/          (Security, persistent) — grants that role ARN
                                                                    cross-account access,
                                                                    single apply, no re-apply
  3. terraform/wazuh-project/            (Lab, disposable)      — consumes both: the
                                                                    instance profile (root 1)
                                                                    and the registry/bucket
                                                                    (root 2)
  ```

  No root depends on one applied *after* it. `terraform/wazuh-artifacts/`'s
  `lab_runtime_role_arn` variable is now **required, no default** (it is always safe to
  require — the role always exists by the time this root is applied) and its
  `aws_ecr_repository_policy` / `aws_s3_bucket_policy` Lab-read statements are now
  **unconditional** (no more `var.lab_runtime_role_arn != null ? ... : ...`).
- **Decision — `terraform/wazuh-project/` consumes, never creates, the identity:** a new
  required variable, `wazuh_runtime_instance_profile_name` (from
  `terraform/wazuh-runtime-identity/` output `wazuh_runtime_instance_profile_name`), is used
  directly as `aws_instance.wazuh`'s `iam_instance_profile`. The `wazuh_ecr_repository_arns`
  variable D-017 added to this root is **removed** — no longer needed here, since this root
  creates no IAM policy any more.
- **Rejected alternative:** keep the role in `terraform/wazuh-project/` and have
  `terraform/wazuh-artifacts/` construct its ARN deterministically too (skip the identity
  root entirely). Rejected because the role would still be re-created (and briefly not exist)
  on every disposable-runtime redeploy, so `terraform/wazuh-artifacts/`'s grant would still
  need to reference a role whose lifecycle it doesn't control — the *dependency* would be
  one-directional but the *identity's lifecycle* would still be wrong (tied to disposable
  infrastructure). Separating it into its own persistent root fixes both problems at once.
- **Least privilege preserved.** No permission was broadened to make this work: the ECR-pull
  and S3-read grants are exactly as narrow as under D-017 (3 named repos, one bucket prefix),
  just computed differently and owned by a different root.
- **AMI boundary unaffected.** No Wazuh application state was added to
  [packer/scripts/install-wazuh-base.sh](../packer/scripts/install-wazuh-base.sh) or
  `packer/wazuh-ami.pkr.hcl`; D-011 still holds. Wazuh stays pinned to **4.14.7** (D-009).
- **Consequences:** one more persistent root to track (justified per D-008/D-012/D-016 by a
  materially different lifecycle — identity outlives the disposable runtime). RUNBOOK.md's
  migration section is rewritten to the 3-step order above; no step re-applies a root it
  already applied. **Applied and validated.** Applies under this decision:
  `terraform/wazuh-runtime-identity/` in Lab and `terraform/wazuh-artifacts/` in Security
  (both on November 22, 2026), then the runtime in Lab (deployed, validated, and torn down
  on December 3, 2026). See the deployment evidence below and
  [CURRENT_STATE.md](CURRENT_STATE.md#december-3-lab-runtime-teardown-results). Evidence: [terraform/wazuh-runtime-identity/](../terraform/wazuh-runtime-identity/),
  [terraform/wazuh-artifacts/variables.tf](../terraform/wazuh-artifacts/variables.tf),
  [terraform/wazuh-artifacts/ecr.tf](../terraform/wazuh-artifacts/ecr.tf),
  [terraform/wazuh-artifacts/storage.tf](../terraform/wazuh-artifacts/storage.tf),
  [terraform/wazuh-project/variables.tf](../terraform/wazuh-project/variables.tf),
  [terraform/wazuh-project/ec2.tf](../terraform/wazuh-project/ec2.tf).

---

**Deployment evidence (2026-11-22).** The Lab `default` workspace applied five IAM
resources in `terraform/wazuh-runtime-identity/`. AWS and Terraform state agree on the
role, instance profile, trust, and policy attachments. The verified role ARN in
[CURRENT_STATE.md](CURRENT_STATE.md) was used for the Security artifact apply. All ten
Security resources and the Lab-only ECR pull and S3 prefix grants match live AWS. The
repositories and bucket contain the verified B2/B3 artifacts.

## D-019 — Wazuh runtime EC2 hardening: dedicated SG, encrypted gp3 root volume, IMDSv2, outputs

- **Status:** Accepted (2026-09-16)
- **Context:** the Phase 1 completion gaps tracked in [CURRENT_STATE.md](CURRENT_STATE.md)
  included: the Wazuh EC2 had no dedicated security group (so it would have used the VPC's
  default SG), no explicit root volume (AMI default size/type, not necessarily encrypted by
  policy), no IMDSv2 enforcement, and no useful Terraform outputs.
- **Decision:**
  - **Dedicated security group** ([terraform/wazuh-project/security.tf](../terraform/wazuh-project/security.tf)):
    **zero ingress** rules (administration is SSM-only, D-001 — the SSM agent initiates
    outbound; no inbound rule is needed). Egress limited to exactly two purposes: HTTPS to
    the VPC interface endpoints via an SG-to-SG rule referencing
    `aws_security_group.vpc_endpoints`, and HTTPS to the S3 gateway endpoint via its prefix
    list (`aws_vpc_endpoint.s3_gateway.prefix_list_id`) — gateway endpoints have no ENI/SG,
    so a prefix-list rule is the correct mechanism, not a CIDR or SG rule. No `0.0.0.0/0`
    egress; this VPC has no IGW/NAT (D-002) so nothing else is reachable anyway, but the
    explicit scoping documents intent.
  - **No public IP:** `associate_public_ip_address = false` set explicitly on the instance
    (the subnet already defaults to no auto-assigned public IPs; this makes the intent
    explicit rather than implicit).
  - **IMDSv2 required:** `metadata_options { http_tokens = "required", http_put_response_hop_limit = 1 }`,
    matching the pattern already used for the Packer builder
    ([packer/wazuh-ami.pkr.hcl](../packer/wazuh-ami.pkr.hcl)).
  - **Encrypted gp3 root volume:** `root_block_device { volume_type = "gp3", volume_size = 50, encrypted = true }`.
    50 GB is a reference size (manager + indexer), not a hard requirement — the historical
    ~50 GB note in [ARCHITECTURE.md](ARCHITECTURE.md) is now backed by an explicit block
    instead of relying on the AMI's default size. Encryption uses the default AWS-managed
    key — no CMK introduced (matches the D-015 EBS/KMS deferral: no customer-managed key
    until there is a concrete reason).
  - **Outputs:** [terraform/wazuh-project/outputs.tf](../terraform/wazuh-project/outputs.tf)
    now exposes `instance_id`, `ssm_start_session_command` (ready to paste), and
    `security_group_id`.
- **Consequences:** closes the "EC2 hardening" and "useful runtime outputs" Phase 1
  completion gaps in [CURRENT_STATE.md](CURRENT_STATE.md). Root volume sizing remains a
  judgment call to revisit once real indexer storage behavior is observed.
  The December 3, 2026 runtime used these controls and passed deployment, validation,
  and runtime-only teardown. [Lab teardown evidence](CURRENT_STATE.md#december-3-lab-runtime-teardown-results)

---

## D-020 — Adopt the six-account CloudGuard platform

- **Status:** Accepted (2026-12-06). Supersedes **D-014** as the target account model.
- **Context:** CloudGuard now serves as an engineering portfolio and a reusable,
  security-first AWS foundation for real workloads.
- **Decision:** Retain Management for Organizations, billing, governance, and IAM Identity
  Center, Security for centralized security and shared artifacts, and Lab for isolated
  research, controlled testing, and Wazuh. Add Development for application and IaC work,
  QA for validation and release qualification, and Production for live workloads. The
  initial production scope is at most two low-traffic websites comparable to Chillstepdudes.
- **Rationale:** Separate testing and releases from production and central security,
  with distinct roles and evidence at each environment boundary.
- **Consequences:** Existing Phase 1 placements, dependencies, and validated runbook
  remain in effect. The three workload accounts await provisioning. The exact OU hierarchy,
  account placement sequence, delegation, and guardrails await discovery and review.
  [Target account model](ARCHITECTURE.md#21-six-account-model). The OU structure and
  account placement are now decided in
  [D-023](#d-023--organization-ou-structure-and-workload-placement).

---

## D-021 — Separate persistent and temporary infrastructure

- **Status:** Accepted (2026-12-06). Supersedes **D-006** as the platform-wide lifecycle.
- **Decision:** Keep organizational governance, IAM, shared security artifacts and build
  resources, centralized logs and retained data, required production monitoring, and
  production workloads persistent. Recreate Wazuh runtime and Lab experiments on demand.
  Use temporary Development and QA infrastructure where practical.
- **Rationale:** Maintain continuous production security and operational continuity while
  controlling the cost of test and research resources.
- **Consequences:** Retain ownership and state boundaries and prefer on-demand services
  where requirements permit. Lab teardown is limited to the reviewed runtime root and
  preserves governance, production, and persistent shared services, including Lab IAM.
  State backend and recovery are Phase 2A design work. D-012, D-016, and D-018 retain
  the existing Phase 1 root ownership and sequencing.

---

## D-022 — Adopt hybrid security monitoring and investigate Security Lake

- **Status:** Accepted (2026-12-06) for the hybrid direction. Data path selection is open.
- **Decision:** Use AWS-native services for continuous production monitoring, with
  Security Hub authoritative for AWS findings (D-003). Keep Wazuh for endpoint security,
  detection engineering, investigation, and experimentation. Use centralized logging
  and on-demand Athena analytics, with OCSF where appropriate. Compare Security Lake
  with the established EventBridge → Firehose → S3 → SQS → Wazuh design before selecting
  the integration path.
- **Rationale:** Preserve native finding authority and continuous monitoring while
  retaining a private, on-demand analyst platform and evaluating the cost and fit of
  managed normalization and delivery.
- **Consequences:** Security Lake remains a feasibility candidate. A separate OpenSearch
  deployment needs a concrete requirement. Production remediation must be explicitly
  authorized, narrowly scoped, auditable, and validated in Lab or QA. D-004 continues
  to govern selective response. [Security data and response paths](ARCHITECTURE.md#24-planned-security-data-and-response-paths)

---

## D-023 — Organization OU structure and workload placement

- **Status:** Accepted (2026-12-07). Phase 2A.2 decision. It builds on D-020 and the
  [2A.1 discovery](CURRENT_STATE.md#phase-2a1-read-only-discovery-december-7).
- **Context:** Discovery found no OUs and no enabled policy types. Management, Security, and
  Lab sit directly under the root. The Management account also hosts live workloads.
- **Decision:**
  - **OU tree.** Adopt the charter's candidate hierarchy exactly:
    - Security OU: the Security account
    - Sandbox OU: the Lab account
    - Workloads OU, containing:
      - NonProduction OU: the Development and QA accounts
      - Production OU: the Production account

    The Management account stays at the root. No other OUs for now.
  - **SCP inheritance.** Enabling the SCP policy type attaches AWS's `FullAWSAccess` at the
    root and on every OU and account. That attachment stays in place. Baseline guardrails
    are added as additional deny-style SCPs.
  - **SCP pilot target.** The Sandbox OU (Lab). No extra test account is created for the
    pilot.
  - **Workload placement.**
    - The Chillstepdudes website, currently live in the Management account, moves to
      Production.
    - SprintOps moves to Development.
    - Until each migration is complete, the Management-hosted workload is a recorded
      exception.
    - No new workloads go in Management.
  - **Account naming.** Renaming the Management account (currently "root-techie") to a
    logical name is optional and cosmetic.
- **Rationale:**
  - The candidate tree separates security, research, and the release path.
  - Keeping `FullAWSAccess` and adding deny-only SCPs makes each guardrail additive and
    reversible.
  - Lab is already isolated and disposable, which makes it the safest pilot scope.
  - SCPs and RCPs never constrain the management account, so workloads there sit outside
    every guardrail.
- **Consequences:**
  - OU creation, the moves of Security and Lab, and SCP enablement happen in 2A.5, after
    the 2A.4 organization trail is recording.
  - The SCP pilot is 2A.7. Development, QA, and Production are created directly into
    their OUs in 2A.8.
  - The workload migrations are Phase 5 work.
  - [OU hierarchy](ARCHITECTURE.md#22-ou-hierarchy-d-023) ·
    [Roadmap](ROADMAP.md#phase-2a--multi-account-governance--identity-engineering)
  - Implemented 2026-12-08; see
    [CURRENT_STATE](CURRENT_STATE.md#phase-2a5-organization-structure-applied-2026-12-0708).

---

## D-024 — Centralized root access and IAM delegated administration

- **Status:** Accepted (2026-12-07). This records and keeps an operator change made on
  2026-11-22.
- **Context:** On 2026-11-22 the operator made three changes, which discovery found
  undocumented:
  - enabled IAM trusted access in AWS Organizations
  - enabled the IAM organization features `RootCredentialsManagement` and `RootSessions`
  - registered the Security account as delegated administrator for `iam.amazonaws.com`
- **Decision:**
  - **Keep the configuration.** As a consequence, `AdministratorAccess` in Security can
    perform privileged root tasks (`sts:AssumeRoot`) on member accounts, including the
    future Production account. Mitigations:
    - Security `AdministratorAccess` stays assigned to a single group.
    - `sts:AssumeRoot` activity is captured by the D-025 organization trail.
  - **Final break-glass.** The Management root user, which has MFA enabled.
  - **The Management IAM user.** It has MFA enabled and one inactive access key.
    - It remains only until both Management-hosted workloads (D-023) have migrated.
    - It is then retired in favor of IAM Identity Center.
    - Its inactive access key is deleted, and an account password policy is set, in 2A.6.
  - **`OrganizationAccountAccessRole`.** It currently trusts the Management account with no
    condition. 2A.6 decides its posture (keep it with conditions, or remove it) before new
    accounts are provisioned in 2A.8.
- **Rationale:** Centralized root access removes the need for standing member-account root
  credentials. Delegating it to Security keeps routine privileged tasks out of Management.
  The added risk is accepted with group-scoped assignment and trail evidence.
- **Consequences:**
  - 2A.6 verifies member root credential state and tests break-glass rather than enabling
    root access.
  - 2A.12 (delegated IAM administration) starts from the existing delegation to Security.
  - Any change to who holds Security `AdministratorAccess` is a reviewed change.
  - The `OrganizationAccountAccessRole` posture is
    [D-028](#d-028--organizationaccountaccessrole-trust-posture) (Accepted 2026-12-09): keep
    the role, restricted to the Management SSO administrator and a reserved break-glass role.
- **Verified (2026-12-09, 2A.6):** Lab and Security have no standing root credentials; the
  IAM delegated administrator (Security) can open root sessions on member accounts,
  including its own; and break-glass through the Management root user with MFA works
  ([record](CURRENT_STATE.md#phase-2a6-root-access-and-break-glass-applied-2026-12-09)).

---

## D-025 — Minimal organization CloudTrail trail in Phase 2A

- **Status:** Accepted (2026-12-07). Partially pulls Phase 2B forward.
- **Context:** Discovery found no CloudTrail trail logging in any account. The only trail,
  `app-logging` in Management, is stopped. Without a trail, every organization-wide change
  in 2A would leave only 90-day Event History as evidence.
- **Decision:**
  - **Trail.** Create one organization trail from Management:
    - management events (read and write) in all regions
    - no data events, no CloudTrail Insights, and no CloudWatch Logs delivery
    - log file validation on
  - **Destination.** A dedicated log bucket in Security:
    - block public access, versioning, and SSE-S3. A KMS key is a later 2B decision.
    - The bucket policy allows only the CloudTrail service, for this trail
      (`aws:SourceArn`).
  - **Lifecycle.** Expire objects after 365 days.
  - **Old trail.** Remove the stopped Management trail `app-logging` (`us-west-2`) after
    the new trail is verified. First inventory its S3 bucket, KMS key, and CloudWatch log
    group for retention and cost.
  - **Phase 2B ownership.** Phase 2B still owns GuardDuty, Security Hub, Config, data events,
    and the wider telemetry design.
- **Rationale:** Organization-wide changes need durable audit evidence before they happen.
  The first copy of management events carries no CloudTrail charge, so the cost is S3
  storage only.
- **Consequences:**
  - The trail is Phase 2A.4: the first Terraform root on the new state backend, after the
    2A.3 gate.
  - It must be recording before the first OU or policy-type change (2A.5).
  - Phase 2B builds on this trail and bucket instead of creating a second copy of
    management events.
  - Implemented 2026-12-08; see
    [CURRENT_STATE](CURRENT_STATE.md#phase-2a4-organization-trail-applied-2026-12-0708).

---

## D-026 — Per-account Terraform state backends

- **Status:** Accepted (2026-12-07). Phase 2A.3 decision. Bootstrapped in Security, Lab, and
  Management on 2026-12-07.
- **Context:** The four Phase 1 roots keep local state on one workstation. Account selection
  for `packer-build` depended on a Terraform workspace. D-025 and the 2A.5 organization roots
  must not start on local state (2A.3 gate).
- **Decision:**
  - **One state bucket per account**, in `us-east-2`, named `cloudguard-tfstate-<ACCOUNT_ID>`:
    - versioning on. Noncurrent versions expire after 90 days, but the newest 10 noncurrent
      versions are always kept. Expired delete markers are cleaned up.
    - SSE-S3, consistent with D-010. A KMS key is a later decision.
    - all four public access block settings on, and Object Ownership `BucketOwnerEnforced`
    - a bucket policy that denies requests without TLS, and denies object access to every
      principal except that account's `AWSReservedSSO_AdministratorAccess_*` role and the
      reserved deployment-role path `role/cloudguard/deployment/*` for 2A.13. It uses
      `ArnNotLike` on `aws:PrincipalArn`.
    - `prevent_destroy` on the bucket
  - **Lockout recovery.** If the policy ever blocks the administrators, the IAM delegated
    administrator (Security, D-024) runs the centralized-root-access privileged task
    `S3UnlockBucketPolicy` for the affected member account and deletes the bucket policy. The
    Management account's own bucket falls back to the Management root user, the final
    break-glass.
  - **Locking.** S3 native lock files (`use_lockfile = true`), with no DynamoDB table. Roots
    on the backend require Terraform `>= 1.10`. CI and the operator standardize on `1.17.2`
    (`/.terraform-version`).
  - **Key layout.** `<root-name>/terraform.tfstate`, one root per key. Workspaces are no
    longer used to select accounts. Provider account guards do that (2A.3 design).
  - **Partial backend configuration.** Committed code has `backend "s3" {}`. The bucket name
    and other settings come from a Git-ignored `backend.hcl` per root, generated from
    `.env.local`. A `backend.hcl.example` with placeholders is committed.
  - **Bootstrap.** One reusable root, `terraform/bootstrap/state-backend/`, is applied once
    per account with local state. It then moves its own state into the bucket it created
    (`terraform init -migrate-state`, key `bootstrap/state-backend/terraform.tfstate`).
    [Procedure](../terraform/bootstrap/state-backend/README.md)
  - **Order.** Security and Lab first, because they hold the existing Phase 1 roots. Then
    Management, for the D-025 trail and the 2A.5 organization roots. Development, QA, and
    Production get theirs in 2A.8.
  - **Phase 1 migration plan.** This is a separate authorized task.
    - One root at a time, after a fresh encrypted backup.
    - Success means `terraform plan` shows no changes after migration. Keep the local copy
      until that's verified.
    - `packer-build`'s `security` workspace state moves to key `packer-build/terraform.tfstate`.
      The empty Management `default` state is archived, not migrated.
    - Rollback: migrate back to local state from the retained copy.
  - **Recovery drill (planned).** Restore a previous state version from S3 versioning, using
    the Lab `wazuh-project` root, whose state is empty and therefore safe.
  - **Out of scope.** The pre-existing SprintOps state bucket in Management is outside
    CloudGuard. It moves with SprintOps in Phase 5 (D-023).
- **Rationale:**
  - Per-account buckets keep each account's state inside its own trust boundary. A
    compromised or misconfigured account can't read or overwrite another account's state.
  - Native S3 locking removes the DynamoDB table and its cost.
  - Versioning with bounded retention gives point-in-time recovery without unbounded storage.
  - Partial configuration keeps account IDs out of the public repository.
- **Consequences:**
  - `terraform/bootstrap/state-backend/` is a fifth Terraform root, justified by its
    per-account, run-once lifecycle (D-008).
  - Each Phase 1 root needs a `backend "s3" {}` block, a `backend.hcl`, and an account guard
    before migration. Those code changes are designed in
    [2A3-iac-safety-baseline.md](designs/2A3-iac-safety-baseline.md) and applied in a later
    authorized task.
  - Operators must keep `backend.hcl` and `backend.*.hcl` files out of Git (`.gitignore`).
  - Bootstrapped in Security, Lab and Management on 2026-12-07; see
    [CURRENT_STATE](CURRENT_STATE.md#d-026-state-backends-bootstrapped-2026-12-07).
  - Phase 1 root 1, `wazuh-runtime-identity` (Lab), migrated on 2026-12-17 (UTC), with a
    no-change plan; see
    [CURRENT_STATE](CURRENT_STATE.md#phase-1-state-migration-root-1-migrated-and-verified-2026-12-17).
    Terraform 1.17.2 gave the S3 copy a new lineage at serial 1. The migration check is
    therefore content identity with the retained copy, not lineage
    ([RUNBOOK](RUNBOOK.md#phase-1-state-migration)). The decision is unchanged.
  - Phase 1 root 2, `wazuh-project` (Lab), migrated on 2026-12-21 (UTC); see
    [CURRENT_STATE](CURRENT_STATE.md#phase-1-state-migration-root-2-migrated-and-verified-2026-12-21).
    Its state was empty, so Terraform copied nothing and the key has no object yet. The
    success check was the empty-state check (RUNBOOK root 2 step 4b), not a no-change plan.
    The recovery drill on this root has to write the first state version itself. The
    decision is unchanged.
  - Phase 1 roots 3 and 4, `wazuh-artifacts` and `packer-build` (Security), migrated on
    2026-12-21 PT (2026-12-22 UTC), from one code PR, in one session after one backup, each
    with a no-change plan; see
    [CURRENT_STATE](CURRENT_STATE.md#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21).
    Root 4 first promoted its `security` workspace state to the default workspace, and
    archived the empty Management `default` state and its two backups without migrating
    them, as decided above
    ([RUNBOOK](RUNBOOK.md#roots-3-and-4--the-security-roots-one-pr-and-one-session)). With
    them, all four Phase 1 roots are on the D-026 backends. The decision is unchanged.
  - The encrypted manual backups that each migration needs are stored in Security's state
    bucket under `manual-backups/`
    ([D-030](#d-030--encrypted-manual-state-backups-in-securitys-state-bucket)).

---

## D-027 — Organization management boundary

- **Status:** Accepted (2026-12-08). Phase 2A.5 decision. It builds on D-023, D-024, D-025,
  and D-026.
- **Context:**
  - 2A.5 creates the D-023 OUs and moves the existing Security and Lab accounts into them.
  - The Terraform resource `aws_organizations_organization` holds the organization's
    `aws_service_access_principals`, `enabled_policy_types`, and `feature_set` as complete
    lists. Terraform disables anything missing from those lists.
  - Three trusted principals carry live dependencies: `sso.amazonaws.com` (IAM Identity
    Center), `iam.amazonaws.com` (IAM delegated administration and centralized root
    access, D-024), and `cloudtrail.amazonaws.com` (the organization trail, D-025).
- **Decision:**
  - **Terraform manages the OUs and the OU placement of member accounts**, in one Management
    root, `terraform/organization/structure/`, on the D-026 backend (key
    `organization/structure/terraform.tfstate`).
  - **`aws_organizations_organization` is not managed by Terraform.** It is read only
    through its data source. Organization-wide toggles (trusted service access, enabled
    policy types, and the feature set) change only through reviewed, recorded CLI steps in
    the RUNBOOK. The 2A.5 SCP policy type enablement is the first such step under this
    decision.
  - **Existing member accounts are imported, not created.**
    - Each has `prevent_destroy`, and `close_on_deletion` stays `false`.
    - `ignore_changes` covers attributes the Organizations API can't read back after
      creation: `role_name` and `iam_user_access_to_billing`.
    - An account leaves Terraform management only through a `removed` block with
      `destroy = false`, never through a destroy.
  - **Account emails** come from the Git-ignored `.env.local`, filled by a read-only
    `describe-account` call, and are never committed. The variables are `sensitive`.
  - **The Management account** stays at the root and is not managed by this root.
  - **New accounts** (Development, QA, and Production in 2A.8) will be created by this root,
    with `parent_id` set to their target OU.
- **Rationale:**
  - The organization resource is a single point of failure for the whole organization: one
    incomplete list in a plan can switch off IAM Identity Center, IAM delegated
    administration, or the organization trail. These toggles change rarely, so a recorded
    CLI step costs little and removes that risk.
  - OUs and account placement are the parts that grow (2A.8 adds three accounts), and
    benefit from reviewed plans and state.
  - Importing keeps the existing accounts intact, and `prevent_destroy` with
    `close_on_deletion = false` means no plan can remove or close an account.
- **Consequences:**
  - `terraform/organization/structure/` is a new persistent root, justified by its distinct
    ownership of the organization's structure. It's kept apart from the trail root so that
    OU and account changes never share a plan with the audit trail that records them.
  - Organization-wide toggles have no Terraform drift detection. The root's
    `check "trusted_access_intact"` block warns at plan time if `cloudtrail`, `iam`, or `sso`
    trusted access is missing. The RUNBOOK verification steps cover the rest.
  - The [2A.4 runbook warning](RUNBOOK.md#step-1--cloudtrail-trusted-access-management-one-time)
    still applies: if a later decision ever brings the organization resource into Terraform,
    it supersedes this one, and its lists must keep `cloudtrail`, `iam`, and `sso`.
  - SCP content and attachment remain 2A.7, and account creation 2A.8.
  - Implemented 2026-12-08; see
    [CURRENT_STATE](CURRENT_STATE.md#phase-2a5-organization-structure-applied-2026-12-0708).

---

## D-028 — `OrganizationAccountAccessRole` trust posture

- **Status:** Accepted (2026-12-09). Phase 2A.6 decision, refining D-024. Applied in Lab and
  Security and verified in 2A.6 by read-back, allow, deny, regression, and trail evidence
  ([record](CURRENT_STATE.md#phase-2a6-root-access-and-break-glass-applied-2026-12-09),
  [RUNBOOK, Phase 2A.6 step 2](RUNBOOK.md#step-2--organizationaccountaccessrole-d-028)).
- **Context:**
  - Security and Lab each have `OrganizationAccountAccessRole` with `AdministratorAccess`. Its
    trust allows the whole Management account (`arn:aws:iam::<management>:root`) with no
    condition. 2A.1 discovery found it; D-024 left its posture to 2A.6.
  - Today any Management principal whose own policies allow `sts:AssumeRole` reaches
    `AdministratorAccess` in Security and Lab. That includes the standing Management IAM user
    and, if their policies ever allow it, the Chillstepdudes and SprintOps workload roles that
    still live in Management (D-023).
  - `CreateAccount` always creates this role, with the same unconditioned trust, in every new
    account. 2A.8 creates three.
- **Decision:**
  - **Keep the role** in Security and Lab, with its attached policy unchanged.
  - **Replace its trust** with one that only two Management principals can use:

    ```json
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
    ```

    `${MGMT}` is the Management account ID from `.env.local`; it is never committed.
  - **The SSO pattern.** The wildcard after `AdministratorAccess_` survives re-provisioning
    of the permission set, which changes the role's suffix. The `*` before `AWSReservedSSO_`
    matches the path segment whether or not it carries a Region.
  - **`CloudGuardBreakGlass` is a reserved name. The role does not exist.** Only during a
    declared break-glass does the Management root user create it, to reach member accounts
    when IAM Identity Center is unavailable. The root user can't assume roles or call
    `sts:AssumeRoot` itself, so it creates the role for a Management IAM principal it names
    for the incident, and deletes the role afterwards
    ([procedure](RUNBOOK.md#break-glass-procedure)). Creating that role is a high-signal
    trail event; an alert on it is Phase 2B work. Creating it outside a declared break-glass
    is forbidden.
  - **How the role is managed.** A reviewed CLI change (`iam update-assume-role-policy`) in
    each account, in the same spirit as D-027. The original trust document is saved outside
    the repository for rollback. A later account-baseline Terraform root may import the
    role; that's a possibility, not a plan.
- **Rationale:**
  - The condition removes the standing paths from the Management IAM user and the Management
    workload roles, while keeping a fast administrator path into member accounts that
    doesn't depend on member-account permission-set assignments.
  - **Limits, stated honestly.** Any Management administrator is effectively an organization
    administrator: it can change Identity Center assignments, or create the reserved role
    itself. The condition doesn't defend against a full Management compromise. It narrows the
    standing paths and makes misuse noisier. The remaining exposure closes with the
    Management IAM user's retirement (Phase 5) and later SCP work (2A.7).
- **Alternatives:**
  - **(A) Delete the role.** Member access would be Identity Center only, with
    centralized-root password recovery as the fallback, which depends on each member root
    mailbox. Rejected for now: it removes the fast path that doesn't depend on member
    permission-set assignments, and 2A.8 account creation recreates the role anyway.
  - **(B) Keep it as is.** Rejected: it leaves every Management principal one call away from
    member-account administration.
- **Consequences:**
  - 2A.6 applies the trust in Lab, then Security, with allow, deny, and regression tests and a
    saved-original rollback.
  - Before applying it, 2A.6 verifies from CloudTrail event history that no principal other
    than the Management SSO administrator used the role in the last 90 days.
  - **2A.8:** applying the D-028 trust is the **first step** after each new account is
    created, before any other baseline.
  - The break-glass paths are recorded in the RUNBOOK
    ([Phase 2A.6 step 5](RUNBOOK.md#break-glass-procedure)).

---

## D-029 — Baseline SCPs (2A.7)

- **Status:** Accepted (2026-12-16): the design was approved in the architect's review on
  2026-12-16. **Not yet applied.** After the apply and its recorded evidence, the status
  becomes "Accepted, applied <date>", as for D-028. Phase 2A.7 decision. It builds on D-023
  (deny-only guardrails, Sandbox pilot), D-024, D-025, D-027 and D-028.
  [Design](designs/2A7-scp-baseline.md), with the
  [architect decisions](designs/2A7-scp-baseline.md#9-architect-decisions-2026-12-16).
- **Context:**
  - The SCP policy type has been enabled since 2026-12-08, with only `FullAWSAccess` attached
    (2A.5).
  - Today nothing stops a Lab principal from:
    - leaving the organization
    - creating IAM users and access keys
    - undoing the D-028 trust on `OrganizationAccountAccessRole`
    - working in any Region
    - launching IMDSv1 instances
    - using a member root password, if one were ever created
  - 2A.8 creates Development, QA and Production directly in their OUs, with validated
    guardrails already attached. So the guardrails must be proven first.
- **Decision:**
  - **Policies.** Three deny-only SCPs are attached to the **Sandbox OU only**, in addition to
    `FullAWSAccess`:
    - `cloudguard-baseline`:
      - deny `organizations:LeaveOrganization`
      - deny IAM users and user credentials (scoped to `user/*`)
      - protect `OrganizationAccountAccessRole` from every principal except itself
      - require IMDSv2: at launch, on modification, and for role credentials
    - `cloudguard-region-us-east-2`:
      - deny everything outside `us-east-2`, except the listed global services
      - `us-east-1` allowed only for ACM, WAF and CloudTrail event-history reads
      - `OrganizationAccountAccessRole` and `CloudGuardReadOnly` exempt
      - the exemption list is final only after operator check OC-5: any service it shows
        outside `us-east-2` is added with a justification, or explained, in the code PR
    - `cloudguard-deny-root-longterm`: deny the member root user's long-term credentials,
      using `aws:AssumedRoot`, so D-024 `AssumeRoot` privileged tasks keep working.
  - **No account IDs in any policy.** Patterns use `*` for the account, which an SCP scopes
    to the accounts it's attached to.
  - **Deferred.**
    - Protecting the account-level public-access settings: Sandbox wave 2, after the 2A.3
      account-settings follow-up has applied them in Lab.
    - Protecting security services: with Phase 2B.
  - **Terraform.** A new persistent Management root, `terraform/organization/scps/`:
    - key `organization/scps/terraform.tfstate`, account guard, `lockcheck`
    - policy JSON as reviewed files
    - `prevent_destroy` on policies but not on attachments
    - the Sandbox OU found by name
  - **Rollout and rollback.**
    - Rollout: two waves from Management (baseline and root, then Region), each a saved plan
      that's reviewed and then applied.
    - Rollback: detach one policy from the Sandbox OU.
  - **Later targets.** The Security OU, Workloads, NonProduction and Production follow only
    after the pilot record, each with the prerequisites in design section 1.3.
    - `cloudguard-baseline` and `cloudguard-deny-root-longterm` attach once at the
      **Workloads OU**, inherited by NonProduction and Production.
    - `cloudguard-region-us-east-2` attaches **per leaf OU** (NonProduction, Production),
      because Production will need `us-east-1` exceptions.
  - **Architect decisions (2026-12-16)** on the design's review questions:
    - Q1: `OrganizationAccountAccessRole`
      (`arn:aws:iam::*:role/OrganizationAccountAccessRole`, exactly) is the single privileged
      exemption.
    - Q2: `CloudGuardReadOnly` is fully exempt from the Region policy, valid only while the
      permission set stays `SecurityAudit`-only. Any change to that permission set must
      revisit the Region policy.
    - Q3: the `us-east-1` workload needs are deferred to 2A.8/Phase 5, with no effect on the
      pilot. The architect's lean: Production allows `us-east-1` for the CloudFront-tied
      services (`acm`, `wafv2`, CloudWatch alarms on CloudFront metrics, `sns`, and `lambda`
      for alerting); SprintOps redeploys to `us-east-2` when it moves to Development.
    - Q4: detaching `cloudguard-deny-root-longterm` is a step of the member-root break-glass
      path.
    - Q5: IMDSv2 is enforced by the SCP plus the account default `httpTokensEnforced`, set by
      the 2A.3 account-settings follow-up. No declarative policies for now.
    - Q6: the org-trail log bucket gets both, neither in the pilot: a later SCP on the
      Security OU (a G5 extension) against Security's own administrators, and the 2A.10 RCP
      against access from outside the organization. The `DenyLogDeletion` bucket policy
      stays.
    - Q7: the live member-root deny test (G8-D) is declined. The root policy rests on AWS's
      documented pattern plus the `AssumeRoot` allow test.
    - Q8: `OrganizationAccountAccessRole` applies the 2A.8 account baseline. A dedicated
      provisioning role is a 2A.13 question.
    - Q9: an IAM-user exception for SES SMTP is out of scope. Prefer the SES API with a role;
      any exception would be path-scoped, Production only, decided in Phase 5.
    - Q10: the mixed attachment levels above.
- **Rationale:**
  - Deny-only SCPs on top of `FullAWSAccess` are additive and reversible (D-023).
  - Lab is disposable, so it's the right place to learn the Region exemptions before they
    reach workloads.
  - SCPs never constrain Management, so the operator who applies or detaches them can't be
    locked out.
  - Separate policies for Region and root let the two riskiest guardrails roll back alone.
  - A separate root keeps guardrail plans away from the account resources in
    `organization/structure` (D-027 reasoning).
- **Consequences:**
  - **D-028 operations change.** After G3, changes to `OrganizationAccountAccessRole`,
    including D-028 rollbacks, run as `cloudguard-admin` → `OrganizationAccountAccessRole`,
    not as the member account's own administrator. The RUNBOOK's 2A.6 step 2 and break-glass
    table are updated with the code PR.
  - **The member-root break-glass path** (password through `IAMCreateRootUserPassword`)
    needs `cloudguard-deny-root-longterm` detached from the account's OU for the incident
    (Q4). The code PR adds the detach, the re-attach and the trail evidence to the
    break-glass table.
  - **Workloads in `us-east-1`** (SprintOps; the Chillstepdudes alerting path) must be
    resolved before the Region policy attaches to NonProduction or Production (Q3, deferred
    to 2A.8/Phase 5).
  - **A new Terraform root**, justified by this decision. The code PR updates AGENTS.md and
    CI.
  - **Sequence.** The design is accepted. Next come the Phase 1 state migration, the
    read-only operator checks, and the code PR. The apply waits for the migration and the
    code PR, and needs its own authorization, wave by wave. It is recorded as "Accepted,
    applied <date>" only after the recorded allow, deny, regression and trail evidence.

---

## D-030 — Encrypted manual state backups in Security's state bucket

- **Status:** Accepted (2026-12-21). A 2A.3 follow-up. It adds where the backups that D-026
  requires before each state migration are kept. D-026 is unchanged.
- **Context:**
  - Each Phase 1 state migration starts with a fresh encrypted backup of the local state
    (D-026, [RUNBOOK prerequisite](RUNBOOK.md#per-root-procedure)). They were made with gpg
    (AES-256, symmetric) on the desktop and copied to USB. Root 2's off-machine copy was
    still pending after its run.
  - The 2026-12-06 backup's `.gpg` couldn't be decrypted: its passphrase wasn't retained.
    The 2026-12-17 backup was then the baseline: its decrypt was verified on 2026-12-21.
    (On 2026-12-21 PT the 2026-12-06 plaintext was found and put in the decommission
    backup; see the consequences.)
  - After roots 3 and 4, the desktop stops holding Terraform state
    ([decommission checklist](CURRENT_STATE.md#desktop-decommission-checklist-follow-up-after-roots-3-and-4-merge)).
    The backups need a home that depends on neither the desktop nor one USB device.
- **Decision:**
  - Encrypted manual state backups (`.tar.gz.gpg`) are stored in Security's D-026 state
    bucket, `cloudguard-tfstate-<SECURITY_ACCOUNT_ID>`, under the prefix `manual-backups/`.
    There is one object per backup, named after its file, and a key is never overwritten.
  - A backup is uploaded only after its decrypt and listing are verified. The upload uses
    `security-admin` and SSE-S3 (`--sse AES256`). It is verified by streaming the object back
    and comparing its SHA-256 and size with the local file's
    ([RUNBOOK block](RUNBOOK.md#per-root-procedure)).
  - The bucket's D-026 controls protect them: versioning, object access only for Security's
    `AWSReservedSSO_AdministratorAccess_*` role and the reserved `role/cloudguard/deployment/*`
    path, TLS only, all public access blocked, and `prevent_destroy`.
  - The passphrase is kept apart from the backups, in the operator's OneDrive Personal
    Vault. It is never stored in AWS, in the repository, or with a backup.
  - Records name the backup's file, date and verification, and the first 8 hex digits of its
    SHA-256. Never the passphrase.
- **Rationale:**
  - It reuses a bucket that already exists and is hardened and versioned: no new resource,
    root or cost beyond storage.
  - The ciphertext is in AWS and the passphrase is outside it: neither alone recovers the
    state. A compromise of the Security account yields only ciphertext.
  - It removes the dependence on one workstation and one USB device.
- **Consequences:**
  - The backups hold state from Lab and from the retired Management `packer-build`, as well
    as Security's. They are encrypted, so storing them in Security gives no Security
    principal access to Lab or Management state.
  - D-026's lifecycle rule covers the whole bucket. A deleted backup becomes noncurrent and
    expires after 90 days, unless it is among the newest 10 noncurrent versions. Current
    objects don't expire. The upload block refuses an existing key.
  - The bucket policy's deny covers object actions, not `s3:ListBucket`, so a principal with
    list permission in Security can see the backups' names. The names carry only a
    timestamp.
  - A restore needs both the Security administrator and the passphrase from the vault.
  - Uploaded and verified by streamed SHA-256 on 2026-12-21: the 2026-12-17 baseline
    (`ec2a39e3…`) and the 2026-12-21 backup (`f951b895…`), root 2's
    ([record](CURRENT_STATE.md#phase-1-state-migration-root-2-migrated-and-verified-2026-12-21)).
    The 2026-12-06 `.gpg` was not a recovery point; its plaintext is in the decommission
    backup below.
  - Uploaded and verified the same way before roots 3 and 4 (2026-12-21 PT):
    `cloudguard-state-backup-20261222T000244Z.tar.gz.gpg` (`e3ec3408…`)
    ([record](CURRENT_STATE.md#phase-1-state-migration-roots-3-and-4-migrated-and-verified-2026-12-21)).
    A repeat upload of it was refused by the never-overwrite check, as intended.
  - Uploaded and verified the same way at the desktop decommission (2026-12-21 PT):
    `cloudguard-decommission-backup-20261222T034605Z.tar.gz.gpg`, 365 files, 297107143
    bytes (`c7124e81…`), made by `tar` piped into `gpg` with no plaintext on disk and
    verified by decrypting and listing all 365 files
    ([record](CURRENT_STATE.md#desktop-decommission-completed-2026-12-21)). It holds the
    former local state of all four Phase 1 roots and the plaintext of the 2026-12-06
    backup, so that backup's contents are recovered; its unreadable `.gpg` was deleted.
    `manual-backups/` now holds four objects: the 2026-12-17, 2026-12-21 and 2026-12-22
    UTC (`000244Z`) state backups and this one. The workstations keep no local copy.
  - If a later decision gives the bucket a KMS key (D-026), new uploads use it.
