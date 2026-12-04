#!/bin/bash
# Run as root from the single-node directory, after pulling the pinned indexer.
set -euo pipefail
umask 077

indexer_image=${1:?Supply the reviewed indexer image reference}
[[ $EUID -eq 0 ]] || { echo 'Run credential provisioning as root.' >&2; exit 1; }
runtime=.runtime
files=(manager.env dashboard.env internal_users.yml wazuh.yml)
if [[ -e "$runtime" || -L "$runtime" ]]; then
    [[ -d "$runtime" && ! -L "$runtime" && "$(stat -c '%u:%g:%a' "$runtime")" == '0:0:700' ]]
    for name in "${files[@]}"; do
        [[ -s "$runtime/$name" && -f "$runtime/$name" && ! -L "$runtime/$name" ]]
    done
    echo 'Using the existing local Wazuh credentials.'
    exit 0
fi

staging=$(mktemp -d .runtime.XXXXXXXX)
trap 'rm -rf -- "$staging"' EXIT
indexer_password="Aa9!$(openssl rand -hex 24)"
dashboard_password="Aa9!$(openssl rand -hex 24)"
api_password="Aa9!$(openssl rand -hex 24)"

hash_password() {
    local hash
    hash=$(printf '%s\n' "$1" | docker run --rm --interactive --network none --hostname localhost --pull never \
        --entrypoint /bin/bash "$indexer_image" -ec '
            IFS= read -r password
            export OPENSEARCH_JAVA_HOME=/usr/share/wazuh-indexer/jdk
            exec /usr/share/wazuh-indexer/plugins/opensearch-security/tools/hash.sh -p "$password"
        ' | grep -Ex '\$2[aby]\$[0-9]{2}\$[./A-Za-z0-9]{53}') || return 1
    printf '%s\n' "$hash"
}

indexer_hash=$(hash_password "$indexer_password")
dashboard_hash=$(hash_password "$dashboard_password")
printf 'INDEXER_PASSWORD=%s\nAPI_PASSWORD=%s\n' "$indexer_password" "$api_password" > "$staging/manager.env"
printf 'INDEXER_PASSWORD=%s\nDASHBOARD_PASSWORD=%s\nAPI_PASSWORD=%s\n' \
    "$indexer_password" "$dashboard_password" "$api_password" > "$staging/dashboard.env"

cat > "$staging/internal_users.yml" <<EOF
_meta:
  type: internalusers
  config_version: 2
admin:
  hash: '$indexer_hash'
  reserved: true
  backend_roles: [admin]
kibanaserver:
  hash: '$dashboard_hash'
  reserved: true
EOF

cat > "$staging/wazuh.yml" <<EOF
hosts:
  - 1513629884013:
      url: https://wazuh.manager
      port: 55000
      username: wazuh-wui
      password: '$api_password'
      run_as: true
EOF

chown root:1000 "$staging/internal_users.yml" "$staging/wazuh.yml"
chmod 0640 "$staging/internal_users.yml" "$staging/wazuh.yml"
mv -T "$staging" "$runtime"
echo 'Provisioned unique Wazuh credentials on this instance.'
