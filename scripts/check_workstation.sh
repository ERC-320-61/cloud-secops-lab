#!/usr/bin/env bash
# Check that this workstation matches docs/WORKSTATION_SETUP.md.
#
# Read-only. It changes no file and, by default, calls no AWS API. It prints one line per
# check, PASS, FAIL or INFO, and exits non-zero if any check FAILs. INFO lines are advice
# and don't change the exit code.
#
# The pinned versions come from the repository, never from this script:
#   Terraform                  /.terraform-version
#   Packer, TFLint, checkov,   the env block of .github/workflows/ci.yml
#   gitleaks, Python
#   the Packer Amazon plugin   required_plugins in packer/wazuh-ami.pkr.hcl
#
# Account IDs are never printed in full: a 12-digit run is masked to its last 4 digits.
#
# Usage: scripts/check_workstation.sh [--aws]
#   --aws  also run `aws sts get-caller-identity` once per CloudGuard profile and compare
#          the account with .env.local. Needs live SSO sessions (aws sso login).
#
# The script itself runs under bash 3.2, so that macOS's /bin/bash can report that it is
# too old instead of failing to parse.
set -uo pipefail

check_aws=0
case "${1:-}" in
  "") ;;
  --aws) check_aws=1 ;;
  -h|--help) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "usage: $0 [--aws]" >&2; exit 2 ;;
esac

if ! top="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  echo "FAIL  run this from inside the cloud-secops-lab checkout" >&2
  exit 1
fi
cd "$top" || exit 1

failures=0
pass() { printf 'PASS  %s\n' "$*"; }
fail() { printf 'FAIL  %s\n' "$*"; failures=$((failures + 1)); }
info() { printf 'INFO  %s\n' "$*"; }
mask() { sed -E 's/[0-9]{8}([0-9]{4})/…\1/g'; }

# First x.y.z in a command's output; empty if none.
semver() { grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1; }

# A value from the env block of the CI workflow, without quotes or a leading "v".
ci_pin() {
  sed -nE "s/^  $1: *\"?v?([^\"]*)\"? *$/\\1/p" .github/workflows/ci.yml | head -n 1
}

# need NAME PIN COMMAND...: the tool is on PATH and, if PIN is set, reports exactly PIN.
need() {
  local name="$1" pin="$2" got
  shift 2
  if ! command -v "${1}" >/dev/null 2>&1; then
    fail "$name: not on PATH"
    return 1
  fi
  got="$("$@" 2>&1 | semver)"
  if [ -z "$pin" ]; then
    pass "$name ${got:-(version not reported)}"
  elif [ "$got" = "$pin" ]; then
    pass "$name $got (pinned $pin)"
  else
    fail "$name ${got:-unknown}, expected $pin"
    return 1
  fi
}

os="$(uname -s)"
echo "== tools ($os $(uname -m))"

tf_pin="$(tr -d '[:space:]' < .terraform-version 2>/dev/null)"
if need terraform "$tf_pin" terraform version; then
  tf_path="$(command -v terraform)"
  tf_real="$(readlink -f "$tf_path" 2>/dev/null || printf '%s' "$tf_path")"
  case "$tf_real" in
    */snap/*|*/Cellar/*|*/homebrew/*|*/linuxbrew/*)
      fail "terraform at $tf_real comes from a package manager that updates it. Use HashiCorp's release zip (HCSEC-2026-64)" ;;
    *) pass "terraform at $tf_path is not a snap or Homebrew install" ;;
  esac
fi

need packer "$(ci_pin PACKER_VERSION)" packer version
plugin_pin="$(sed -nE 's/^ *version *= *"([0-9.]+)".*/\1/p' packer/wazuh-ami.pkr.hcl | head -n 1)"
if command -v packer >/dev/null 2>&1; then
  if grep -q "github.com/hashicorp/amazon/packer-plugin-amazon_v${plugin_pin}_" \
       <<<"$(packer plugins installed 2>/dev/null)"; then
    pass "packer plugin github.com/hashicorp/amazon v$plugin_pin installed"
  else
    fail "packer plugin github.com/hashicorp/amazon v$plugin_pin not installed: run 'packer init packer' (never -upgrade)"
  fi
fi

py_pin="$(ci_pin PYTHON_VERSION)"
need "python$py_pin" "" "python$py_pin" --version
need checkov "$(ci_pin CHECKOV_VERSION)" checkov --version
need tflint "$(ci_pin TFLINT_VERSION)" tflint --version
need gitleaks "$(ci_pin GITLEAKS_VERSION)" gitleaks version

if command -v aws >/dev/null 2>&1; then
  aws_v="$(aws --version 2>&1)"
  case "$aws_v" in
    aws-cli/2.*) pass "aws ${aws_v%% *}" ;;
    *) fail "aws: AWS CLI v2 required, found: ${aws_v%% *}" ;;
  esac
else
  fail "aws: not on PATH"
fi
need session-manager-plugin "" session-manager-plugin --version
for tool in jq gh git shellcheck skopeo; do
  need "$tool" "" "$tool" --version
done

echo "== shell"
bash_v="$(bash -c 'echo "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"' 2>/dev/null)"
case "$bash_v" in
  [5-9].*) pass "bash on PATH is $bash_v ($(command -v bash))" ;;
  *) fail "bash on PATH is ${bash_v:-missing}; the RUNBOOK blocks need bash 5 (macOS: Homebrew bash, ahead of /bin/bash on PATH)" ;;
esac
if grep -qsE '^[[:space:]]*set \+H([[:space:]]|$)' "$HOME/.bashrc"; then
  pass "\$HOME/.bashrc turns off history expansion (set +H)"
