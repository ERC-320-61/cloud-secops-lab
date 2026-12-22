# Workstation setup

How to set up a workstation that can run every CloudGuard task: the CI checks locally, the
RUNBOOK blocks, and `init`/`plan` on any Terraform root. No task needs a specific machine.
Terraform state lives in the D-026 S3 backends, and the encrypted manual backups are in
`manual-backups/` (D-030). A workstation holds only the Git checkout, two kinds of
Git-ignored local files (`.env.local` and the `backend.<account>.hcl` files) and its AWS SSO
configuration.

Supported: **macOS on Apple Silicon (arm64)**, zsh as the login shell, with Homebrew; and
**Ubuntu 24.04**, natively or in WSL 2. The acceptance test at the end
([B1 and B2](#acceptance-test-b1-and-b2)) proves a workstation is ready.
[`scripts/check_workstation.sh`](../scripts/check_workstation.sh) checks the local part at
any time.

**Every session starts the same way.** On macOS a new Terminal window is zsh in your home
folder, not the repository. Before running any RUNBOOK or README block, change to the
checkout, start bash, turn off history expansion and load `.env.local`:

```bash
cd ~/code/cloud-secops-lab && bash
```

```bash
set +H
set -a; . ./.env.local; set +a
```

On Ubuntu or WSL, `cd` to the checkout and run the second block (the shell is already bash).

Nothing here calls AWS before [AWS SSO](#52-aws-sso-profiles), and nothing here changes an
AWS resource or Terraform state. The B2 plans' only write is the S3 lock they take and release.

---

## 1. Pinned versions

The pins live in the repository. This table says where; the check script reads them from
there.

| Tool | Version | Pinned in | Install from |
| --- | --- | --- | --- |
| Terraform | `1.17.2` | [`/.terraform-version`](../.terraform-version), CI `TERRAFORM_VERSION` | HashiCorp's release zip, SHA-256 checked ([2](#2-terraform-and-packer-hashicorp-release-zips)) |
| Packer | `1.16.0` | CI `PACKER_VERSION` | HashiCorp's release zip, SHA-256 checked |
| Packer Amazon plugin | `1.8.2` | `required_plugins` in [`packer/wazuh-ami.pkr.hcl`](../packer/wazuh-ami.pkr.hcl) | `packer init packer` |
| TFLint | `0.66.0` (AWS ruleset `0.50.0` in [`.tflint.hcl`](../.tflint.hcl)) | CI `TFLINT_VERSION` | GitHub release zip, checksum checked |
| checkov | `3.4.14` | CI `CHECKOV_VERSION` | `pip` in a Python 3.12 venv |
| Python | `3.12` | CI `PYTHON_VERSION` | Homebrew `python@3.12` / Ubuntu 24.04's `python3.12` |
| gitleaks | `8.30.1` | CI `GITLEAKS_VERSION` | GitHub release tarball, checksum checked |
| AWS CLI | v2 (any 2.x) | RUNBOOK prerequisites | AWS's official installer, never apt's `awscli` (v1) |
| Session Manager plugin | current | RUNBOOK prerequisites (Packer tunnels over SSM) | AWS's package |
| jq, gh, git, shellcheck, skopeo | current | used by the RUNBOOK blocks, CI and B2 publication | Homebrew / apt |
| bash | 5.x | the RUNBOOK blocks | Homebrew `bash` on macOS; Ubuntu's bash |
| GNU coreutils, sed, findutils | current | the RUNBOOK blocks use `stat -c`, `date -u -d`, `sha256sum`, `timeout`, `sed -i`, `xargs -r` | Homebrew on macOS; built in on Ubuntu |

**HCSEC-2026-64 freeze** ([CURRENT_STATE](CURRENT_STATE.md#hcsec-2026-64-response-2026-12-07)):
no new Terraform, provider, Packer or plugin versions, and no `terraform init -upgrade`.
**Never install Terraform or Packer from a snap, from Homebrew (`hashicorp/tap`), or from
any other channel that updates itself.** On 2026-12-11 a snap updated the former desktop's
Terraform to 1.17.3 during the freeze. Install the exact release zip below, and change it
only when `/.terraform-version` and CI change.

## 2. Terraform and Packer: HashiCorp release zips

First install the OS packages ([macOS](#3a-macos-arm64) or [Ubuntu](#3b-ubuntu-and-wsl)):
this block needs `curl`, `unzip` and GNU `sha256sum`. Run it from the repository root, in
bash. It downloads into a temporary directory, checks the zip against HashiCorp's
`SHA256SUMS` for that release, and installs the binary to `/usr/local/bin`.

```bash
( set -euo pipefail
  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  arch="$(uname -m | sed -e 's/^x86_64$/amd64/' -e 's/^aarch64$/arm64/')"
  hc_install() {   # name version
    local name="$1" v="$2" zip="${1}_${2}_${os}_${arch}.zip" d
    d="$(mktemp -d)"
    curl -fsSL -o "$d/$zip" "https://releases.hashicorp.com/$name/$v/$zip"
    curl -fsSL -o "$d/SHA256SUMS" "https://releases.hashicorp.com/$name/$v/${name}_${v}_SHA256SUMS"
    ( cd "$d" && grep -E " $zip\$" SHA256SUMS | sha256sum --check --strict - )
    unzip -o -q "$d/$zip" "$name" -d "$d"
    sudo install -d -m 0755 /usr/local/bin
    sudo install -m 0755 "$d/$name" "/usr/local/bin/$name"
    rm -rf -- "$d"
    "/usr/local/bin/$name" version | head -n 1
  }
  hc_install terraform "$(tr -d '[:space:]' < .terraform-version)"
  hc_install packer 1.16.0
)
```

Expect `terraform_…zip: OK`, `packer_…zip: OK`, `Terraform v1.17.2` and `Packer v1.16.0`.
`command -v terraform` must print `/usr/local/bin/terraform`. If another `terraform` comes
earlier on `PATH`, remove that one.

Then the Packer plugin, at the pinned version only:

```bash
packer init packer     # never -upgrade
packer plugins installed
```

The listing must show `github.com/hashicorp/amazon/packer-plugin-amazon_v1.8.2_…`.

## 3a. macOS arm64

zsh stays the login shell. The RUNBOOK blocks run in **bash 5**: open `bash` from zsh before
pasting a block. macOS's own `/bin/bash` is 3.2, too old.

```bash
brew install bash coreutils gnu-sed findutils jq gh git shellcheck skopeo python@3.12 unzip
```

Put Homebrew's bash and the GNU tools ahead of the macOS ones, in `~/.zprofile`, so every
shell started from zsh, bash included, inherits them:

```bash
cat >> ~/.zprofile <<'EOF'
# CloudGuard: Homebrew bash and GNU tools ahead of the macOS ones.
eval "$(/opt/homebrew/bin/brew shellenv)"
for gnu in coreutils gnu-sed findutils; do
  PATH="/opt/homebrew/opt/$gnu/libexec/gnubin:$PATH"
done
export PATH
EOF
```

Open a new terminal, then check: `bash --version` prints 5.x, `date --version` and
`sed --version` print GNU. Then turn off bash history expansion for every interactive bash:

```bash
grep -qx 'set +H' ~/.bashrc 2>/dev/null || echo 'set +H' >> ~/.bashrc
```

**AWS CLI v2** (official package, Apple Silicon and Intel):

```bash
curl -fsSL -o /tmp/AWSCLIV2.pkg https://awscli.amazonaws.com/AWSCLIV2.pkg
sudo installer -pkg /tmp/AWSCLIV2.pkg -target / && rm /tmp/AWSCLIV2.pkg
aws --version   # aws-cli/2.x
```

**Session Manager plugin:**

```bash
curl -fsSL -o /tmp/smp.pkg \
  https://s3.amazonaws.com/session-manager-downloads/plugin/latest/mac_arm64/session-manager-plugin.pkg
sudo installer -pkg /tmp/smp.pkg -target / && rm /tmp/smp.pkg
sudo ln -sf /usr/local/sessionmanagerplugin/bin/session-manager-plugin /usr/local/bin/session-manager-plugin
session-manager-plugin --version
```

Then [Terraform and Packer](#2-terraform-and-packer-hashicorp-release-zips), then
[the linters](#4-linters-and-scanners).

## 3b. Ubuntu and WSL

In WSL, keep the checkout in the Linux filesystem (for example `~/code/cloud-secops-lab`),
not under `/mnt/c` or `/mnt/f`. The RUNBOOK's checks read Linux file modes and owners, and
a Windows drive mount doesn't keep them. Set `git config --global core.autocrlf input` in
WSL so a Windows editor can't introduce CRLF changes.

```bash
sudo apt-get update
sudo apt-get install -y bash coreutils curl unzip jq git shellcheck skopeo python3.12 python3.12-venv
echo 'set +H' >> ~/.bashrc     # once: history expansion off in every interactive bash
```

**gh**: install from the GitHub CLI apt repository, following
[its Linux instructions](https://github.com/cli/cli/blob/trunk/docs/install_linux.md).

**AWS CLI v2** (never apt's `awscli`, which is v1):

```bash
( set -euo pipefail; d="$(mktemp -d)"; cd "$d"
  curl -fsSL -o awscliv2.zip https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip
  unzip -q awscliv2.zip && sudo ./aws/install --update
  cd /; rm -rf -- "$d"; aws --version )
```

**Session Manager plugin:**

```bash
curl -fsSL -o /tmp/smp.deb \
  https://s3.amazonaws.com/session-manager-downloads/plugin/latest/ubuntu_64bit/session-manager-plugin.deb
sudo dpkg -i /tmp/smp.deb && rm /tmp/smp.deb
session-manager-plugin --version
```

Then [Terraform and Packer](#2-terraform-and-packer-hashicorp-release-zips), then
[the linters](#4-linters-and-scanners).

## 4. Linters and scanners

TFLint and gitleaks come from their GitHub releases. Each archive is checked against the
release's checksum file. checkov goes into its own Python 3.12 venv.

```bash
( set -euo pipefail
  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  arch="$(uname -m | sed -e 's/^x86_64$/amd64/' -e 's/^aarch64$/arm64/')"
  d="$(mktemp -d)"; trap 'rm -rf -- "$d"' EXIT; cd "$d"

  # TFLint 0.66.0
  base=https://github.com/terraform-linters/tflint/releases/download/v0.66.0
  curl -fsSLO "$base/tflint_${os}_${arch}.zip"; curl -fsSLO "$base/checksums.txt"
  grep -E " tflint_${os}_${arch}\.zip\$" checksums.txt | sha256sum --check --strict -
  unzip -o -q "tflint_${os}_${arch}.zip" tflint
  sudo install -m 0755 tflint /usr/local/bin/tflint

  # gitleaks 8.30.1 (its archives name amd64 "x64")
  garch="${arch/amd64/x64}"; v=8.30.1
  base="https://github.com/gitleaks/gitleaks/releases/download/v$v"
  curl -fsSLO "$base/gitleaks_${v}_${os}_${garch}.tar.gz"; curl -fsSLO "$base/gitleaks_${v}_checksums.txt"
  grep -E " gitleaks_${v}_${os}_${garch}\.tar\.gz\$" "gitleaks_${v}_checksums.txt" | sha256sum --check --strict -
  tar -xzf "gitleaks_${v}_${os}_${garch}.tar.gz" gitleaks
  sudo install -m 0755 gitleaks /usr/local/bin/gitleaks

  # checkov 3.4.14 in its own venv
  python3.12 -m venv "$HOME/.local/share/cloudguard-checkov"
  "$HOME/.local/share/cloudguard-checkov/bin/pip" install --disable-pip-version-check -q "checkov==3.4.14"
  sudo ln -sf "$HOME/.local/share/cloudguard-checkov/bin/checkov" /usr/local/bin/checkov

  tflint --version | head -n 1; gitleaks version; checkov --version
)
```

The Linux x64 gitleaks archive must match CI's pinned `GITLEAKS_SHA256`
(`551f6fc8…`); the checksum file covers the other platforms. Then initialize TFLint's AWS
ruleset once, from the repository root: `tflint --init --config "$PWD/.tflint.hcl"`.

## 5. Git, GitHub and AWS SSO

### 5.1 Git identity and GitHub

The operator sets the identity. Use the GitHub **noreply** address from GitHub's email
settings (`<id>+<login>@users.noreply.github.com`), never a personal address, because the
repository is public. Don't write the real values into any tracked file.

```bash
git config --global user.name  "<your name or handle>"
git config --global user.email "<your GitHub noreply address>"
gh auth login            # GitHub.com, HTTPS, browser
gh auth setup-git
git clone https://github.com/ERC-320-61/cloud-secops-lab.git && cd cloud-secops-lab
```

### 5.2 AWS SSO profiles

Add this to `~/.aws/config`, outside the repository. Replace the placeholders: the start
URL and Region from the IAM Identity Center console, and the account IDs from the operator's
records. Never put the real values in a tracked file. The profile names are fixed: the
RUNBOOK, the READMEs and the check script use them.

```ini
[sso-session cloudguard]
sso_start_url = <IDENTITY_CENTER_START_URL>
sso_region = <IDENTITY_CENTER_REGION>
sso_registration_scopes = sso:account:access

# Management
[profile cloudguard-admin]
sso_session = cloudguard
sso_account_id = <MANAGEMENT_ACCOUNT_ID>
sso_role_name = AdministratorAccess
region = us-east-2

[profile cloudguard-readonly-mgmt]
sso_session = cloudguard
sso_account_id = <MANAGEMENT_ACCOUNT_ID>
sso_role_name = CloudGuardReadOnly
region = us-east-2

# Security
[profile security-admin]
sso_session = cloudguard
sso_account_id = <SECURITY_ACCOUNT_ID>
sso_role_name = AdministratorAccess
region = us-east-2

[profile security]
sso_session = cloudguard
sso_account_id = <SECURITY_ACCOUNT_ID>
sso_role_name = CloudGuardOperator
region = us-east-2

[profile cloudguard-readonly-security]
sso_session = cloudguard
sso_account_id = <SECURITY_ACCOUNT_ID>
sso_role_name = CloudGuardReadOnly
region = us-east-2

# Lab
[profile lab-admin]
sso_session = cloudguard
sso_account_id = <LAB_ACCOUNT_ID>
sso_role_name = AdministratorAccess
region = us-east-2

[profile lab]
sso_session = cloudguard
sso_account_id = <LAB_ACCOUNT_ID>
sso_role_name = LabOperator
region = us-east-2

[profile cloudguard-readonly-lab]
sso_session = cloudguard
sso_account_id = <LAB_ACCOUNT_ID>
sso_role_name = CloudGuardReadOnly
region = us-east-2
```

One sign-in covers every profile: `aws sso login --sso-session cloudguard`. The
`cloudguard-readonly-*` profiles are the only ones agents may use, and only for authorized
read-only discovery ([AGENTS.md](../AGENTS.md)).

## 6. Local files: `.env.local` and `backend.<account>.hcl`

Both are Git-ignored and hold account IDs. They never leave the workstation.

**`.env.local`**, at the repository root. Its variables are in
[`.env.example`](../.env.example):

| Variable | Needed by |
| --- | --- |
| `CLOUDGUARD_MANAGEMENT_ACCOUNT_ID`, `CLOUDGUARD_SECURITY_ACCOUNT_ID`, `CLOUDGUARD_LAB_ACCOUNT_ID` | every root and RUNBOOK block |
| `CLOUDGUARD_ORG_ID` | `terraform/org-trail/log-bucket/` (2A.4) |
| `CLOUDGUARD_SECURITY_ACCOUNT_EMAIL`, `CLOUDGUARD_LAB_ACCOUNT_EMAIL` | `terraform/organization/structure/` (2A.5) |

Generate the three account IDs from `~/.aws/config` with the
[bootstrap README's block](../terraform/bootstrap/state-backend/README.md#generate-envlocal)
(no AWS call). Then add `CLOUDGUARD_ORG_ID` by hand, or with
[RUNBOOK 2A.4 step 0](RUNBOOK.md#step-0--environment), and the two emails only before work on
the structure root ([RUNBOOK 2A.5 step 0](RUNBOOK.md#phase-2a5--organization-structure)).

**`backend.<account>.hcl`**, in `terraform/bootstrap/state-backend/`. Every root's init
passes one of them, plus a `key=` override. The `key` line inside is the bootstrap root's
own key. This block writes all three from `.env.local`. It makes no AWS call and doesn't
overwrite a file that differs: it stops instead.

```bash
( set -euo pipefail; umask 077
  set -a; . ./.env.local; set +a
  boot=terraform/bootstrap/state-backend
  for pair in lab:CLOUDGUARD_LAB_ACCOUNT_ID management:CLOUDGUARD_MANAGEMENT_ACCOUNT_ID \
              security:CLOUDGUARD_SECURITY_ACCOUNT_ID; do
    label="${pair%%:*}"; var="${pair#*:}"; id="${!var:-}"
    [[ "$id" =~ ^[0-9]{12}$ ]] || { echo "STOP: $var is not a 12-digit ID in .env.local" >&2; exit 1; }
    f="$boot/backend.$label.hcl"; new="$(mktemp)"
    cat > "$new" <<EOF
bucket       = "cloudguard-tfstate-${id}"
key          = "bootstrap/state-backend/terraform.tfstate"
region       = "us-east-2"
use_lockfile = true
encrypt      = true
EOF
    if [ -e "$f" ] && ! cmp -s "$new" "$f"; then
      rm -f -- "$new"; echo "STOP: $f exists and differs. Review it; don't overwrite." >&2; exit 1
    fi
    mv -f -- "$new" "$f"; git check-ignore -q "$f"
    echo "$f: bucket cloudguard-tfstate-…${id: -4}"
  done
)
```

## 7. Initialize the roots

Run each root's init block from its README, in bash from the repository root. Each block
checks the account with STS first and uses `-input=false`, so it never offers to copy local
state. Never add `-upgrade`.

| Root | Account, profile | Init |
| --- | --- | --- |
| `terraform/wazuh-runtime-identity` | Lab, `lab-admin` | [README](../terraform/wazuh-runtime-identity/README.md#init-and-plan-after-the-migration) |
| `terraform/wazuh-project` | Lab, `lab-admin` | [README](../terraform/wazuh-project/README.md#init-after-the-migration) |
| `terraform/wazuh-artifacts` | Security, `security-admin` | [README](../terraform/wazuh-artifacts/README.md) |
| `terraform/packer-build` | Security, `security-admin`, default workspace, `TF_WORKSPACE` unset | [README](../terraform/packer-build/README.md) |
| `terraform/org-trail/log-bucket` | Security, `security-admin` | [RUNBOOK 2A.4](RUNBOOK.md#phase-2a4--organization-trail) |
| `terraform/org-trail/trail`, `terraform/organization/structure` | Management, `cloudguard-admin` | RUNBOOK 2A.4 and [2A.5](RUNBOOK.md#phase-2a5--organization-structure) |
| `terraform/bootstrap/state-backend` | one account at a time | [README](../terraform/bootstrap/state-backend/README.md#reusing-this-folder-for-another-account) (`init -reconfigure`) |

After each init, run the RUNBOOK's `lockcheck` (define `mask` and `lockcheck` from
[root 1 step 0b](RUNBOOK.md#phase-1-state-migration)). It must print `lockcheck PASS`, and
`git status` must show no change to any `.terraform.lock.hcl`. The committed lock files
already hold the `darwin_arm64` and `linux_amd64` hashes, so an init on either platform
adds none.

## 8. Platform notes: Apple Silicon and the linux/amd64 artifacts

The Wazuh runtime is `linux/amd64` (`wazuh/images.json`, `"platform": "linux/amd64"`). An
arm64 Mac can't change which platform is published, for two reasons (checked 2026-12-21):

- **B2 image mirror** (`scripts/wazuh_artifacts.py mirror`). Each source is
  `docker.io/wazuh/<image>@sha256:…`, the digest of a **single-platform `linux/amd64`
  image manifest**, not of a manifest list. The 2026-11-30 publication verified the three
  OCI manifests and their `linux/amd64` configs, and ECR returns each tag's manifest as
  `application/vnd.oci.image.manifest.v1+json` with bytes that hash to the pinned digest.
  skopeo picks a platform only when the source is a manifest list. A single manifest is
  copied as it is, whatever the host's architecture, and `--preserve-digests` keeps it
  byte-identical. If a source were ever repinned to a list digest, the copy couldn't
  succeed silently: the tag's digest would differ from the pin, and `ecr_digest()` would
  stop the run. So no `--override-arch` is needed. If a future pin is a list digest, pin
  the `linux/amd64` entry's digest instead.
- **B3 generator image** (`offline/generator-image.tar.gz`,
  `scripts/prepare_wazuh_bundle.py`). It is made with `docker pull --platform linux/amd64`
  and `docker image save --platform linux/amd64`, and staging stops unless
  `docker image inspect` reports the pinned digest and `linux/amd64`.

**Run B3 staging and the certificate test only on Linux or WSL**, with a Linux Docker Engine
29 and its containerd image store ([RUNBOOK section 3](RUNBOOK.md#3-stage-the-wazuh-configuration-bundle)).
The offline generator checks Linux owners and modes (`stat -c`, `install -o`), and Docker
Desktop on macOS isn't validated for it. B2 previews and verification work on either
platform. Any new publication needs its own authorization.

## Acceptance test (B1 and B2)

A workstation is ready when both blocks pass. They are this guide's test only; they aren't
the Phase 1 blockers B1 to B3 (AMI provisioner, image mirror, bundle). Run them in bash from
the repository root on an up-to-date `main`, after `aws sso login --sso-session cloudguard`.
Record the output, masked, in [CURRENT_STATE](CURRENT_STATE.md).

**B1: the workstation, the profiles and the lock files.** Read-only.

```bash
set +H
scripts/check_workstation.sh --aws
```

It must end with `check_workstation: all checks passed`. `--aws` makes one
`sts get-caller-identity` call per profile and prints each account masked. Then run the init
blocks of the four Phase 1 roots ([section 7](#7-initialize-the-roots)) and `lockcheck` on
each: four `lockcheck PASS` lines, and no change in `git status`.

**B2: no-change plans.** A plan changes no resource and no state. Its only write is the S3
lock file, which it takes and releases.
- Run the plan blocks in the READMEs of `wazuh-runtime-identity`, `wazuh-artifacts` and
  `packer-build`. Each must print `No changes.` with exit code `0`.
- `wazuh-project` has no runtime deployed, so its plan always proposes the whole runtime.
  Its check is `terraform -chdir=terraform/wazuh-project validate` after the init, which
  must print `Success!`.

## Local equivalents of the CI checks

Optional, no AWS. CI runs the same eight jobs on every PR
([`ci.yml`](../.github/workflows/ci.yml)).

```bash
( set -euo pipefail
  terraform fmt -check -recursive
  python3.12 -m unittest discover -s scripts
  bash scripts/check_account_ids.sh
  git ls-files -z -- '*.sh' | xargs -0 shellcheck --severity=warning
  gitleaks git --redact --no-banner .
)
```

TFLint, checkov and `packer validate` run per root, as in `ci.yml`. `packer validate` takes
the all-zeros placeholder account ID, never a real one.
