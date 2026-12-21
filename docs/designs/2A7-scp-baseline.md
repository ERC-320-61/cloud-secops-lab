# Phase 2A.7 — Baseline SCPs, piloted on the Sandbox OU

> Status: **design accepted, 2026-12-16 (architect review). Nothing here is applied.**
> [D-029](../DECISIONS.md#d-029--baseline-scps-2a7) is **Accepted**. The architect's decisions
> on the review questions are in [section 9](#9-architect-decisions-2026-12-16). After the
> apply, D-029 is recorded as "Accepted, applied <date>", as D-028 was.
> The Terraform code comes in a separate PR, after the operator checks in
> [section 8](#8-operator-checks). The apply needs its own authorization, and it waits for the
> state migration of the Lab Phase 1 roots ([7.1](#71-rollout)) and the code PR
> ([CURRENT_STATE](../CURRENT_STATE.md#exact-next-logical-task)).
> **Amended 2026-12-21 (architect):** `wazuh-project`'s state is empty, so a no-change plan
> can't happen there. For that root, R-6 and the 7.1 precondition are "on the S3 backend,
> and its migration step 4b (empty-state check) passed". `wazuh-runtime-identity` keeps the
> no-change plan.
>
> Builds on [D-023](../DECISIONS.md#d-023--organization-ou-structure-and-workload-placement)
> (OUs, `FullAWSAccess` kept, deny-only guardrails, Sandbox pilot),
> [D-024](../DECISIONS.md#d-024--centralized-root-access-and-iam-delegated-administration)
> (centralized root access from Security),
> [D-025](../DECISIONS.md#d-025--minimal-organization-cloudtrail-trail-in-phase-2a) (trail),
> [D-026](../DECISIONS.md#d-026--per-account-terraform-state-backends) (state),
> [D-027](../DECISIONS.md#d-027--organization-management-boundary) (organization boundary) and
> [D-028](../DECISIONS.md#d-028--organizationaccountaccessrole-trust-posture)
> (`OrganizationAccountAccessRole` trust). Phase 1 constraints come from D-013, D-015, D-019
> and D-021.

**How to read the citations.** Each AWS claim carries a source tag such as **[O2]**, listed in
[section 10](#10-sources). Claims marked **UNVERIFIED** could not be confirmed against current
AWS documentation during this design. They are collected in
[section 10.1](#101-unverified-items), and each is covered by a test or an operator check.
Placeholders: `${MGMT}`, `${SECURITY}`, `${LAB}` are account IDs from `.env.local`, and
`ou-…`/`p-…` are IDs that are read at run time and never committed. **The policies
contain no account IDs at all**: every ARN pattern uses `*` for the account, which is safe
because an SCP only ever evaluates principals of the accounts it is attached to **[O3]**.

---

## 1. Scope and model

### 1.1 What SCPs can and can't do here

- An SCP limits the maximum permissions of IAM users and roles in the member accounts it
  applies to, **including the member account's root user** **[O3]**. It grants nothing.
- **It never affects the management account** **[O3]**, and **never affects service-linked
  roles** **[O3]**. The full list of tasks SCPs can't restrict is in **[O4]**.
- An SCP applies to the calling principal. It doesn't change resource-based policies, but it
  does limit what a member-account principal can do with a resource-based grant **[O3]**.
  Restricting access *to* resources is the job of RCPs (2A.10), a separate policy type.
- Evaluation: a permission needs an `Allow` at every level from the root to the account, and
  an explicit `Deny` at any level denies it **[O6]**.
- Allowed elements: `Version`, `Statement`, `Sid`, `Effect`, `Action`, `NotAction`,
  `Resource`, `NotResource` and `Condition`. **`Principal` and `NotPrincipal` aren't
  supported** **[O5]**. Deny statements may name resource ARNs **[O5]**. To scope by caller,
  this design uses the `aws:PrincipalArn` condition key, which accepts role and root-user
  ARNs in SCPs **[I2]**.
- Limits **[O1] [O2]**:
  - 10,240 characters per SCP. Whitespace counts when the policy is saved through the API, as
    Terraform does.
  - 10 SCPs attached directly to each root, OU or account. These are hard limits, and
    inherited policies don't count toward them.
  - 10,000 SCPs per organization.
  - RCPs have their own limits: 5,120 characters and 5 per target.

### 1.2 Model (D-023, unchanged)

- `FullAWSAccess` stays attached to the root, every OU and every account. Each guardrail is an
  **additional deny-only SCP**. Taking a guardrail away is a detach, and no allow list ever
  needs maintaining.
- **The pilot attaches only to the Sandbox OU (Lab).** Nothing attaches to the root, the
  Security OU, Workloads, NonProduction or Production in 2A.7.
- Management is never constrained by SCPs **[O3]**. That gives the rollout a safety property:
  **the operator who applies or detaches the policies (`cloudguard-admin` in Management) can't
  be locked out by them.**

### 1.3 Later attachment plan

Each step needs its own authorization and its own allow, deny and regression record.

| Target | When | Policies | What must be true first |
| --- | --- | --- | --- |
| **Sandbox OU (Lab)** | 2A.7 pilot | baseline, region, root ([section 4](#4-packaging)) | D-029 Accepted (done, 2026-12-16). The code PR merged. The Phase 1 state migration of the Lab roots is done, so R-6 can serve as regression evidence: a no-change `terraform plan` in `wazuh-runtime-identity`, and for `wazuh-project` (empty state) the S3 backend with its migration step 4b passed. The operator checks in [section 8](#8-operator-checks) are recorded. |
| **Sandbox OU, wave 2** | After the 2A.3 account-settings follow-up has applied the settings in Lab | account-settings ([G6](#g6--protect-account-level-public-access-settings-deferred)) | The settings are on in Lab, or attaching would block applying them. Pilot wave 1 is recorded as complete. |
| **Workloads OU** (inherited by NonProduction and Production) | 2A.8, before any account is created under it (D-023: "created directly into their target OUs with the validated baseline guardrails already attached") | baseline and root, **attached once here** ([Q10](#9-architect-decisions-2026-12-16)) | Pilot wave 1 is recorded as complete. The D-028 trust step (2A.8 step 1) and the rest of the 2A.8 account baseline run through `OrganizationAccountAccessRole` ([Q8](#9-architect-decisions-2026-12-16)), which [G3](#g3--protect-organizationaccountaccessrole-and-its-d-028-trust) and G4 already exempt. |
| **NonProduction OU** (Development, QA) | Region only, per leaf OU ([Q10](#9-architect-decisions-2026-12-16)), after the `us-east-1` decision ([Q3](#9-architect-decisions-2026-12-16), deferred to 2A.8/Phase 5) | region | **SprintOps runs entirely in `us-east-1`** ([inventory](../CURRENT_STATE.md#management-workload-inventory-2026-12-07)). The architect's lean: SprintOps redeploys to `us-east-2` when it moves to Development, so NonProduction can take the same region policy as Sandbox. |
| **Production OU** | Region only, per leaf OU ([Q10](#9-architect-decisions-2026-12-16)), after the Phase 5 website design ([Q3](#9-architect-decisions-2026-12-16)) | region (a Production variant, if the Q3 lean holds) | The Chillstepdudes alerting path runs in `us-east-1`: CloudFront Function logs, a Lambda and an SNS topic ([inventory](../CURRENT_STATE.md#management-workload-inventory-2026-12-07)). The architect's lean: Production allows `us-east-1` for the CloudFront-tied services (`acm`, `wafv2`, CloudWatch alarms on CloudFront metrics, `sns`, and `lambda` for alerting). That would be a separate, Production-only region policy, reviewed then; the Sandbox policy doesn't change. |
| **Security OU** | After the pilot, before Phase 2B enables services | baseline, root, region; security-services ([G5](#g5--protect-security-services-and-org-trail-resources-deferred)) with 2B, plus the G5 log-bucket extension ([Q6](#9-architect-decisions-2026-12-16)) | A Security-specific review: the D-024 `AssumeRoot` caller lives here; the Packer execution role (D-013) and the AMI and snapshot shares (D-015); the org-trail log bucket (D-025); the state bucket's `S3UnlockBucketPolicy` recovery (D-026). A read-only regional-activity check of Security, as in OC-5. |
| **Root** | Not planned | — | Attaching to the root adds nothing for Management **[O3]** and would hit every OU at once. Per-OU attachment keeps the blast radius small. |

---

## 2. Candidate guardrails

The pilot recommendation is in [section 2.9](#29-recommendation-pilot-set). Every statement is
`Deny`, and none uses `Principal`.

### G1 — Deny leaving the organization

- **Intent.** A member account can't remove itself, and with it every guardrail, from the
  organization.
- **Statement** (as in AWS's published example **[X2]**):

  ```json
  {
    "Sid": "DenyLeaveOrganization",
    "Effect": "Deny",
    "Action": "organizations:LeaveOrganization",
    "Resource": "*"
  }
  ```

- **Exemptions: none.** Removing an account from the organization is a Management action,
  which SCPs never constrain **[O3]**.
- **Targets eventually.** Every OU.
- **Interactions.** It supports D-023 and D-027: the organization's shape is managed from
  Management. Nothing in Lab uses this action.

### G2 — Deny IAM users and long-term user credentials in member accounts

- **Intent.** Human access goes through Identity Center only (D-020, 2A.9). No member account
  gets standing IAM users, passwords or access keys.
- **Statement** (adapted from AWS's example **[X3]**; action names **[SA-IAM]**):

  ```json
  {
    "Sid": "DenyIamUserCredentials",
    "Effect": "Deny",
    "Action": [
      "iam:CreateUser",
      "iam:CreateAccessKey",
      "iam:CreateLoginProfile",
      "iam:UpdateLoginProfile",
      "iam:CreateServiceSpecificCredential"
    ],
    "Resource": "arn:aws:iam::*:user/*"
  }
  ```

- **Exemptions: none by principal. Scoped by resource instead.**
  - `Resource` is `user/*`, which leaves the root user, `arn:aws:iam::<acct>:root`, out of
    scope. That matters for one break-glass path: the D-024 privileged task
    `IAMCreateRootUserPassword` calls `iam:CreateLoginProfile` on the root user **[I5]**, and
    the [break-glass table](../RUNBOOK.md#break-glass-procedure) relies on it.
  - Scoping by resource keeps that path working without an exemption. The 2A.6 audit
    recorded the root user's resource form as `arn:aws:iam::*:root`
    ([record](../CURRENT_STATE.md#phase-2a6-root-access-and-break-glass-applied-2026-12-09),
    step 1a).
  - AWS's example also covers the account password policy. It's left out here because Lab has
    no users. Revisit it if 2A.9 needs it.
- **Targets eventually.** Every OU. An IAM user for SES SMTP is **out of scope**
  ([Q9](#9-architect-decisions-2026-12-16)): websites should use the SES API with a role. Any
  IAM-user exception would be path-scoped, Production only, and decided in Phase 5.
- **Interactions.**
  - Management's IAM user and the break-glass principal live in Management and are
    unaffected (D-024, D-028).
  - Phase 1 creates roles and an instance profile, never users (D-018).

### G3 — Protect `OrganizationAccountAccessRole` and its D-028 trust

- **Intent.** No member-account principal can widen, weaken or delete the role whose trust
  D-028 restricted to the Management SSO administrator and `CloudGuardBreakGlass`.
  Today Lab's own `AdministratorAccess` could undo D-028.
- **Statement** (adapted from AWS's example **[X4]**):

  ```json
  {
    "Sid": "ProtectOrganizationAccountAccessRole",
    "Effect": "Deny",
    "Action": [
      "iam:AttachRolePolicy", "iam:DeleteRole", "iam:DeleteRolePermissionsBoundary",
      "iam:DeleteRolePolicy", "iam:DetachRolePolicy", "iam:PutRolePermissionsBoundary",
      "iam:PutRolePolicy", "iam:TagRole", "iam:UntagRole", "iam:UpdateAssumeRolePolicy",
      "iam:UpdateRole", "iam:UpdateRoleDescription"
    ],
    "Resource": "arn:aws:iam::*:role/OrganizationAccountAccessRole",
    "Condition": {
      "ArnNotLike": { "aws:PrincipalArn": "arn:aws:iam::*:role/OrganizationAccountAccessRole" }
    }
  }
  ```

- **Exemption: the role itself**, `arn:aws:iam::*:role/OrganizationAccountAccessRole`, exactly
  as written. **Decided ([Q1](#9-architect-decisions-2026-12-16)):** this is the single
  privileged exemption across the guardrails.
  - Only someone who has assumed `OrganizationAccountAccessRole` can change it. Under D-028
    that's the Management SSO administrator or a declared break-glass.
  - This lines up change authority with D-028's trust, and it keeps 2A.8 working: a new
    account's first step applies the D-028 trust through this role, while the account already
    sits in its OU.
  - An alternative would exempt the member account's own `AdministratorAccess`. That's
    rejected, because that's exactly the principal this guardrail exists to stop.
- **Targets eventually.** Every OU.
- **Interactions.**
  - **It changes how D-028 is operated.** 2A.6 changed the trust as each member account's own
    SSO administrator. After G3, changes and rollbacks to the trust run as
    `cloudguard-admin` → `OrganizationAccountAccessRole` (the path 2A.6 step 2e already
    tested). The code PR updates RUNBOOK 2A.6 step 2 to say so.
  - The break-glass path ends in this role, so it keeps full use of it.

### G4 — Region restriction to `us-east-2`

- **Intent.** Lab, and later the workload accounts, create and use resources only in
  `us-east-2` (the platform Region, AGENTS.md fast facts). Exceptions are the global services
  and the few services that AWS pins to `us-east-1`.
- **Statement** (pattern from AWS's example **[X1]**, with a list rebuilt for this platform):

  ```json
  [
    {
      "Sid": "DenyOutsideUsEast2",
      "Effect": "Deny",
      "NotAction": [
        "iam:*", "sts:*", "organizations:*", "route53:*", "route53domains:*", "cloudfront:*",
        "support:*", "health:*", "ce:*", "budgets:*", "cur:*", "s3:ListAllMyBuckets",
        "s3:GetAccountPublicAccessBlock", "ec2:DescribeRegions",
        "acm:*", "wafv2:*", "cloudtrail:LookupEvents"
      ],
      "Resource": "*",
      "Condition": {
        "StringNotEquals": { "aws:RequestedRegion": "us-east-2" },
        "ArnNotLike": { "aws:PrincipalArn": [
          "arn:aws:iam::*:role/OrganizationAccountAccessRole",
          "arn:aws:iam::*:role/aws-reserved/sso.amazonaws.com/*AWSReservedSSO_CloudGuardReadOnly_*"
        ] }
      }
    },
    {
      "Sid": "LimitUsEast1PinnedServices",
      "Effect": "Deny",
      "Action": [ "acm:*", "wafv2:*", "cloudtrail:LookupEvents" ],
      "Resource": "*",
      "Condition": {
        "StringNotEquals": { "aws:RequestedRegion": [ "us-east-1", "us-east-2" ] },
        "ArnNotLike": { "aws:PrincipalArn": [
          "arn:aws:iam::*:role/OrganizationAccountAccessRole",
          "arn:aws:iam::*:role/aws-reserved/sso.amazonaws.com/*AWSReservedSSO_CloudGuardReadOnly_*"
        ] }
      }
    }
  ]
  ```

  The first statement exempts the listed actions from the `us-east-2` rule. The second then
  holds the three `us-east-1`-pinned entries to `us-east-1` or `us-east-2` only, instead of any
  Region. AWS's own example simply exempts `acm:*` and `wafv2:*` everywhere **[X1]**.

- **The exemption list is final only after OC-5.** [OC-5](#8-operator-checks) lists the
  services Lab principals used outside `us-east-2` in the last 90 days. Any service it shows
  that isn't exempted below must be **added with a justification, or explained** (why it may
  be denied), in the code PR, before the list is treated as final.

- **Exempt services.** Each one is justified below. Anything not listed is denied outside
  `us-east-2`.

  | Exempt action(s) | Why this platform needs it | Source |
  | --- | --- | --- |
  | `iam:*` | Global service. Its calls are always made to `us-east-1`, so a Region deny without this exemption breaks all of IAM, including Terraform in `wazuh-runtime-identity` and the D-024 root-session reads. | **[I1]**, **[G-IAM]** |
  | `sts:*` | The STS global endpoint resolves to `us-east-1`. Profiles, the D-028 cross-account `AssumeRole`, and `get-caller-identity` checks must work from any configured Region. `AssumeRoot` itself requires a regional endpoint **[I6]**, and the RUNBOOK uses `us-east-2`. | **[X1]**; the STS Region behaviour is UNVERIFIED (U7) |
  | `organizations:*` | Global, single endpoint in `us-east-1`. Read calls from members, for example `describe-organization`. `LeaveOrganization` stays denied by G1, because an explicit deny anywhere wins **[O6]**. | **[G-ORG]** |
  | `route53:*`, `route53domains:*` | Global. The API is called in `us-east-1`. The Production websites' hosted zones (Chillstepdudes today). | **[G-R53]** |
  | `cloudfront:*` | Global service. The websites' distributions and CloudFront Functions. | **[X1]** |
  | `acm:*` (us-east-1 or us-east-2 only) | CloudFront certificates must be requested or imported in `us-east-1`. | **[C1]** |
  | `wafv2:*` (us-east-1 or us-east-2 only) | WAF web ACLs for CloudFront must be created in `us-east-1`. | **[W1]** |
  | `cloudtrail:LookupEvents` (us-east-1 or us-east-2 only) | Events for IAM and other global services land in `us-east-1` event history. The D-028 2a2 checks read them there (2A.6 record). Read-only. | 2A.6 record; **[I1]** |
  | `support:*` | The Support API endpoint is `us-east-1` for this partition. | **[G-SUP]** |
  | `ce:*`, `budgets:*`, `cur:*` | Cost Explorer's endpoint is in `us-east-1`, and Budgets is served from it. Needed for 2A.14 cost controls. | **[G-BIL]**; `cur` per **[X1]** |
  | `health:*` | AWS Health, a global API. Read-only account health. | **[X1]**; endpoint UNVERIFIED (U7) |
  | `s3:ListAllMyBuckets`, `s3:GetAccountPublicAccessBlock` | Bucket listing and the account-level public access block read aren't tied to the bucket's Region. Read-only. The write, `s3:PutAccountPublic*` in AWS's example, isn't exempted, because G6 protects it. | **[X1]** |
  | `ec2:DescribeRegions` | The CLI, the console and the operator checks list Regions. Read-only. | **[X1]** |

  **Left out of AWS's example on purpose.**
  - `kms:*` and `config:*`: regional services, used only in `us-east-2` here. Revisit with
    2B's Config design.
  - `a4b`, `chime`, `directconnect`, `fms`, `globalaccelerator`, `networkmanager`, `shield`,
    `trustedadvisor`, `waf`, `waf-regional`, the Route 53 recovery services,
    `aws-marketplace*`, `aws-portal`, `importexport`, `mobileanalytics`, `pricing`,
    `wellarchitected`: not used by this platform.
  - IAM Identity Center needs no exemption. Its instance is in `us-east-2` (2A.1).

- **Principal exemptions.** Both are **Decided**
  ([Q1, Q2](#9-architect-decisions-2026-12-16)).
  1. **`OrganizationAccountAccessRole`.** It's the path for an administrator or break-glass
     user to remove or inspect a stray resource in another Region without detaching the
     policy. Only the D-028 principals can reach it.
  2. **The `CloudGuardReadOnly` Identity Center role, fully exempt.** The exemption is valid
     **only while the permission set stays `SecurityAudit`-only. Any change to that permission
     set must revisit G4.**
     - It holds only `SecurityAudit` (2A.1).
     - Seeing every Region is a security requirement: finding resources created before the
       SCP, or by something the SCP doesn't cover (service-linked roles **[O3]**).
     - The pattern copies D-028's SSO form. The `*` before `AWSReservedSSO_` covers the
       Region path segment.
     - **Risk:** if `CloudGuardReadOnly` ever gains write permissions, they escape the
       Region rule. That's acceptable only while the permission set stays read-only. Changes
       to it are Identity Center changes, which need explicit authorization (CURRENT_STATE,
       Do NOT).
- **Targets eventually.** Sandbox now. Security after its review. NonProduction and Production
  per leaf OU ([Q10](#9-architect-decisions-2026-12-16)), after the `us-east-1` workload
  question ([Q3](#9-architect-decisions-2026-12-16)), deferred to 2A.8/Phase 5, is settled. It
  doesn't affect the pilot.
- **Interactions.**
  - Phase 1 is `us-east-2` only: the VPC, endpoints, EC2, SSM, ECR and S3 artifacts (D-009,
    D-017).
  - The state buckets are in `us-east-2` (D-026), so `S3UnlockBucketPolicy` root sessions
    must call S3 with `--region us-east-2`, which the RUNBOOK already does.
  - The D-025 trail is multi-Region and owned by Management, so it's unaffected.

### G5 — Protect security services and org-trail resources (deferred)

- **Intent.** Member principals can't disable or detach the 2B security services or the
  audit trail.
- **Statement** (actions verified in **[SA-CT] [SA-GD] [SA-SH] [SA-CFG] [SA-AA]**; pattern
  from **[X5]**):

  ```json
  {
    "Sid": "ProtectSecurityServices",
    "Effect": "Deny",
    "Action": [
      "cloudtrail:DeleteTrail", "cloudtrail:StopLogging", "cloudtrail:UpdateTrail",
      "cloudtrail:PutEventSelectors",
      "guardduty:DeleteDetector", "guardduty:UpdateDetector",
      "guardduty:DisassociateFromAdministratorAccount", "guardduty:DisassociateFromMasterAccount",
      "guardduty:DeleteMembers", "guardduty:StopMonitoringMembers",
      "securityhub:DisableSecurityHub", "securityhub:DisassociateFromAdministratorAccount",
      "securityhub:DisassociateFromMasterAccount", "securityhub:DeleteMembers",
      "config:StopConfigurationRecorder", "config:DeleteConfigurationRecorder",
      "config:DeleteDeliveryChannel",
      "access-analyzer:DeleteAnalyzer"
    ],
    "Resource": "*",
    "Condition": {
      "ArnNotLike": { "aws:PrincipalArn": "arn:aws:iam::*:role/OrganizationAccountAccessRole" }
    }
  }
  ```

- **Why it's deferred.**
  - GuardDuty, Security Hub, Config and Access Analyzer are off in every account (2A.1).
    There's nothing in Lab to protect, and nothing to test a deny against.
  - The org trail belongs to Management. Its log bucket is in Security, not Sandbox.
    Whether a member account can modify the org trail wasn't re-verified here (UNVERIFIED,
    U9).
  - How 2B enrolls accounts decides the right exemptions. Delegated-administrator
    auto-enable works through service-linked roles, which SCPs don't affect **[O3]**, so
    those exemptions belong in 2B's design.
- **Exemptions when it lands.** `OrganizationAccountAccessRole` only, as the controlled
  change path. The Security account may need the 2B deployment role (2A.13) instead.
- **Targets eventually.** Every OU, with 2B.
- **Org-trail log bucket: Decided ([Q6](#9-architect-decisions-2026-12-16)), both an SCP and an
  RCP, for different jobs, neither in the pilot.**
  - A later **G5 extension** on the Security OU stops Security's own administrators from
    changing the log bucket: for example `s3:DeleteBucket`, `s3:PutBucketPolicy`,
    `s3:PutLifecycleConfiguration` and `s3:PutBucketVersioning` on
    `arn:aws:s3:::cloudguard-org-trail-*`. Its exemption, and so the path for future
    `log-bucket` root changes, is settled in that extension's review; under Q1 the default is
    `OrganizationAccountAccessRole`.
  - The **2A.10 RCP** handles access to the bucket from outside the organization.
  - The existing `DenyLogDeletion` bucket policy statement stays.

### G6 — Protect account-level public-access settings (deferred)

- **Intent.** Once the 2A.3 account-settings follow-up has turned them on, no member principal
  can turn off:
  - the S3 account public access block
  - EBS snapshot block public access
  - AMI block public access
  - EBS default encryption
- **Statement:**

  ```json
  {
    "Sid": "ProtectAccountPublicAccessSettings",
    "Effect": "Deny",
    "Action": [
      "s3:PutAccountPublicAccessBlock",
      "ec2:DisableSnapshotBlockPublicAccess",
      "ec2:EnableSnapshotBlockPublicAccess",
      "ec2:DisableImageBlockPublicAccess",
      "ec2:DisableEbsEncryptionByDefault"
    ],
    "Resource": "*",
    "Condition": {
      "ArnNotLike": { "aws:PrincipalArn": "arn:aws:iam::*:role/OrganizationAccountAccessRole" }
    }
  }
  ```

  - `s3:PutAccountPublicAccessBlock` covers both put and **delete**. There's no separate delete
    permission **[S3]**.
  - The snapshot action names are from **[E3]**, the AMI action from **[E4]** and **[X6]**,
    and the EBS encryption action from **[X7]**.
  - `EnableSnapshotBlockPublicAccess` is denied too, because it also changes the mode, for
    example from `block-all-sharing` to `block-new-sharing` **[E3]**. No condition key for
    the mode was found.
  - `EnableImageBlockPublicAccess` isn't denied: it only turns protection on.
- **Exemption.** `OrganizationAccountAccessRole`, for reviewed changes and for the 2A.8
  account baseline, which runs through it (**Decided**,
  [Q8](#9-architect-decisions-2026-12-16)). A dedicated provisioning role is a 2A.13 question;
  if one is created, it needs adding to the G3 and G6 exemptions then.
- **For the wave-2 review, not decided here.** Q5 makes the account IMDS default
  (`httpTokensEnforced`) one of the account settings the 2A.3 follow-up sets. The statement
  above doesn't protect it. The wave-2 review should decide whether G6 also denies changing
  the instance metadata defaults (`ec2:ModifyInstanceMetadataDefaults`; action name to be
  checked in the Service Authorization Reference). The JSON above is unchanged.
- **Why it's deferred, as a sequenced wave 2.**
  - In Lab, snapshot block public access is `unblocked` and there's no S3 account block
    (2A.1). Attaching now would block the 2A.3 follow-up, which runs as Lab
    `AdministratorAccess`.
  - So: apply the settings first, then attach G6 as Sandbox wave 2.
  - `block-all-sharing` doesn't prevent private sharing **[E3]**, so the D-015 Security → Lab
    share isn't affected.
- **Targets eventually.** Every OU. **In Security, EBS default encryption stays off (D-015).**
  So there G6 protects the other settings, and Security's state is "off", not "on".

### G7 — Require IMDSv2 for new EC2 instances

- **Intent.** No instance in the account can use IMDSv1. That's already the Phase 1 pattern:
  D-019 sets `http_tokens = "required"` on the Wazuh instance and on the Packer builder.
- **Statements** (from the EC2 IMDS example policies **[E1]**; `ec2:RoleDelivery` also in
  **[I1]**'s condition-key reference):

  ```json
  [
    {
      "Sid": "RequireImdsV2AtLaunch",
      "Effect": "Deny",
      "Action": "ec2:RunInstances",
      "Resource": "arn:aws:ec2:*:*:instance/*",
      "Condition": { "StringNotEquals": { "ec2:MetadataHttpTokens": "required" } }
    },
    {
      "Sid": "DenyImdsV1OnExistingInstances",
      "Effect": "Deny",
      "Action": "ec2:ModifyInstanceMetadataOptions",
      "Resource": "arn:aws:ec2:*:*:instance/*",
      "Condition": {
        "StringNotEquals": { "ec2:Attribute/HttpTokens": "required" },
        "Null": { "ec2:Attribute/HttpTokens": "false" }
      }
    },
    {
      "Sid": "DenyImdsV1RoleCredentials",
      "Effect": "Deny",
      "Action": "*",
      "Resource": "*",
      "Condition": { "NumericLessThan": { "ec2:RoleDelivery": "2.0" } }
    }
  ]
  ```

  **UNVERIFIED (U4).** The first two statements' JSON was taken from a tool summary of the EC2
  page, not from its verbatim text. The code PR must check them against
  [the live page](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ExamplePolicies_EC2.html#iam-example-instance-metadata).
  The dry-run tests in [section 6](#6-test-plan) prove the launch statement either way.
- **Exemptions: none.** No platform workload needs IMDSv1.
- **Enforcement layers: Decided ([Q5](#9-architect-decisions-2026-12-16)).** The SCP (G7)
  **plus** the account default `httpTokensEnforced`, which EC2 supports per account and Region
  **[E2]**. The 2A.3 account-settings follow-up sets that default, using
  [OC-8](#8-operator-checks)'s reading as its starting point. **No declarative policies for
  now** (they're another organization policy type, which would need a D-027 CLI step).
- **Targets eventually.** Every OU.
- **Interactions.**
  - Phase 1 already complies (D-019).
  - The instance role's credentials come from IMDSv2, so its ECR and S3 calls carry
    `ec2:RoleDelivery` 2.0. The statement only denies credentials delivered through IMDSv1
    **[E1]**.

### G8 — Deny the member root user's long-term credentials (D-024-safe)

- **Intent.** No one can use a member account's root user with a password or access key.
  Root-level work happens only through D-024 privileged tasks (`sts:AssumeRoot` from
  Security).
- **Statement** (AWS's documented pattern **[I3]**, also published as an example **[X8]**):

  ```json
  {
    "Sid": "DenyRootLongTermCredentials",
    "Effect": "Deny",
    "Action": "*",
    "Resource": "*",
    "Condition": {
      "ArnLike": { "aws:PrincipalArn": "arn:aws:iam::*:root" },
      "Null": { "aws:AssumedRoot": "true" }
    }
  }
  ```

- **How it interacts with D-024.**
  - `aws:AssumedRoot` is in the request context **only** for requests signed with
    `AssumeRoot` credentials **[I3]**. `Null: "true"` therefore matches only long-term root
    sign-ins.
  - AWS describes this policy as one that "does not deny AssumeRoot sessions from taking the
    actions allowed by an AssumeRoot session" **[I3]**.
  - Neither the privileged tasks nor their task policies are blocked:
    - `IAMAuditRootUserCredentials`
    - `IAMCreateRootUserPassword`
    - `IAMDeleteRootUserCredentials`
    - `S3UnlockBucketPolicy`
    - `SQSUnlockQueuePolicy`
  - The other pilot guardrails don't touch them either. `iam:*` is exempt from G4; G2 is
    scoped to `user/*`; G3 doesn't involve the root user.
  - The `sts:AssumeRoot` call itself is made by Security's principal, in Security. Sandbox
    SCPs don't evaluate it.
  - **UNVERIFIED (U3):** that SCPs apply to `AssumeRoot` sessions at all, and that their
    `aws:PrincipalArn` is the root ARN. Both are inferred from this AWS pattern, not stated
    outright. The allow test (G8-A) still holds whichever way it turns out.
  - **Evidence basis: Decided ([Q7](#9-architect-decisions-2026-12-16)).** No live deny test
    (G8-D) is run. G8 rests on AWS's documented pattern **[I3]** plus the G8-A allow test.
- **Consequence for break-glass.**
  - The RUNBOOK's "member root needed (rare)" path ends in a **long-term root sign-in**: a
    password created through `IAMCreateRootUserPassword`. Under G8 that sign-in can do
    nothing.
  - SCPs can't restrict a few root-only tasks anyway **[O4]**. For anything else, the path
    gains a step: **from Management, detach `cloudguard-deny-root-longterm` from the account's
    OU for the incident, and re-attach it afterwards.** **Decided
    ([Q4](#9-architect-decisions-2026-12-16)):** this detach is a step of the member-root
    break-glass path.
  - That's why G8 is a policy of its own ([section 4](#4-packaging)). Detaching it leaves G1
    to G4 and G7 in force.
  - The code PR adds the step to the [break-glass table](../RUNBOOK.md#break-glass-procedure):
    - the detach, from Management;
    - the **re-attach** after the incident, with a `list-policies-for-target` read-back;
    - the trail evidence: the `DetachPolicy` and `AttachPolicy` events, read from
      Management's prefix in `us-east-1`
      (`--source organizations.amazonaws.com --names DetachPolicy,AttachPolicy`), as in
      [section 6.4](#64-trail-evidence).
  - The detach applies to the whole OU (for Sandbox, only Lab). On Workloads, where G8
    attaches once for both children ([Q10](#9-architect-decisions-2026-12-16)), it would
    lift G8 for every account under Workloads for the incident. The break-glass table must
    say so.
- **Exemptions: none.**
- **Targets eventually.** Every OU.

### 2.9 Recommendation: pilot set

| Guardrail | Pilot? | Reason |
| --- | --- | --- |
| G1 leave organization | **Yes** | No impact on any workflow. Highest-value integrity control. |
| G2 IAM users and credentials | **Yes** | Lab has no IAM user workflow. Scoped to `user/*`, so D-024 password recovery still works. |
| G3 protect `OrganizationAccountAccessRole` | **Yes** | Closes the gap where Lab admins could undo D-028. Must be proven before 2A.8, whose first step goes through this exemption. |
| G4 Region | **Yes** | The riskiest guardrail, so it needs the pilot most: its exemptions must be learned in disposable Lab before NonProduction and Production. Its own policy, so it can be detached alone. |
| G7 IMDSv2 | **Yes** | Phase 1 already complies. Testable with `--dry-run`. |
| G8 root long-term credentials | **Yes** | The D-024 audit task is the allow test. The break-glass consequence is documented. Its own policy, so it can be detached alone. |
| G5 security services | **Deferred to 2B** | Nothing enabled to protect or test. Its exemptions depend on 2B's enrollment model. |
| G6 account settings | **Deferred: Sandbox wave 2** | It must wait until the 2A.3 account-settings follow-up has turned the settings on in Lab. |

---

## 3. Must-not-break list

"Verified by" points into the [test plan](#6-test-plan). "Pilot guardrails" names the ones
that could, in principle, affect the item.

| Item | Pilot guardrails | Why it should be unaffected | Verified by |
| --- | --- | --- | --- |
| **Break-glass**: Management root → `CloudGuardBreakGlass` → Lab `OrganizationAccountAccessRole` (D-028) | G3, G4 (both exempt the role); G1, G2, G7 apply to the role | Management steps are outside SCPs **[O3]**. In Lab the session is the role, which G3 and G4 exempt. | **Don't create `CloudGuardBreakGlass` to test this.** That's forbidden outside a declared break-glass (D-028). The final hop is the same role and trust whether the caller is the SSO administrator or the break-glass role, so test it with `cloudguard-admin` → `OrganizationAccountAccessRole` in Lab: G3-A and G4-A3. |
| **D-024 privileged root tasks** from Security into Lab | G8; G4 (IAM exempt); G2 (`user/*` only) | `aws:AssumedRoot` is present, `iam:*` is exempt, and G2 doesn't match the root resource. | G8-A: re-run RUNBOOK 2A.6 step 1b (`IAMAuditRootUserCredentials` on Lab). Expect the same four results as on 2026-12-09. |
| **Phase 1 in Lab**: `cloud-secops-lab-wazuh-ec2-role` and its instance profile | G4, G7 | IAM is exempt. The role and profile are read, not changed. | R-1 (read-back), then a no-change `terraform plan` of `wazuh-runtime-identity` after its migration (R-6) |
| **Phase 1 SSM access** | G4, G7 | `ssm`, `ssmmessages` and `ec2messages` run in `us-east-2` through the VPC endpoints (D-001). | R-3 now. A real session at the next authorized runtime deploy. |
| **D-015 AMI share** from Security | G4 | The image and snapshot are in `us-east-2`. Lab only reads them and launches from them. | R-2: `describe-images --executable-users self` in `us-east-2` |
| **ECR/S3 artifact pulls** from Security | G4, G7 | Both repositories and the bucket are in `us-east-2` (D-016). The instance uses IMDSv2 role credentials. | R-4 (identity simulation). The full pull is proved at the next authorized runtime deploy (R-7). |
| **Org trail** (D-025) and delivery | none in the pilot | The trail and its bucket are outside Sandbox. Delivery uses the CloudTrail service principal. | Every test's trail check finds the Lab events (step 6.4). Read-only `describe-trails` from Lab (R-5). |
| **Identity Center access** in Lab: `LabOperator`, `AdministratorAccess`, `CloudGuardReadOnly` | G4 | The instance is in `us-east-2`. Sign-in and credential retrieval run there. `sts` is exempt. | R-0: `sts get-caller-identity` and one `us-east-2` read under `lab`, `lab-admin` and `cloudguard-readonly-lab` |
| **Service-linked roles** | all | SCPs don't affect service-linked roles **[O3]**: their actions run outside the guardrails. A principal that *creates* one (`iam:CreateServiceLinkedRole`) is still subject to SCPs, and IAM is exempt from G4. | No test needed. Recorded as a documented fact. |
| **Terraform state** (D-026) for the Lab roots | G4 | The bucket and lock file are in `us-east-2`. | R-6: a no-change `plan` in `wazuh-runtime-identity` after its migration. `wazuh-project`'s state is empty, so for it: on the S3 backend, with its migration step 4b passed. |

---

## 4. Packaging

| Policy (SCP name) | Guardrails | Statements | Minified size (of 10,240) | Pilot target |
| --- | --- | --- | --- | --- |
| `cloudguard-baseline` | G1, G2, G3, G7 | 6 | **1,464** (14%) | Sandbox OU |
| `cloudguard-region-us-east-2` | G4 | 2 | **992** (10%) | Sandbox OU |
| `cloudguard-deny-root-longterm` | G8 | 1 | **221** (2%) | Sandbox OU |
| `cloudguard-account-settings` *(wave 2)* | G6 | 1 | 407 (4%) | Sandbox OU, later |
| `cloudguard-security-services` *(2B)* | G5 | 1 | 817 (8%) | with 2B |

**How the sizes were measured.** Each candidate statement above is wrapped in
`{"Version":"2012-10-17","Statement":[…]}` and serialized without whitespace, which is what
`jsonencode` sends. The API keeps the document as sent **[O1]**.

**Why three policies, not one.**
- **Region** and **root** are the two guardrails most likely to need a fast, partial rollback.
  That's either breakage from a missing exemption, or the member-root break-glass path. Each
  gets its own policy, so detaching it leaves the rest in force.
- The other guardrails are low-risk and rarely change, so they share one policy.

**Per-target count.** These counts assume `FullAWSAccess` counts toward the limit, which is
likely because it's attached directly but not stated (UNVERIFIED, U1). Inherited policies
don't count toward the limit **[O2]**. Workload attachment levels follow
[Q10](#9-architect-decisions-2026-12-16).

| Target | Direct attachments | Count (of 10) |
| --- | --- | --- |
| Sandbox OU (pilot) | `FullAWSAccess`, baseline, region, root | **4**; 5 with wave 2 (account-settings) |
| Workloads OU | `FullAWSAccess`, baseline, root (inherited by both children) | **3** |
| NonProduction OU | `FullAWSAccess`, region | **2** |
| Production OU | `FullAWSAccess`, a Production region variant (if the Q3 lean holds) | **2** |
| Security OU | `FullAWSAccess`, baseline, region, root, security-services, account-settings | **6**; 7 if the G5 log-bucket extension (Q6) is a policy of its own |

- Where account-settings and security-services attach for the workload OUs is decided when
  they land. At Workloads they'd make it 5 of 10.
- Every target keeps at least 3 attachments free.
- If attachments run short, `cloudguard-account-settings` can merge into
  `cloudguard-baseline`. Size isn't the constraint: everything together is about 3,900
  characters.

**Headroom for 2A.10.** RCPs are a separate policy type with their own limits (5,120
characters, 5 per target) **[O2]**. They use none of this headroom. Enabling the RCP type is a
D-027 CLI step.

---

## 5. Terraform shape (described, not written)

**Recommendation: a new persistent Management root, `terraform/organization/scps/`.**

| | New root `organization/scps/` (recommended) | Inside `organization/structure/` | CLI only (like D-027 toggles) |
| --- | --- | --- | --- |
| Blast radius | Only policy objects and attachments. A guardrail change never shares a plan with accounts that carry `prevent_destroy`. | A guardrail change and the account resources share one plan and state. | None, but nothing protects against drift. |
| Rollback | Remove one attachment; the plan shows exactly that. | The same, but inside the structure plan. | `detach-policy`, unrecorded in code. |
| Reviewability | Policy JSON files in the PR diff. | The same. | Policy text lives outside code review. |
| D-027 reasoning | Matches it: structure, audit trail and guardrails each have their own root and plan. | Mixes two concerns that D-027 kept apart. | Contradicts it: policy content changes often, unlike toggles. |

**Layout.**

- `providers.tf`
  - `required_version >= 1.10` and `hashicorp/aws ~> 6.57.0`, unchanged under the
    HCSEC-2026-64 freeze.
  - `allowed_account_ids = [var.expected_account_id]`, the Management account guard, with
    `TF_VAR_expected_account_id="$CLOUDGUARD_MANAGEMENT_ACCOUNT_ID"`.
  - Default tags including `Purpose = "org-scps"`.
- `backend.tf`: `backend "s3" {}`, key `organization/scps/terraform.tfstate`, reusing the
  Git-ignored `backend.management.hcl` with a `key=` override (D-026), like the other
  Management roots.
- `.terraform.lock.hcl`: committed, a byte-for-byte copy of the bootstrap root's (aws 6.57.1,
  the 18 reviewed hashes). **`lockcheck` must print `lockcheck PASS`** after `init`, which is
  never run with `-upgrade`.
- `policies/*.json`: one file per SCP, pretty-printed for review. They need no placeholders
  and hold no account IDs, so no templating.
- `main.tf`
  - Find the Sandbox OU by name: `data "aws_organizations_organization"` plus
    `data "aws_organizations_organizational_units"` for the root's children, with a
    `precondition` that exactly one OU is named `Sandbox`.
    - No OU ID is committed, and there's no remote-state coupling to `organization/structure`.
    - D-018 stays one-directional: structure is applied first, and scps only reads it.
  - `aws_organizations_policy` for each file:
    - `type = "SERVICE_CONTROL_POLICY"`
    - `content = jsonencode(jsondecode(file(...)))`, which validates the JSON and minifies it
    - a `precondition` that the length is at most 10,240
    - **`prevent_destroy = true`**
  - `aws_organizations_policy_attachment` for each entry of a variable
    `sandbox_attachments` (a set of policy keys):
    - **no `prevent_destroy`**, because removing an attachment is the rollback
    - wave 2 and later OUs are added by changing that variable or adding another one
- **Not in this root:** `aws_organizations_organization` and enabling policy types (D-027).
  `FullAWSAccess` is neither managed nor referenced.
- `README.md`: purpose, state, the account guard, apply, rollback.

**CI and tests in the same PR.**
- Add the root to `TERRAFORM_ROOTS` in `.github/workflows/ci.yml`.
- Add a stdlib unit test, `scripts/test_scp_policies.py`, which the existing `python` job
  picks up. For every `policies/*.json` it checks:
  - the JSON is valid
  - `Version` is `2012-10-17`
  - every `Effect` is `Deny`
  - there's no `Principal` or `NotPrincipal`
  - the minified size is at most 10,240, with a warning above 8,000
  - there's no 12-digit number
- The account-ID guard and gitleaks already cover the files.
- AGENTS.md's root list gains the new root, justified by D-029.

**Optional helper change.** Add an `--errors` mode to `scripts/trail_events.py`.
- It would list every `AccessDenied` or `UnauthorizedOperation` for an account and Region
  without naming events.
- It would mark a denial as `scp` when `errorMessage` contains "service control policy".
- Whether CloudTrail records that text is UNVERIFIED (U5), so OC-10 checks it on the first
  deny.

---

## 6. Test plan

**Conventions.**
- Run every block as the existing RUNBOOK blocks do: a `( set -euo pipefail … )` subshell,
  `export AWS_PROFILE=…`, and an STS account check against `.env.local` first.
- Record `START_2A7` in UTC before the first test.
- **Deny tests use only harmless commands.** Each one is one of these:
  - a read
  - an EC2 `--dry-run`
  - a no-op if it were wrongly allowed (removing a tag key that doesn't exist)
  - a call that fails harmlessly anyway (`NoSuchEntity`)
- **None of them creates, changes or deletes a resource, even if the SCP fails.**
- `G1-D` additionally runs only under `lab`, whose identity policy also lacks the permission
  (OC-6).

**How to read a deny.**
- The CLI error names the policy type: "… with an explicit deny in a service control policy".
- EC2 returns `UnauthorizedOperation` with an encoded message.
  `aws sts decode-authorization-message` decodes it; it needs `sts:DecodeAuthorizationMessage`,
  which `lab-admin` has.
- When the identity policy *also* lacks the permission, the message may report that instead
  (UNVERIFIED which one wins). That's why each guardrail gets one deny under `lab-admin`.

### 6.1 Per-guardrail tests

`AMI` below is the current Amazon Linux 2023 image ID, read from the public SSM parameter
`/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64` in `us-east-2` (a
read). The dry-runs launch into Lab's default VPC.

| ID | Profile | Command | Expected | Trail (Lab prefix) |
| --- | --- | --- | --- | --- |
| **G1-A** | `lab` | `aws organizations describe-organization --query Organization.FeatureSet` | `ALL` | `us-east-1`, `--source organizations.amazonaws.com --names DescribeOrganization`: `OK` |
| **G1-D** | `lab` **only** | `aws organizations leave-organization` | `AccessDenied`. Look for "explicit deny in a service control policy" in the message. | `us-east-1`, `--names LeaveOrganization`: `AccessDenied` |
| G1-D2 | `cloudguard-readonly-lab` | `aws iam simulate-principal-policy --policy-source-arn <Lab AdministratorAccess role ARN> --action-names organizations:LeaveOrganization` | `explicitDeny`, **if** the simulator includes SCPs (UNVERIFIED, U6; calibrated by G2-D2) | — (read) |
| **G2-A** | `lab-admin` | `aws iam list-users --query 'length(Users)'` | `0` (reads are unaffected) | `us-east-1`, `--names ListUsers`: `OK` |
| **G2-D** | `lab-admin` | `aws iam create-access-key --user-name cloudguard-scp-probe-nonexistent` | `AccessDenied` by SCP. Without the SCP it would be `NoSuchEntity` (U8). Harmless either way. | `us-east-1`, `--names CreateAccessKey`: `AccessDenied` |
| G2-D2 | `cloudguard-readonly-lab` | `simulate-principal-policy` as above, with `iam:CreateUser` and resource `arn:aws:iam::${LAB}:user/probe` | `explicitDeny` if the simulator is SCP-aware. **This calibrates G1-D2.** | — |
| **G3-A** | `cloudguard-admin`, then `assume-role` on Lab `OrganizationAccountAccessRole` (session `2a7-scp-test`) | `aws iam untag-role --role-name OrganizationAccountAccessRole --tag-keys cloudguard-scp-probe` | Succeeds as a no-op. OC-3 confirms the key doesn't exist. | `us-east-1`, `--names UntagRole`: `OK`, detail `OrganizationAccountAccessRole` |
| **G3-D** | `lab-admin` | the same `untag-role` | `AccessDenied` by SCP. Harmless if allowed: a no-op. | `us-east-1`, `--names UntagRole`: `AccessDenied` |
| **G4-A1** | `lab-admin` | `aws ec2 describe-vpcs --region us-east-2 --query 'length(Vpcs)'` | a number | `us-east-2`, `DescribeVpcs`: `OK` |
| G4-A2 | `lab-admin` | `aws iam list-roles --max-items 1 --query 'length(Roles)'`; `aws ec2 describe-regions --region us-west-2 --query 'length(Regions)'`; `aws acm list-certificates --region us-east-1`; `aws cloudtrail lookup-events --region us-east-1 --max-results 1 --query 'length(Events)'` | all succeed: the exemptions work | `us-east-1` / `us-west-2`: `OK` |
| G4-A3 | `cloudguard-readonly-lab`; and the G3-A role session | `aws ec2 describe-vpcs --region us-west-2 --query 'length(Vpcs)'` | succeeds: the principal exemptions work | `us-west-2`: `OK` |
| **G4-D** | `lab-admin`, then `lab` | `aws ec2 describe-vpcs --region us-west-2`; `aws acm list-certificates --region us-west-2` | `UnauthorizedOperation` / `AccessDenied` by SCP | `us-west-2`, `--names DescribeVpcs,ListCertificates`: denied |
| **G7-A** | `lab-admin` | `aws ec2 run-instances --dry-run --region us-east-2 --image-id "$AMI" --instance-type t3.micro --metadata-options HttpTokens=required` | `DryRunOperation` ("Request would have succeeded"). Nothing is launched. | `us-east-2`, `RunInstances` (dry-run logging UNVERIFIED, U5) |
| **G7-D** | `lab-admin` | the same with `HttpTokens=optional` | `UnauthorizedOperation`. The decoded message names the SCP. | the same |
| G7-D2 | `lab` | the same pair | the same results | the same |
| **G8-A** | `security-admin` (the D-024 caller) | RUNBOOK 2A.6 step 1b, the Lab block (`assume-root` `IAMAuditRootUserCredentials`, four reads) | `password=absent access_keys=0 signing_certificates=0 mfa_devices=0`, the same as on 2026-12-09 | Security prefix `us-east-2`: `AssumeRoot` `OK`. Lab prefix `us-east-1`, `--identity-type Root`: four reads, `GetLoginProfile` `NoSuchEntityException` |
| G8-D | — | **Not authorized. Not run.** The architect declined a live deny test ([Q7](#9-architect-decisions-2026-12-16)), which would have meant creating a temporary Lab root password. G8 rests on AWS's documented pattern **[I3]** plus G8-A. | — | — |

### 6.2 Phase 1 regression: read-only CLI

| ID | Profile | Check | Expected |
| --- | --- | --- | --- |
| R-0 | `lab`, `lab-admin`, `cloudguard-readonly-lab` | `aws sts get-caller-identity --query Arn` (masked) plus `aws ec2 describe-vpcs --region us-east-2 --query 'length(Vpcs)'` | Each shows its `AWSReservedSSO_<set>_…` role and a VPC count |
| R-1 | `cloudguard-readonly-lab` | `aws iam get-role --role-name cloud-secops-lab-wazuh-ec2-role --query Role.RoleName`; `aws iam get-instance-profile --instance-profile-name cloud-secops-lab-wazuh-ec2-profile --query 'InstanceProfile.Roles[0].RoleName'`; `aws iam list-attached-role-policies --role-name cloud-secops-lab-wazuh-ec2-role --query 'AttachedPolicies[].PolicyName'`; `aws iam list-role-policies --role-name cloud-secops-lab-wazuh-ec2-role` | Role and profile present. `AmazonSSMManagedInstanceCore` attached. Inline `cloud-secops-lab-ecr-pull` and `cloud-secops-lab-s3-config-read` present. |
| R-2 | `lab` | `aws ec2 describe-images --region us-east-2 --executable-users self --owners "$CLOUDGUARD_SECURITY_ACCOUNT_ID" --query 'length(Images)'` | ≥ 1: the D-015 golden AMI is still launchable |
| R-3 | `lab` | `aws ssm describe-instance-information --region us-east-2 --query 'length(InstanceInformationList)'` | `0`, with no error (no runtime exists) |
| R-4 | `cloudguard-readonly-lab` | `aws iam simulate-principal-policy --policy-source-arn <wazuh-ec2-role ARN> --action-names ecr:BatchGetImage s3:GetObject --resource-arns <one repository ARN> <one artifact object ARN>` (`${SECURITY}` from `.env.local`, masked output) | `allowed` for both. This shows the identity side only; Security's resource policies are unchanged. |
| R-5 | `cloudguard-readonly-lab` | `aws cloudtrail describe-trails --region us-east-2 --query 'trailList[].[Name,IsOrganizationTrail]'` | `cloudguard-org-trail`, `true` |
| R-6 | after each Lab root's state migration | `wazuh-runtime-identity`: `terraform plan` (`lab-admin`, account guard set). `wazuh-project`: no plan. Its state is empty, so a plan proposes the whole runtime and can't show `No changes.` Check that the root is on the S3 backend and that its migration step 4b, the empty-state check ([RUNBOOK](../RUNBOOK.md#root-2-step-4--verify)), passed. | `wazuh-runtime-identity`: `No changes.` `wazuh-project`: the migration record shows the S3 backend and `4b PASS`. |
| R-7 | at the next authorized runtime deploy (not part of 2A.7) | The deploy itself, an SSM session, the ECR and S3 pulls, and `aws ec2 modify-instance-metadata-options --dry-run --instance-id $ID --http-tokens optional` | Deploy and validation pass. The dry-run returns `UnauthorizedOperation`, the live G7 test for existing instances. |

### 6.3 Ordering

1. Wave 1, attach `cloudguard-baseline` and `cloudguard-deny-root-longterm`. Run G1, G2, G3,
   G7 and G8, and R-0 to R-5.
2. Wave 1b, attach `cloudguard-region-us-east-2`. Run G4 and R-0 to R-5 again.
3. R-6 once the Lab roots have migrated. Per the authorization order, migration comes before
   the 2A.7 apply, so R-6's `wazuh-runtime-identity` plan runs right after wave 1b.
   `wazuh-project`'s part is its migration record: the S3 backend, and step 4b passed.

### 6.4 Trail evidence

- Wait at least 15 minutes after the last test.
- Run under `security-admin`, using `trail_pull` and `mask` from
  [RUNBOOK 2A.6 step 0](../RUNBOOK.md#phase-2a6--root-access-and-break-glass) with
  `"$CLOUDGUARD_LAB_ACCOUNT_ID"`. Pull `us-east-1` for IAM and Organizations, `us-east-2` for
  EC2 and the attach events' targets, and `us-west-2` for G4.
- Run
  `python3 scripts/trail_events.py "$tmp/<region>" --start "$START_2A7" --source <service> --names <list>`.
  - Each deny shows its `errorCode`.
  - That the SCP caused it comes from the CLI message recorded at test time, plus the trail's
    `errorMessage` if OC-10 shows CloudTrail carries it.
- The attachments themselves (`CreatePolicy`, `AttachPolicy`) are Organizations events. Read
  them from Management's prefix, `us-east-1`:
  `--source organizations.amazonaws.com --names CreatePolicy,AttachPolicy,DetachPolicy`.

---

## 7. Rollout and rollback

### 7.1 Rollout

All steps run from Management under `cloudguard-admin`, which SCPs never constrain **[O3]**.

0. **Preconditions.**
   - D-029 Accepted (done: design approved 2026-12-16).
   - The operator checks recorded, with OC-5's services reconciled against G4's exemption
     list in the code PR.
   - The code PR merged with CI green.
   - The Lab Phase 1 roots migrated:
     - `wazuh-runtime-identity` with a no-change plan
     - `wazuh-project`, whose state is empty, on the S3 backend, with its migration step 4b
       (the empty-state check) passed
   - Explicit authorization for the apply.
1. **Init.**
   `terraform -chdir=terraform/organization/scps init -reconfigure -input=false -backend-config="$BOOT/backend.management.hcl" -backend-config="key=organization/scps/terraform.tfstate"`,
   then `lockcheck terraform/organization/scps`. It must print `lockcheck PASS`.
2. **Plan to a file**, for wave 1:
   `terraform plan -out=2a7-wave1.tfplan` with `sandbox_attachments = ["baseline","root"]`.
   - Expect `5 to add, 0 to change, 0 to destroy`: three policies and two attachments.
   - Review `terraform show 2a7-wave1.tfplan`. Each attachment's `target_id` is the Sandbox
     OU (compare with OC-1, masked). Each `content` matches `policies/*.json`.
3. **Apply the saved plan** after review: `terraform apply 2a7-wave1.tfplan`. Record the time.
4. **Read-back.**
   - `aws organizations list-policies-for-target --target-id <ou-…> --filter SERVICE_CONTROL_POLICY --query 'Policies[].Name'`
     shows `FullAWSAccess` plus the two.
   - `aws organizations describe-policy --policy-id <p-…> --query Policy.Content` matches the
     file once both are minified.
5. Run the tests ([section 6](#6-test-plan)).
6. **Wave 1b:** the same plan, apply and read-back steps for `region`, then the G4 tests.
7. **Record** in CURRENT_STATE: times, plan summaries, every test result and the trail
   evidence. Then update D-029's status to "Accepted, applied <date>", as D-028 was. Then
   2A.8 may proceed.

### 7.2 Rollback

- **Emergency, fastest.** From Management (`cloudguard-admin`, after the STS check), detach
  only the offending policy:

  ```bash
  aws organizations detach-policy --policy-id "$POLICY_ID" --target-id "$SANDBOX_OU_ID"
  aws organizations list-policies-for-target --target-id "$SANDBOX_OU_ID" \
    --filter SERVICE_CONTROL_POLICY --query 'Policies[].Name'
  ```

  - **Time to take effect.** AWS documents that an **attach** "takes effect immediately"
    **[O7]**. No statement about **detach** was found (UNVERIFIED, U2), so expect
    immediate-to-minutes.
  - Confirm by re-running the call that failed, until it succeeds.
  - Then reconcile code in a PR: remove the key from `sandbox_attachments`. The next plan
    shows no changes, because the attachment is already gone. **Until that PR merges, don't
    apply this root**, or it would re-attach the policy.
- **Planned.** Remove the key from `sandbox_attachments`, plan (only that one attachment is
  destroyed), review, and apply the saved plan.
- **Never** detach `FullAWSAccess` or disable the SCP policy type (CURRENT_STATE, Do NOT).
  Policy objects carry `prevent_destroy`. Deleting one needs a reviewed `removed` block.
- **Lockout is not possible from these policies.** Management isn't subject to them, and
  `OrganizationAccountAccessRole` is exempt from G3 and G4 for repairs inside Lab.

### 7.3 Noticing breakage

- **Immediately.** Any Lab CLI or console error that mentions "service control policy". The
  regression set R-0 to R-5 is run right after each wave.
- **From the trail.** A `trail_events.py` pass over Lab's prefix for the window since
  `START_2A7`. With the optional `--errors` mode, that's one command listing every denial.
- **Later.** The next authorized runtime deploy (R-7) exercises SSM, ECR, S3 and IMDS for
  real. 2B adds alerting on denial spikes.

---

## 8. Operator checks

Run these before the code PR. **All are read-only, under the `cloudguard-readonly-*` profiles**
(OC-8 may need `lab`). Use the same STS check and masking as the RUNBOOK
(`mask() { sed -E 's/[0-9]{8}([0-9]{4})/…\1/g'; }`). Record results with IDs masked.

| ID | Profile | Command(s) | Why |
| --- | --- | --- | --- |
| OC-1 | `cloudguard-readonly-mgmt` | `ROOT=$(aws organizations list-roots --query 'Roots[0].Id' --output text)`; `aws organizations list-roots --query 'Roots[0].PolicyTypes'`; `OU=$(aws organizations list-organizational-units-for-parent --parent-id "$ROOT" --query "OrganizationalUnits[?Name=='Sandbox'].Id" --output text)`; `aws organizations list-policies-for-target --target-id "$OU" --filter SERVICE_CONTROL_POLICY --query 'Policies[].Name'`; `aws organizations list-policies --filter SERVICE_CONTROL_POLICY --query 'Policies[].Name'` | Only SCPs enabled. Exactly one Sandbox OU. Only `FullAWSAccess` attached and existing. Confirms the attachment count (U1). |
| OC-2 | `cloudguard-readonly-lab` | `aws iam list-users --query 'length(Users)'`; `aws iam list-roles --query "Roles[?!starts_with(Path,'/aws-reserved/') && !starts_with(Path,'/aws-service-role/')].RoleName"` | G2 assumes no IAM users. Lists the non-SSO roles that the guardrails would apply to. |
| OC-3 | `cloudguard-readonly-lab` | `aws iam get-role --role-name OrganizationAccountAccessRole --query 'Role.AssumeRolePolicyDocument.Statement[0].Condition' \| mask`; `aws iam list-role-tags --role-name OrganizationAccountAccessRole --query 'Tags[].Key'` | The D-028 condition is still in place. The tag key `cloudguard-scp-probe` doesn't exist, so G3-A and G3-D are no-ops. |
| OC-4 | `cloudguard-readonly-lab` | For each Region from `aws ec2 describe-regions --query 'Regions[].RegionName' --output text`: `aws ec2 describe-instances --region "$r" --query 'length(Reservations)'`, `aws ec2 describe-vpcs --region "$r" --filters Name=is-default,Values=false --query 'length(Vpcs)'`, `aws lambda list-functions --region "$r" --query 'length(Functions)'`. Plus `aws s3api list-buckets --query 'Buckets[].Name' \| mask` and each bucket's `get-bucket-location`. | Shows what Lab holds outside `us-east-2` before G4 makes it hard to manage. Expect nothing beyond default VPCs. |
| OC-5 | `cloudguard-readonly-lab` | For `us-east-1` and `us-west-2`: `aws cloudtrail lookup-events --region "$r" --start-time "$(date -u -d '-90 days' +%FT%TZ)" --query 'Events[].EventSource' --output text \| tr '\t' '\n' \| sort \| uniq -c` (macOS: `date -u -v-90d`) | Which services Lab principals actually used outside `us-east-2` in the last 90 days. G4's exemption list is final only after this check: any service it shows that isn't exempted must be added with a justification, or explained, in the code PR ([G4](#g4--region-restriction-to-us-east-2)). |
| OC-6 | `cloudguard-readonly-lab` | `v=$(aws iam get-policy --policy-arn arn:aws:iam::aws:policy/PowerUserAccess --query Policy.DefaultVersionId --output text)`; `aws iam get-policy-version --policy-arn arn:aws:iam::aws:policy/PowerUserAccess --version-id "$v" --query 'PolicyVersion.Document.Statement[].[Effect,NotAction,Action]'` | Confirms `LabOperator` lacks `organizations:LeaveOrganization`. That's G1-D's double safety. |
| OC-7 | `cloudguard-readonly-lab` | `aws iam list-roles --path-prefix /aws-reserved/sso.amazonaws.com/ --query 'Roles[].[Path,RoleName]' --output text \| sed -E 's/_[0-9a-f]{16}$/_…/'` | The three SSO role names and their path match G4's `CloudGuardReadOnly` pattern. |
| OC-8 | `cloudguard-readonly-lab`, or `lab` if denied | `aws ec2 get-instance-metadata-defaults --region us-east-2` | The current account-level IMDS default. It feeds the 2A.3 account-settings follow-up, which sets `httpTokensEnforced` ([Q5](#9-architect-decisions-2026-12-16)). |
| OC-9 | `cloudguard-readonly-lab` | `aws ec2 get-snapshot-block-public-access-state --region us-east-2`; `aws ec2 get-image-block-public-access-state --region us-east-2`; `aws ec2 get-ebs-encryption-by-default --region us-east-2`; `aws s3control get-public-access-block --account-id "$CLOUDGUARD_LAB_ACCOUNT_ID" 2>&1 \| mask` | The G6 baseline. Re-run immediately before wave 2. |
| OC-10 | after the first SCP deny (G2-D); `security-admin` | Pull that event's log file (`trail_pull` Lab `us-east-1`) and print only whether its `errorMessage` contains "service control policy" | Settles U5. It decides whether the `--errors` mode can classify SCP denials. |

---

## 9. Architect decisions (2026-12-16)

The architect reviewed this design on 2026-12-16 and decided every question that was open.
Each decision is carried into the sections it affects and into
[D-029](../DECISIONS.md#d-029--baseline-scps-2a7). **No policy JSON changed as a result.**

1. **`OrganizationAccountAccessRole` as the single privileged exemption** (G3, G4, and later
   G5 and G6).
   **Decided: Accepted.** `OrganizationAccountAccessRole` is the single privileged exemption,
   with the exact ARN as written: `arn:aws:iam::*:role/OrganizationAccountAccessRole`. It ties
   guardrail exemptions to D-028's trust. Any Management administrator who reaches the role
   bypasses G3 and G4 in members, which D-028 already accepts.
2. **`CloudGuardReadOnly` fully exempt from G4.**
   **Decided: Accepted.** The full exemption stands, valid **only while the permission set
   stays `SecurityAudit`-only. Any change to that permission set must revisit G4.**
3. **`us-east-1` workload needs** (the Chillstepdudes alerting path and all of SprintOps run
   in `us-east-1`).
   **Decided: Deferred to 2A.8/Phase 5. No effect on the pilot.** The architect's lean:
   - Production allows `us-east-1` for the CloudFront-tied services: `acm`, `wafv2`,
     CloudWatch alarms on CloudFront metrics, `sns`, and `lambda` for alerting.
   - SprintOps redeploys to `us-east-2` when it moves to Development.

   This still decides when G4 can attach to NonProduction and Production
   ([section 1.3](#13-later-attachment-plan)).
4. **Member-root break-glass under G8.**
   **Decided: Accepted.** Detaching `cloudguard-deny-root-longterm` is a step of the
   member-root break-glass path. The code PR adds it to the break-glass table, with the
   re-attach step and the trail evidence ([G8](#g8--deny-the-member-root-users-long-term-credentials-d-024-safe)).
5. **IMDSv2 enforcement layer.**
   **Decided: the SCP (G7) plus the account default `httpTokensEnforced`**, set by the 2A.3
   account-settings follow-up. OC-8 feeds it. **No declarative policies for now.**
6. **G5 for Security: protect the org-trail log bucket with an SCP or an RCP?**
   **Decided: both, for different jobs, neither in the pilot.**
   - A later SCP on the Security OU (the G5 extension) stops Security's own administrators
     changing the log-bucket policy.
   - The 2A.10 RCP handles access from outside the organization.
   - The existing `DenyLogDeletion` bucket policy statement stays.

   2B's enrollment exemptions stay with 2B's design ([G5](#g5--protect-security-services-and-org-trail-resources-deferred)).
7. **G8-D live test.**
   **Decided: Declined.** G8-D is not run and not authorized. G8 rests on AWS's documented
   pattern plus the G8-A allow test. The optional procedure is removed from
   [section 6.1](#61-per-guardrail-tests).
8. **2A.8 baseline role.**
   **Decided: `OrganizationAccountAccessRole` applies the 2A.8 baseline.** It's already
   exempt. A dedicated provisioning role is a 2A.13 question; if one is created, it must be
   added to the G3 and G6 exemptions then.
9. **SES SMTP or other IAM-user needs in Production.**
   **Decided: Out of scope.** Prefer the SES API with a role. Any IAM-user exception would be
   path-scoped, Production only, and decided in Phase 5.
10. **Attachment level for workloads.**
    **Decided: mixed.**
    - `cloudguard-baseline` and `cloudguard-deny-root-longterm` attach **once at the
      Workloads OU**, inherited by NonProduction and Production.
    - `cloudguard-region-us-east-2` attaches **per leaf OU** (NonProduction, Production),
      because Production will need `us-east-1` exceptions.

    See [section 1.3](#13-later-attachment-plan) and the per-target counts in
    [section 4](#4-packaging).

---

## 10. Sources

Checked 2026-12-16.

| Tag | Source | Used for |
| --- | --- | --- |
| O1 | [Organizations quotas: minimum and maximum values](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_reference_limits.html#min-max-values) | 10,240-character SCP limit. The console strips whitespace; the API/SDK saves the document exactly as sent. 10,000 SCPs per organization. Five OU levels. |
| O2 | [Organizations quotas: policies](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_reference_limits.html#min-max-policies) | 10 SCPs per root, OU and account; hard limits; only direct attachments count; at least one SCP per entity. RCPs: 5,120 characters, 5 per target. |
| O3 | [Service control policies](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps.html#scp-effects-on-permissions) | SCPs affect member users and roles including root; not the management account; not service-linked roles; they don't affect resource-based policies directly; delegated administrators are affected. |
| O4 | [Tasks and entities not restricted by SCPs](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps.html#not-restricted-by-scp) | Exception list |
| O5 | [SCP syntax](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps_syntax.html) | Supported elements; `Principal`/`NotPrincipal` unsupported; resource ARNs allowed in Deny (Allow uses `*` only) |
| O6 | [SCP evaluation](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps_evaluation.html) | Allow needed at every level; a Deny at any level wins; `FullAWSAccess` attached everywhere by default |
| O7 | [Attaching an SCP](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps_attach.html) | "The policy change takes effect immediately"; `attach-policy` CLI |
| I1 | [IAM condition keys: `aws:RequestedRegion`](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_condition-keys.html#condition-keys-requestedregion) | IAM calls always go to `us-east-1`. The same page documents `ec2:RoleDelivery`. |
| I2 | [IAM condition keys: `aws:PrincipalArn`](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_condition-keys.html#condition-keys-principalarn) | Role and root ARN forms; root ARN usable in SCPs |
| I3 | [IAM condition keys: `aws:AssumedRoot`](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_condition-keys.html#condition-keys-assumedroot) | Present only for `AssumeRoot` credentials; the SCP that denies long-term root credentials and leaves `AssumeRoot` sessions alone |
| I5 | [Privileged tasks](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_root-user-privileged-task.html), [task policies](https://docs.aws.amazon.com/IAM/latest/UserGuide/security-iam-awsmanpol.html) | Task policies and their actions (`IAMCreateRootUserPassword` → `iam:CreateLoginProfile`, and so on) |
| I6 | [STS `AssumeRoot`](https://docs.aws.amazon.com/STS/latest/APIReference/API_AssumeRoot.html) | The global endpoint is not supported (use a regional one); 900-second maximum |
| E1 | [EC2 example policies: instance metadata](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ExamplePolicies_EC2.html#iam-example-instance-metadata) | IMDSv2 statements; the four policies can be combined as an SCP. **The JSON was read from a summary (U4).** |
| E2 | [Configure IMDS for new instances](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/configuring-IMDS-new-instances.html) | Account-level IMDSv2 enforcement, directly or through a declarative policy |
| E3 | [Snapshot block public access](https://docs.aws.amazon.com/ebs/latest/userguide/block-public-access-snapshots.html), [permissions](https://docs.aws.amazon.com/ebs/latest/userguide/block-public-access-snapshots-perms.html) | `ec2:EnableSnapshotBlockPublicAccess`, `ec2:DisableSnapshotBlockPublicAccess`, `ec2:GetSnapshotBlockPublicAccessState`; modes; "does not prevent private snapshot sharing" |
| E4 | [AMI block public access](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/manage-block-public-access-for-amis.html) | `EnableImageBlockPublicAccess`, `DisableImageBlockPublicAccess`, `GetImageBlockPublicAccessState` |
| S3 | [S3 Block Public Access](https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html) | `s3:PutAccountPublicAccessBlock` for put **and** delete |
| C1 | [CloudFront: alternate domain and HTTPS requirements](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/cnames-and-https-requirements.html) | ACM certificates for CloudFront in `us-east-1` |
| W1 | [How AWS WAF works with resources](https://docs.aws.amazon.com/waf/latest/developerguide/how-aws-waf-works-resources.html) | CloudFront web ACLs in `us-east-1` |
| G-IAM, G-ORG, G-R53, G-BIL, G-SUP | Endpoint pages for [IAM](https://docs.aws.amazon.com/general/latest/gr/iam-service.html), [Organizations](https://docs.aws.amazon.com/general/latest/gr/ao.html), [Route 53](https://docs.aws.amazon.com/general/latest/gr/r53.html), [Billing and Cost Management](https://docs.aws.amazon.com/general/latest/gr/billing.html), [Support](https://docs.aws.amazon.com/general/latest/gr/awssupport.html) | Global or `us-east-1` endpoints |
| SA-CT, SA-GD, SA-SH, SA-CFG, SA-AA, SA-ORG, SA-IAM | Service Authorization Reference: [CloudTrail](https://docs.aws.amazon.com/service-authorization/latest/reference/list_awscloudtrail.html), [GuardDuty](https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazonguardduty.html), [Security Hub](https://docs.aws.amazon.com/service-authorization/latest/reference/list_awssecurityhub.html), [Config](https://docs.aws.amazon.com/service-authorization/latest/reference/list_awsconfig.html), [Access Analyzer](https://docs.aws.amazon.com/service-authorization/latest/reference/list_awsiamaccessanalyzer.html), [Organizations](https://docs.aws.amazon.com/service-authorization/latest/reference/list_awsorganizations.html), [IAM](https://docs.aws.amazon.com/service-authorization/latest/reference/list_awsidentityandaccessmanagementiam.html) | Action names in G1, G2, G3 and G5. Four IAM role actions were confirmed only in X4 (U10). |
| X1–X8 | AWS's [SCP example repository](https://github.com/aws-samples/service-control-policy-examples): [Region](https://github.com/aws-samples/service-control-policy-examples/blob/main/Region-controls/Deny-access-to-AWS-based-on-the-requested-AWS-region.json) (X1), [leave organization](https://github.com/aws-samples/service-control-policy-examples/blob/main/Privileged-access-controls/Deny-member-accounts-from-leaving-your-AWS-organization.json) (X2), [IAM user actions](https://github.com/aws-samples/service-control-policy-examples/blob/main/Privileged-access-controls/Deny-critical-IAM-user-actions.json) (X3), [protect specific roles](https://github.com/aws-samples/service-control-policy-examples/blob/main/Privileged-access-controls/Deny-modifications-to-specific-IAM-roles.json) (X4), [security services folder](https://github.com/aws-samples/service-control-policy-examples/tree/main/Deny-changes-to-security-services) (X5), [AMI block public access](https://github.com/aws-samples/service-control-policy-examples/blob/main/Service-specific-controls/Amazon-EC2/Deny-users-from-disabling-block-public-access-on-AMIs.json) (X6), [EBS default encryption](https://github.com/aws-samples/service-control-policy-examples/blob/main/Protect-cloud-platform-resource/Deny-disabling-default-EBS-encryption.json) (X7), [root credentials in members](https://github.com/aws-samples/service-control-policy-examples/blob/main/Privileged-access-controls/Prevent-root-credentials-management-in-member-accounts-in-AWS-Organizations.json) (X8) | Statement patterns. The Organizations SCP example pages wouldn't load during this check and link to this repository. |

### 10.1 Unverified items

| ID | Claim | Covered by |
| --- | --- | --- |
| U1 | `FullAWSAccess` counts toward the 10-per-target limit. Likely, since it's attached directly **[O2]**. | OC-1 count. The plan leaves 5–6 free anyway. |
| U2 | How fast a **detach** takes effect (attach is "immediately" **[O7]**). The detach page didn't load. | Rollback step "re-run the failing call" |
| U3 | SCPs apply to `AssumeRoot` sessions, and their `aws:PrincipalArn` is `arn:aws:iam::<acct>:root`. Inferred from AWS's own `aws:AssumedRoot` SCP **[I3]**. | G8-A (allow) works either way. The live deny test G8-D was declined (Q7), so the deny side rests on AWS's documented pattern. |
| U4 | The exact JSON of `RequireImdsV2AtLaunch` and `DenyImdsV1OnExistingInstances` (`ec2:MetadataHttpTokens`, `ec2:Attribute/HttpTokens`) and how they behave when a request omits metadata options. Read from a summary of **[E1]**. | The code PR checks it against the live page. G7-A and G7-D dry-runs. R-7. |
| U5 | CloudTrail `errorMessage` carries "service control policy", and EC2 dry-run calls are logged | OC-10; the G7 trail check |
| U6 | The IAM policy simulator includes SCPs | G2-D2 calibration before relying on G1-D2 |
| U7 | The STS global endpoint reports `us-east-1`; the Health and CUR endpoints; why AWS exempts `s3:ListAllMyBuckets` | The G4-A2 tests. Exemptions are kept per AWS's example **[X1]**. |
| U8 | IAM evaluates authorization before checking that the user exists (`create-access-key` on a missing user) | Harmless either way. G2-D records which error came back. |
| U9 | Member accounts can't modify the org trail | Not needed for the pilot (G5 deferred). Re-checked in 2B. |
| U10 | `iam:UpdateAssumeRolePolicy`, `iam:UpdateRole`, `iam:UpdateRoleDescription`, `iam:UntagRole`: confirmed in AWS's example **[X4]**, not read in the Service Authorization Reference | `UntagRole` is exercised by G3-A and G3-D. The code PR's reviewer checks the other three in **[SA-IAM]**. |