else
  info "run 'set +H' in the bash that runs RUNBOOK blocks, or add it to ~/.bashrc: a '!' in a pasted block can drop its first lines"
fi

echo "== GNU utilities"
for util in date stat sha256sum; do
  if grep -q 'GNU coreutils' <<<"$("$util" --version 2>/dev/null)"; then
    pass "$util is GNU coreutils ($(command -v "$util"))"
  elif [ "$os" = Darwin ]; then
    fail "$util is not GNU: put \$(brew --prefix)/opt/coreutils/libexec/gnubin first on PATH"
  else
    fail "$util is not GNU coreutils"
  fi
done

echo "== local files"
env_ok=0
if [ -f .env.local ]; then
  if git check-ignore -q .env.local; then
    pass ".env.local present and Git-ignored"
  else
    fail ".env.local is NOT Git-ignored"
  fi
  for var in MANAGEMENT SECURITY LAB; do
    n="$(grep -cE "^CLOUDGUARD_${var}_ACCOUNT_ID=\"[0-9]{12}\"$" .env.local)"
    if [ "$n" -eq 1 ]; then
      pass ".env.local sets CLOUDGUARD_${var}_ACCOUNT_ID"
    else
      fail ".env.local: CLOUDGUARD_${var}_ACCOUNT_ID missing or not 12 digits"
    fi
  done
  if grep -qE '^CLOUDGUARD_ORG_ID="o-[a-z0-9]+"$' .env.local; then
    pass ".env.local sets CLOUDGUARD_ORG_ID"
  else
    info ".env.local has no CLOUDGUARD_ORG_ID: only the 2A.4 log-bucket root needs it"
  fi
  # Read the three IDs in a subshell, so nothing else from .env.local leaks into this shell.
  # shellcheck disable=SC1091
  ids="$(set -a; . ./.env.local >/dev/null 2>&1; set +a
         printf '%s %s %s' "${CLOUDGUARD_MANAGEMENT_ACCOUNT_ID:-}" \
           "${CLOUDGUARD_SECURITY_ACCOUNT_ID:-}" "${CLOUDGUARD_LAB_ACCOUNT_ID:-}")"
  read -r id_management id_security id_lab <<EOF
$ids
EOF
  env_ok=1
else
  fail ".env.local missing: copy .env.example and fill it in (docs/WORKSTATION_SETUP.md)"
fi

boot=terraform/bootstrap/state-backend
for account in lab management security; do
  f="$boot/backend.$account.hcl"
  if [ ! -f "$f" ]; then
    fail "$f missing: generate it from .env.local (docs/WORKSTATION_SETUP.md)"
    continue
  fi
  if ! git check-ignore -q "$f"; then
    fail "$f is NOT Git-ignored"
    continue
  fi
  expected=""
  if [ "$env_ok" -eq 1 ]; then
    case "$account" in
      lab) expected="$id_lab" ;;
      management) expected="$id_management" ;;
      security) expected="$id_security" ;;
    esac
  fi
  id_pattern='[0-9]{12}'
  [ -n "$expected" ] && id_pattern="$expected"
  problems=""
  grep -qE "^bucket *= *\"cloudguard-tfstate-${id_pattern}\"$" "$f" || problems="$problems bucket"
  grep -qE '^region *= *"us-east-2"$' "$f" || problems="$problems region"
  grep -qE '^use_lockfile *= *true$' "$f" || problems="$problems use_lockfile"
  grep -qE '^encrypt *= *true$' "$f" || problems="$problems encrypt"
  if [ -z "$problems" ]; then
    pass "$f present, Git-ignored, bucket matches .env.local"
  else
    fail "$f present but wrong:$problems"
  fi
done

stray="$(find . -path ./.git -prune -o -type d -name .terraform -prune -o -type f -name '*.tfstate*' -print 2>/dev/null)"
if [ -z "$stray" ]; then
  pass "no *.tfstate* file outside .terraform/ (all state is on S3)"
else
  fail "local state files found (back them up per the RUNBOOK, never commit them):"
  printf '%s\n' "$stray" | sed 's/^/        /'
fi

echo "== git"
if [ -n "$(git config user.name)" ] && [ -n "$(git config user.email)" ]; then
  pass "git user.name and user.email are set"
else
  fail "git identity not set: git config --global user.name / user.email (the GitHub noreply address)"
fi

if [ "$check_aws" -eq 1 ]; then
  echo "== AWS (sts get-caller-identity per profile, read-only)"
  if [ "$env_ok" -ne 1 ]; then
    fail "--aws needs .env.local for the expected accounts"
  else
    for pair in cloudguard-admin:management security-admin:security security:security \
                lab-admin:lab lab:lab cloudguard-readonly-mgmt:management \
                cloudguard-readonly-security:security cloudguard-readonly-lab:lab; do
      profile="${pair%%:*}"
      case "${pair#*:}" in
        management) expected="$id_management" ;;
        security) expected="$id_security" ;;
        lab) expected="$id_lab" ;;
      esac
      if got="$(aws sts get-caller-identity --profile "$profile" --query Account --output text 2>&1)"; then
        if [ "$got" = "$expected" ]; then
          pass "$profile -> $(printf '%s' "$got" | mask)"
        else
          fail "$profile -> $(printf '%s' "$got" | mask), expected $(printf '%s' "$expected" | mask)"
        fi
      else
        fail "$profile: $(printf '%s' "$got" | head -n 1 | mask) (expired? aws sso login --sso-session cloudguard)"
      fi
    done
  fi
else
  info "AWS profiles not checked; rerun with --aws after aws sso login"
fi

echo
if [ "$failures" -eq 0 ]; then
  echo "check_workstation: all checks passed"
else
  echo "check_workstation: $failures check(s) failed"
fi
[ "$failures" -eq 0 ]
