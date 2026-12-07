#!/usr/bin/env bash
# Fail if a 12-digit number (the shape of an AWS account ID) appears in a tracked file
# outside the allowlist. The repository is public; real account IDs belong in the
# Git-ignored .env.local, never in tracked files.
#
# A candidate is a run of exactly 12 digits that is not part of a longer
# alphanumeric token, so hex digests, AMI and snapshot IDs, and similar values
# don't match.
#
# Allowlist:
#   099720109477       Canonical's public AMI owner ID (packer/wazuh-ami.pkr.hcl).
#   000000000000       The all-zeros placeholder used by tests, CI, and validation.
#   wazuh/images.json  Holds the Security account ID that scripts/wazuh_artifacts.py
#                      uses for the reviewed image mirror (D-009) and the Security-owned
#                      artifact layout (D-015/D-016). Known exception, recorded in
#                      docs/CURRENT_STATE.md; parameterizing it is a possible later change.
#
# Usage: scripts/check_account_ids.sh   (from anywhere inside the repository)
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

allowed_values=" 099720109477 000000000000 "
candidate='(^|[^0-9A-Za-z])[0-9]{12}([^0-9A-Za-z]|$)'

status=0
while IFS= read -r hit; do
  file=${hit%%:*}
  rest=${hit#*:}
  line=${rest%%:*}
  text=${rest#*:}
  while IFS= read -r token; do
    [ -n "$token" ] || continue
    case "$allowed_values" in *" $token "*) continue ;; esac
    # Print only the last four digits so the log doesn't republish the value.
    printf '%s:%s: 12-digit number ********%s is not allowlisted\n' "$file" "$line" "${token: -4}"
    status=1
  done < <(printf '%s\n' "$text" | grep -oE '[0-9A-Za-z]+' | grep -xE '[0-9]{12}' || true)
done < <(git grep -nIE "$candidate" -- . ':(exclude)wazuh/images.json' || true)

if [ "$status" -ne 0 ]; then
  echo "Account-ID guard failed: move the value to .env.local or use a placeholder." >&2
else
  echo "Account-ID guard passed."
fi
exit "$status"
