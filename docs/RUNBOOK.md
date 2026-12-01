# CloudGuard — Runbook

> Operational skeleton for the temporary-lab lifecycle:
> `deploy → test → validate → document → destroy`.
>
> **Status on 2026-11-30.** Migration steps 1–8 are complete. Security owns
> `ami-0c65176e77736e736` in `us-east-2`. Lab can see it and has launch permission.
> The Management Packer stack was retired and the historical AMI and snapshot were retained.
> The Lab IAM identity and Security artifact infrastructure and grants are live verified.
> Wazuh 4.14.7 artifacts (B2/B3) were published and verified in Security. Lab runtime
> deployment and validation await separate authorization.
> See [CURRENT_STATE.md](CURRENT_STATE.md).

All commands assume repo root `cloud-secops-lab/` and AWS credentials for the target account
already configured (`aws sts get-caller-identity` succeeds).

> **Publication gate complete.** The three images and 14 objects are verified in Security.
> Step 5 covers the separately authorized Lab runtime plan and apply. End-to-end bootstrap
> and service health remain pending. See [publication evidence](CURRENT_STATE.md#november-30-security-publication-evidence).

---

## 0. Prerequisites

| Requirement | Check | Status (operator workstation, 2026-09-06) |
| --- | --- | --- |
| AWS CLI v2 | `aws --version` | **verified — `aws-cli/2.36.37`** |
| AWS Session Manager plugin (required — Packer tunnels the builder over SSM) | `session-manager-plugin --version` | **verified — `1.2.835.0`** |
| Terraform `>= 1.7.0` | `terraform version` | **verified — `v1.16.1`** |
| Packer `>= 1.9` (Amazon plugin `github.com/hashicorp/amazon v1.8.2`) | `packer version` | **verified — installed; `packer init`/`validate` pass** |
| Profiles for the three accounts (IAM Identity Center) | `aws sts get-caller-identity` per profile | `cloudguard-admin` (Management), `security-admin` / `security` (Security), `lab-admin` / `lab` (Lab) |
| Packer execution-role ARN (PB-4 / [DECISIONS.md](DECISIONS.md) D-013) | `TF_WORKSPACE=security terraform -chdir=terraform/packer-build output -raw packer_execution_role_arn` (required Packer var, no default) | created by the Security `terraform apply`; Packer assumes it via `assume_role` |
| Lab account ID (cross-account AMI share — D-015) | `PKR_VAR_lab_account_id` (required Packer var, no default; non-secret account metadata) | operator-supplied at build time |
| Docker (only if publishing Wazuh images locally — blocker B2) | `docker version` | not required for the AMI build |

The Terraform roots default to `us-east-2`. Each root uses its target account's credentials.
Packer requires the Lab account ID for image and snapshot sharing. The Lab identity root
requires the Security account ID to scope its ECR and S3 permissions.

**Identity / account model** ([DECISIONS.md](DECISIONS.md) D-014 / D-013):

| Account | Admin permission set | Operator permission set | Runs |
| --- | --- | --- | --- |
| Management | `cloudguard-admin` | — | Organizations, SSO, billing and governance |
| Security | `security-admin` | `security` → `CloudGuardOperator` | `terraform apply` of `packer-build/` + `wazuh-artifacts/`; routine `packer build` (assumes `cloud-secops-lab-packer-execution-role`) |
| Lab | `lab-admin` | `lab` → `LabOperator` | `wazuh-runtime-identity/` (persistent IAM) and `wazuh-project/` (disposable runtime) |

---

## M. Migration to the three-account model (D-014 / D-018)

Steps 1–8 are complete. The Security build stack, Lab AMI share, Lab IAM identity, and
Security artifact infrastructure were verified in AWS. The earlier Lab launch and SSM smoke
test are operator-reported. Step 8 published and verified the Wazuh 4.14.7 artifacts.

```bash
# 1. Persistent Packer build infrastructure in Security — COMPLETE, live verified.
AWS_PROFILE=security-admin TF_WORKSPACE=security terraform -chdir=terraform/packer-build output

# 2. Security AMI ami-0c65176e77736e736 — available in us-east-2.
#    The bake and earlier smoke test are operator-reported. See section 1b for future builds.

# 3. Confirm the private AMI launch permission to Lab.  — LIVE VERIFIED
AWS_PROFILE=security aws ec2 describe-image-attribute --region us-east-2 \
  --image-id ami-0c65176e77736e736 --attribute launchPermission

# 4. From the Lab account, confirm Lab can see / launch the shared AMI + SSM smoke test:
#    — DONE (operator-reported)
AWS_PROFILE=lab-admin aws ec2 describe-images --region us-east-2 --image-ids ami-0c65176e77736e736

# 5. Management Packer retirement — COMPLETE (2026-11-22).
#    The locked destroy in account 339712836328, workspace default, removed 12 resources.
#    The default state is empty and the old AMI and snapshot were retained.

# 6. Persistent Lab runtime identity — COMPLETE (2026-11-22).
#    Lab account 840514731626, workspace default. Five IAM resources verified.
#    Read the live outputs from the local Lab identity state.
AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-runtime-identity output -raw wazuh_runtime_role_arn
AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-runtime-identity output -raw wazuh_runtime_instance_profile_name

# 7. Persistent Security artifact layer — COMPLETE (2026-11-22).
#    Security account 641328361976, workspace default. Ten live resources verified.
#    Read the verified outputs. Step 8 populated the three repositories and bucket.
AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-artifacts output -raw ecr_registry
AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-artifacts output -json ecr_repository_urls
AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-artifacts output -raw artifact_bucket_name

# 8. Publish the Wazuh 4.14.7 image mirror (B2) and configuration bundle (B3).
#    COMPLETE (2026-11-30). Three ECR digests and 14 S3 object checksums verified.

# 9. Deploy the disposable Wazuh runtime in LAB, supplying step 6's instance-profile name and
#    step 7's registry/bucket outputs (D-017/D-018) — section 5. This is the LAST step; no
#    earlier root needs to be touched again.  — NOT DONE
```

> **Terraform state.** Verify the AWS account with STS and pin the workspace independently.
> The Security Packer root uses `security`. The Security artifact root uses `default`, and
> both Security roots use `security-admin`. The Lab identity root uses `lab-admin` with
> its own `default` state. Preserve these states, `.terraform/`, and the retired Management
> state backups. The historical Management AMI `ami-0b1bf8942dfc0daf1` and snapshot
> `snap-06190f206958fd70a` remain available for rollback. See the
> [state map](CURRENT_STATE.md#aws-accounts-workspaces-and-local-state) for exact paths.
>
> **Dependency order is one-directional (D-018):** `wazuh-runtime-identity` → `wazuh-artifacts`
> → `wazuh-project`. No root here is ever applied twice for a dependency reason — if you find
> yourself re-applying an earlier root to pick up a later root's output, something is wrong;
> see [CURRENT_STATE.md](CURRENT_STATE.md) → *Dependency order*.

---

## 1. Build the Wazuh base AMI (Packer) — Security infrastructure verified

### 1a. Provision the persistent Packer build infrastructure (one-time per account; bootstrap)

```bash
# Bootstrap: run this apply with the security-admin permission set (AdministratorAccess in
# Security — deliberate, one-off). It creates the build VPC/subnet/IGW/route/SG/instance
# profile AND the Packer execution role — the persistent role Packer uses thereafter.
terraform -chdir=terraform/packer-build fmt -check
terraform -chdir=terraform/packer-build init       # selects hashicorp/aws 6.57.1 (committed lock file)
terraform -chdir=terraform/packer-build validate
AWS_PROFILE=security-admin TF_WORKSPACE=security terraform -chdir=terraform/packer-build apply
AWS_PROFILE=security-admin TF_WORKSPACE=security terraform -chdir=terraform/packer-build output
```

- The persistent stack is applied in the Security `security` workspace. Verify STS
  resolves to Security before running Terraform. Use `security-admin` for any authorized
  changes to this root.
- The execution role has **no** permission over its own IAM role or the build
  VPC/subnet/IGW/SG/route table (bootstrap boundary, D-013) — which is why the `apply`
  uses `security-admin`, not the execution role. Routine `packer build`s (step 1b) run as
  `security` and do **not** touch this root.
- This root is **persistent supporting infrastructure** — do **not** `terraform destroy` it
  as part of the Wazuh runtime deploy→test→validate→destroy cycle
  ([DECISIONS.md](DECISIONS.md) D-012).
- Cost: VPC, subnet, Internet Gateway, route table, security group and IAM only — **no
  hourly or data-processing charge**. Cost is incurred only by the ephemeral builder Packer
  creates during a build.
- Non-overlapping CIDR: build VPC `10.10.0.0/24` vs. Wazuh runtime `10.0.0.0/16`.

### 1b. Build the AMI

Base credentials are a normal `security` (CloudGuardOperator) SSO session; Packer then
`assume_role`s the execution role for all AWS work. **Both** `PKR_VAR_packer_execution_role_arn`
and `PKR_VAR_lab_account_id` are required (no defaults).

```bash
aws sso login --profile security          # CloudGuardOperator in Security — no admin
cd packer

export PKR_VAR_packer_execution_role_arn="$(AWS_PROFILE=security-admin TF_WORKSPACE=security terraform -chdir=../terraform/packer-build output -raw packer_execution_role_arn)"
export PKR_VAR_lab_account_id=840514731626   # verified Lab account ID

packer fmt -check .
packer init .        # installs github.com/hashicorp/amazon v1.8.2
packer validate .    # fails if either PKR_VAR_* is unset (any 12-digit value validates lab_account_id)
AWS_PROFILE=security packer build .
# resulting AMI name: cloud-secops-wazuh-<timestamp>; shared to the Lab account by launch permission (D-015)
```

The equivalent sequence ran end-to-end **in Management** on 2026-09-07 (before the AMI-share
config existed): assume-role → build-VPC/subnet/SG discovery → temp key pair + builder
launch → Session Manager port-forward tunnel → `install-wazuh-base.sh` → AMI register →
source instance terminated → temp key pair deleted. Evidence AMI: `ami-0b1bf8942dfc0daf1`
(`us-east-2`, **Management**) — historical validation evidence, not a config constant, not
the future Security AMI. The first Security build additionally exercises `ami_users` /
`snapshot_users` → if it hits `AccessDenied` on `ec2:DescribeImageAttribute` (or similar),
add **only** that action to the execution-role policy, per D-013 / D-015.

`packer_execution_role_arn` and `lab_account_id` have **no defaults** and **no AWS account
ID is committed** to the Packer config — the operator supplies the role ARN from the
Terraform output above and the Lab account id via `PKR_VAR_lab_account_id`. No keys or
usernames are embedded; the base credentials come entirely from `AWS_PROFILE=security` / an
active SSO session for the `security` permission set.

**How the builder is placed** ([packer/wazuh-ami.pkr.hcl](../packer/wazuh-ami.pkr.hcl)):
Packer first `assume_role`s `cloud-secops-lab-packer-execution-role` (session name
`cloudguard-packer-build`) from the operator's base credentials, then does all AWS work with
that role. It finds the build VPC / subnet / security group by **deterministic tag
filters** —
`tag:Project = cloud-secops-lab` + `tag:Purpose = packer-build` + a resource-specific
`tag:Name` (`cloud-secops-lab-packer-build-{vpc,subnet,sg}`). `subnet_filter` has **no**
`most_free`/`random`, so if a filter ever matched more than one resource the build
**aborts** instead of guessing. It attaches the
`cloud-secops-lab-packer-build-ssm-profile` instance profile, **explicitly** associates a
public IPv4 (egress only — the subnet does not auto-assign), reaches the builder through
**SSM Session Manager** (`ssh_interface = "session_manager"`; no inbound SSH; the SG has no
ingress) — the tunnel is opened with the **`AWS-StartPortForwardingSession`** document
(confirmed by the validated build) — and requires **IMDSv2**.

**Bake-script status** ([packer/scripts/install-wazuh-base.sh](../packer/scripts/install-wazuh-base.sh)):
a true bake-time provisioner (B1 fixed) — base packages, Docker Engine + Compose plugin,
AWS CLI v2, persisted `vm.max_map_count=262144`, Docker enabled at boot, `ubuntu` in the
`docker` group, SSM agent enable, verification block. **No** Wazuh application state
([DECISIONS.md](DECISIONS.md) D-011).

**Packer prerequisite status — all COMPLETE (2026-09-07):**

- **PB-1 / D-012 — COMPLETE.** Build network implemented, locally validated, `apply`-d, and
  exercised by a successful `packer build`. Tag filters resolve to exactly one resource each.
- **PB-2 — COMPLETE.** `.gitattributes` forces `*.sh` / `*.tftpl` / `*.tf` / `*.hcl` to LF;
  exercised by the build.
- **PB-3 — COMPLETE.** The base build confirmed `amazon-ssm-agent` present, enabled and
  active on Canonical Ubuntu 24.04 (the bake script enables it via
  `snap start --enable amazon-ssm-agent`, deb-unit fallback, hard-fail if absent — D-001).
- **PB-4 / D-013 — COMPLETE.** The least-privilege execution role
  ([terraform/packer-build/packer-execution-role.tf](../terraform/packer-build/packer-execution-role.tf))
  is applied; Packer assumes it via `assume_role` (required `packer_execution_role_arn` var
  from `terraform output`). The first build exposed exactly one missing entry —
  `ssm:StartSession` on `AWS-StartPortForwardingSession` — added narrowly; the subsequent
  build succeeded end-to-end. If the `amazon-ebs` config ever changes, re-derive the policy
  and add only the specific denied action/document one at a time — never `ec2:*` / `ssm:*` /
  all documents. Full action list in [CURRENT_STATE.md](CURRENT_STATE.md) PB-4.

---

## 2. Validate the AMI (smoke test)  — ✅ Done in Management (2026-09-07) and again in Security (operator-reported)

The Management-account AMI `ami-0b1bf8942dfc0daf1` was smoke-tested via a manual EC2 instance
reached over Session Manager and **validated** on 2026-09-07. Per the operator, this was
**repeated against the new Security-owned AMI** and the Lab-launched instance
(migration section M steps 2 and 4) — not independently verified in this pass:

- AMI visible: `aws ec2 describe-images --owners self --filters 'Name=name,Values=cloud-secops-wazuh-*' --region us-east-2`
- On a throwaway instance, confirm: `docker --version`, `docker compose version`,
  `aws --version` (`aws-cli/2.*`); `sysctl -n vm.max_map_count` → `262144`;
  `systemctl is-enabled docker` → `enabled`; `systemctl is-active docker` → `active`;
  `snap services amazon-ssm-agent` enabled + active; `ubuntu` in the `docker` group;
  `/var/log/cloudguard-ami-build.txt` present with the expected build marker.
- Terminate the throwaway instance.

Management-account bake output (2026-09-07): Docker 29.8.0, Docker Compose v5.5.1, AWS CLI
v2.36.40, `vm.max_map_count=262144`. `var.wazuh_ami_id` in the runtime root has no default;
supply the **Security-owned, Lab-shared** AMI id at runtime-deploy time (step 5).

---

## Steps 3–5 — Security artifacts and Lab runtime deployment

> Migration steps 6–8 provide the verified Lab identity, Security grants, and artifacts.
> Use their outputs for the separately authorized Lab runtime deployment. Actual Lab ECR
> pulls and S3 sync will be verified during first boot.

### 3. Stage the Wazuh configuration bundle

Run the local commands from the repository root on Linux or WSL. Staging uses Python
3.12+, Bash with GNU utilities, a Linux Docker Engine 29 with its containerd image store,
and Docker Compose 5.4+. GitHub and Docker Hub are used by staging to fetch the pinned tool
sources and generator image. The previews require no AWS profile.

```bash
python3 scripts/wazuh_artifacts.py mirror preview
python3 scripts/prepare_wazuh_bundle.py
python3 scripts/wazuh_artifacts.py bundle preview
python3 -m unittest discover -s scripts -p 'test_*.py' -v
sha256sum .cloudguard-build/bundle/manifest.sha256
```

The [Wazuh source tree](../wazuh/) derives from `wazuh-docker` `v4.14.7` commit
`adcc5b57d2f7edfcbe6c399272dc76fbdf12b623`. Preparation verifies the `linux/amd64`
generator image digest and the `v4.14.7` certificate-tool source and built script checksums.
It validates both Compose files and stages the allowlisted S3 files in
`.cloudguard-build/bundle/wazuh/`. The exact object keys and hashes are in the sibling
`manifest.sha256`. `SHA256SUMS` inside the payload is the checksum file the host uses.
Review and retain the staged bundle for publication. Preparation stops if that directory
already exists. Move it aside and review the new manifest if you intentionally rebuild.

To repeat the certificate test on a Linux filesystem with native ownership and modes,
copy the staged payload to a scratch directory. The test creates disposable private keys
in that directory. Use the exit trap to remove the scratch output.

```bash
scratch=$(mktemp -d)
trap 'sudo rm -rf -- "$scratch"' EXIT
cp -a .cloudguard-build/bundle/wazuh/. "$scratch/"
(
  cd "$scratch" && sha256sum --strict --check SHA256SUMS &&
  docker load --input offline/generator-image.tar.gz &&
  install -d -m 0700 config/wazuh_indexer_ssl_certs &&
  docker compose -f generate-indexer-certs.yml run --rm --pull never generator
)
```

The [runtime bootstrap](../terraform/wazuh-project/scripts/install-wazuh.sh.tftpl) syncs
`wazuh/` to `/opt/wazuh-docker/single-node/`, verifies checksums, pulls the three pinned ECR
images, and loads the generator archive. The Compose generator has no networking and
checks the CA chain, names, key pairs, owners and modes. First boot generates unique
passwords in root-owned `.runtime/` and creates the two required OpenSearch user hashes.
The manager image configures the dashboard API account and replaces the unused built-in
API account password. Cloud-init uses no shell tracing. Validate the saved file ownership
before any manual recovery. Inspect `docker compose config` with `--quiet` when credentials
are installed to avoid printing secret values.

### 4. Publish and verify in Security

The Wazuh `4.14.7` publication is complete. Use the verification commands below to
recheck the reviewed release. Any future publication requires its own authorization.
[Publication evidence](CURRENT_STATE.md#november-30-security-publication-evidence)

Publication uses AWS CLI v2 with conditional S3 `put-object` and SHA-256 checksum support,
plus Skopeo with `copy --preserve-digests`. Run from the same checkout containing the
reviewed bundle. The publisher confirms that `security-admin` resolves to Security
`641328361976` in `us-east-2`. Use a Security publisher principal with read and write
access to the three ECR repositories and the artifact prefix. Lab keeps its existing
pull and read grants.

Before requesting publication authorization, renew Security SSO if needed and run the
read-only destination checks. Confirm the caller is `641328361976`, each named repository
is `IMMUTABLE`, and the bucket has the expected owner and `us-east-2` location. Review the
listed image tags and S3 keys against the local previews before publication.

```bash
aws sso login --profile security-admin
aws --profile security-admin --region us-east-2 sts get-caller-identity --query Account --output text
aws --profile security-admin --region us-east-2 ecr describe-repositories --registry-id 641328361976 \
  --repository-names cloud-secops-lab/wazuh-manager cloud-secops-lab/wazuh-indexer cloud-secops-lab/wazuh-dashboard
for component in manager indexer dashboard; do
  aws --profile security-admin --region us-east-2 ecr list-images --registry-id 641328361976 \
    --repository-name "cloud-secops-lab/wazuh-$component"
done
aws --profile security-admin --region us-east-2 s3api get-bucket-location \
  --bucket cloud-secops-lab-artifacts-641328361976 --expected-bucket-owner 641328361976
aws --profile security-admin --region us-east-2 s3api list-objects-v2 --prefix wazuh/ \
  --bucket cloud-secops-lab-artifacts-641328361976 --expected-bucket-owner 641328361976
```

After explicit publication authorization, run these commands in order.

```bash
aws sso login --profile security-admin
python3 scripts/wazuh_artifacts.py mirror publish --profile security-admin
python3 scripts/wazuh_artifacts.py mirror verify --profile security-admin
python3 scripts/wazuh_artifacts.py bundle publish --profile security-admin
python3 scripts/wazuh_artifacts.py bundle verify --profile security-admin
```

The B2 workflow checks all destination tags before copying. It accepts matching tags,
stops on a conflict, verifies repository immutability before copying, and rehashes the
OCI manifest returned by ECR. The three `4.14.7` tags must match
[`images.json`](../wazuh/images.json). The B3 workflow checks the exact staged file set,
requires the expected bucket owner, uploads only missing objects under `wazuh/`, and
uploads `SHA256SUMS` last. It checks every SHA-256 and the final prefix contents.

If a transfer is interrupted, rerun with the same reviewed files. Matching images and
objects are reused. A guard failure requires investigating the caller, immutable tags,
prefix contents, or staged checksums. Save the failure output for review. The workflows
have no overwrite or delete operation. Record both verification results in the handoff
before requesting separate Lab runtime authorization.

The verified repository policies grant the Lab role `ecr:BatchGetImage`,
`ecr:GetDownloadUrlForLayer`, and `ecr:BatchCheckLayerAvailability`. The Lab role has its
own ECR token permission and uses these repository grants for pulls.

### 5. Review and deploy the Lab runtime

B2 and B3 publication is verified. Use the commands below after the Lab plan review
is authorized. Run the apply command only after separate authorization.

```bash
aws sso login --profile lab-admin
aws sts get-caller-identity --profile lab-admin --query Account --output text
# Expected Lab account: 840514731626

# Pull the already-created identity + Security-owned resource identifiers (section M steps
# 6 and 7 must have already run):
export TF_VAR_wazuh_runtime_instance_profile_name="$(AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-runtime-identity output -raw wazuh_runtime_instance_profile_name)"
export TF_VAR_wazuh_ecr_registry="$(AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-artifacts output -raw ecr_registry)"
export TF_VAR_wazuh_artifact_bucket_name="$(AWS_PROFILE=security-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-artifacts output -raw artifact_bucket_name)"

AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-project init
AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-project plan \
  -var "wazuh_ami_id=ami-0c65176e77736e736"
# After separate authorization and review of the current plan:
AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-project apply \
  -var "wazuh_ami_id=ami-0c65176e77736e736"
```

This is the last apply in the dependency chain (D-018). Verify image pulls, S3 sync,
certificate generation, and Wazuh health during the runtime validation.

Notes:

- Runs in the **Lab** account (`lab-admin`, or a dedicated runtime execution role later).
- `var.wazuh_ami_id` has **no default** by design. Supply the **Security-owned AMI id that
  was shared to Lab** (section M steps 2–4) via `-var`, a git-ignored `terraform.tfvars`, or
  `TF_VAR_wazuh_ami_id`.
- `var.wazuh_runtime_instance_profile_name` (from `terraform/wazuh-runtime-identity/`) and
  `var.wazuh_ecr_registry` / `var.wazuh_artifact_bucket_name` (from `terraform/wazuh-artifacts/`)
  also have **no defaults** (D-017/D-018) — this root cannot be applied without them; none
  are guessed.
- State is **local** (no remote backend) — do not delete `.terraform/` or the state file
  between plan and destroy. Do not switch this root's Terraform workspace.
- This root **owns none of**: the ECR repos, the S3 bucket (D-017 — `ecr.tf` / `storage.tf`
  removed), or the EC2 IAM role/profile (D-018 — `roles.tf` removed, moved to
  `terraform/wazuh-runtime-identity/`). The `stash@{0}` "preserve ecr comment changes" now
  targets a deleted file; it was left untouched and will conflict if popped, which is
  expected.
- **Hardening done (D-019):** dedicated security group (zero ingress; egress scoped to the
  VPC endpoints), no public IP, IMDSv2 required, encrypted `gp3` root volume (50 GB
  reference), and `instance_id` / `ssm_start_session_command` / `security_group_id` outputs.

---

## 6. Validate EC2 + SSM connectivity  — ⛔ Not yet operational (depends on 5)

Use the Lab account (`840514731626`) and the runtime's `default` workspace.

```bash
export AWS_PROFILE=lab-admin
aws sts get-caller-identity --query Account --output text
TF_WORKSPACE=default terraform -chdir=terraform/wazuh-project output -raw instance_id

aws ec2 describe-instances --region us-east-2 \
  --filters 'Name=tag:Project,Values=cloud-secops-lab' 'Name=instance-state-name,Values=running' \
  --query 'Reservations[].Instances[].InstanceId' --output text

# confirm it registered with SSM
aws ssm describe-instance-information --region us-east-2 \
  --query 'InstanceInformationList[].InstanceId' --output text

# open a shell — or just run the ready-to-paste command (D-019):
$(TF_WORKSPACE=default terraform -chdir=terraform/wazuh-project output -raw ssm_start_session_command)
```

On the instance, check the bootstrap log:

```bash
sudo cat /var/log/wazuh-user-data.log
cd /opt/wazuh-docker/single-node
sudo env ECR_REGISTRY=641328361976.dkr.ecr.us-east-2.amazonaws.com docker compose ps
```

---

## 7. SSM port-forward to the Wazuh dashboard  — ⛔ Not yet operational (depends on 6)

Compose binds the dashboard to `127.0.0.1:443` on the instance:

```bash
aws ssm start-session --region us-east-2 \
  --target i-XXXXXXXXXXXXXXXXX \
  --document-name AWS-StartPortForwardingSession \
  --parameters '{"portNumber":["443"],"localPortNumber":["8443"]}'
# then browse https://localhost:8443  (lab-issued certificate)
```

Log in as `admin` using the instance-generated `INDEXER_PASSWORD` in
`/opt/wazuh-docker/single-node/.runtime/manager.env`. Retrieve it as root over an authorized
SSM session configured for handling secrets. Keep values out of session transcripts and
evidence. Verify the port forward and login in Lab before marking this step complete.

---

## 8. Wazuh health validation  — ⛔ Not yet operational

Once reachable, confirm:

- Dashboard loads and login works.
- Indexer cluster health is green/yellow (single node).
- Manager is running and the API responds.
- (Later phases) agents report in; ingested AWS findings appear.

Capture screenshots/notes for portfolio evidence (Phase 6).

---

## 9. Security test validation  — Planned (Phases 2–6)

Not applicable in Phase 1. Will cover detection, investigation (CloudTrail + Wazuh), and
selective automated-response scenarios once those phases are built.

---

## 10. Terraform destroy — the Lab runtime only  — ⛔ Not yet operational (nothing to destroy yet)

After validation and authorization for the runtime teardown, verify `lab-admin`
resolves to `840514731626`. Reuse the four runtime inputs from step 5 and scope the
operation to the runtime root's `default` workspace.

```bash
AWS_PROFILE=lab-admin TF_WORKSPACE=default terraform -chdir=terraform/wazuh-project destroy \
  -var "wazuh_ami_id=ami-0c65176e77736e736"
```

The disposable runtime lifecycle includes teardown after validation (D-006).

> **Destroy the Lab runtime root only.** With D-016 the persistent artifact layer
> (`terraform/wazuh-artifacts/` — ECR + S3, Security account) is a **separate root/state**
> and is **not** destroyed here — published images and config **persist** between sessions
> by design. The Security Packer build root (`terraform/packer-build/`) also stays up
> (D-012). **Never** `terraform destroy` a Security root as part of the Lab validation
> cycle.
>
> Historical note: `terraform/wazuh-project/` used to define its own ECR repos and S3
> bucket. Those were **removed** (D-017) before this root was ever applied, so a normal
> `terraform destroy` here has nothing Lab-side ECR/S3 to worry about. If an **old** state
> file from before that removal is somehow still in play, check it for stray
> `aws_ecr_repository.*` / `aws_s3_bucket.wazuh_artifacts` entries before destroying and
> remove them from state / the account deliberately rather than relying on this destroy.

The real artifact bucket and ECR repos live in **Security**
(`terraform/wazuh-artifacts/`) and are never touched by this destroy.

---

## 11. Verify cleanup + cost

After destroy, confirm nothing from the **Lab Wazuh runtime** is left running (run as
`lab-admin` / `lab`). The persistent Security infrastructure
(`tag:Purpose = packer-build` / `wazuh-artifacts`) is *expected* to remain and lives in a
different account entirely:

```bash
# Wazuh runtime VPC id (Name tag distinguishes it from the build VPC)
VPC_ID=$(aws ec2 describe-vpcs --region us-east-2 \
  --filters 'Name=tag:Name,Values=cloud-secops-lab-vpc' \
  --query 'Vpcs[].VpcId' --output text)

aws ec2 describe-instances --region us-east-2 \
  --filters 'Name=tag:Name,Values=cloud-secops-lab-wazuh' 'Name=instance-state-name,Values=pending,running,stopping,stopped' \
  --query 'Reservations[].Instances[].[InstanceId,State.Name]' --output text

aws ec2 describe-vpc-endpoints --region us-east-2 \
  --filters "Name=vpc-id,Values=$VPC_ID" \
  --query 'VpcEndpoints[].VpcEndpointId' --output text

# only meaningful if VPC_ID is non-empty; the project never creates a NAT GW (D-002)
[ -n "$VPC_ID" ] && aws ec2 describe-nat-gateways --region us-east-2 \
  --filter "Name=vpc-id,Values=$VPC_ID" \
  --query 'NatGateways[].NatGatewayId' --output text
```

Cost watch items while the **Lab** runtime is deployed: the **interface VPC endpoints** and
the **Wazuh EC2 instance** carry recurring hourly (and, for endpoints, data-processing)
cost. `terraform destroy` the runtime root after each session.

The **Security and Lab-identity** roots carry **no hourly cost**: `terraform/packer-build/`
is VPC / subnet / IGW / route table / SG / IAM only; `terraform/wazuh-artifacts/` is ECR
repos + an S3 bucket (storage only); `terraform/wazuh-runtime-identity/` is IAM only.
Published ECR images and S3 objects incur storage cost and **persist by design** (D-016).
Tear any of them down only with a deliberate `terraform -chdir=terraform/<root> destroy` in
the owning account.

---

## Quick reference

| What | Where / value |
| --- | --- |
| Terraform root — Packer build network (persistent, **Security**, D-012/D-014) | [terraform/packer-build/](../terraform/packer-build/) — `security-admin` to apply — **live verified in workspace `security`** |
| Terraform root — Lab runtime IAM identity (persistent, **Lab**, D-018) | [terraform/wazuh-runtime-identity/](../terraform/wazuh-runtime-identity/) — **applied and verified** in Lab workspace `default` |
| Terraform root — ECR + S3 artifact layer + cross-account policies (persistent, **Security**, D-016/D-018) | [terraform/wazuh-artifacts/](../terraform/wazuh-artifacts/) — **applied and verified** in Security's `default` workspace. Three images and 14 objects are published and verified. |
| Terraform root — Wazuh runtime (disposable, **Lab**, D-006/D-014/D-017/D-019) | [terraform/wazuh-project/](../terraform/wazuh-project/) — `lab-admin` to apply — **not applied**; owns none of ECR/S3/IAM, requires `wazuh_runtime_instance_profile_name` / `wazuh_ecr_registry` / `wazuh_artifact_bucket_name` |
| Packer build (golden AMI, **Security**; shared to Lab per D-015) | [packer/](../packer/) — `security` profile; `PKR_VAR_packer_execution_role_arn` + `PKR_VAR_lab_account_id` required — **AMI availability and Lab share verified**. The bake and Lab smoke test are operator-reported. |
| Runtime bootstrap (user-data) | [terraform/wazuh-project/scripts/install-wazuh.sh.tftpl](../terraform/wazuh-project/scripts/install-wazuh.sh.tftpl) — ECR registry now comes from `${ecr_registry}` (Terraform), not `aws sts get-caller-identity` (D-017) |
| Region | `us-east-2` (all roots) |
| Runtime VPC CIDR | `10.0.0.0/16` · subnet `10.0.1.0/24` (Lab) · build VPC `10.10.0.0/24` (Security) |
| Artifact bucket | `cloud-secops-lab-artifacts-641328361976` (from `wazuh-artifacts` output `artifact_bucket_name`) |
| ECR registry hostname | `641328361976.dkr.ecr.us-east-2.amazonaws.com` (from `wazuh-artifacts` output `ecr_registry`) |
| Cross-account grant | `wazuh-artifacts` `var.lab_runtime_role_arn` (required) — single apply, see section M steps 6–7 |
| Wazuh version | **4.14.7** (D-009) |
| Migration | section **M** above |
| Hard blockers / gaps / open decisions | [CURRENT_STATE.md](CURRENT_STATE.md) |
