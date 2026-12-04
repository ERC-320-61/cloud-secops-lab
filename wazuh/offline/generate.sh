#!/bin/bash
# Run the pinned v4.14.7 certificate tool without the image's download entrypoint.
set -euo pipefail
umask 077

out=/certificates
indexer_files=(root-ca.pem admin.pem admin-key.pem wazuh.indexer.pem wazuh.indexer-key.pem
               wazuh.dashboard.pem wazuh.dashboard-key.pem)
manager_files=(root-ca-manager.pem wazuh.manager.pem wazuh.manager-key.pem)

# The pinned generator image lacks findutils. The 4.14.7 tool uses find only for
# the following permission changes in its certificate scratch directory.
if ! command -v find >/dev/null; then
    find() (
        local root="$1" path mode
        shift
        [[ "$root" == /tmp/wazuh-certificates ]] || return 1
        shopt -s nullglob dotglob globstar
        case "$*" in
            '-type d -exec chmod 700 {} ;')
                for path in "$root" "$root"/**/*; do
                    if [[ -d "$path" && ! -L "$path" ]]; then chmod 0700 "$path" || return; fi
                done
                ;;
            '-type f ( -name *.key -o -name *.pem ) -exec chmod 600 {} ;'|\
            '-type f ( -name *.crt -o -name *.cer -o -name *.csr ) -exec chmod 644 {} ;')
                mode="${*: -3:1}"
                for path in "$root"/**/*; do
                    [[ -f "$path" && ! -L "$path" ]] || continue
                    case "$mode:$path" in
                        600:*.key|600:*.pem|644:*.crt|644:*.cer|644:*.csr)
                            chmod "$mode" "$path" || return
                            ;;
                    esac
                done
                ;;
            *) return 1 ;;
        esac
    )
    export -f find
fi

verify_file() {
    local file="$1" uid="$2"
    [[ -s "$file" && -f "$file" && ! -L "$file" ]]
    [[ "$(stat -c '%u:%g:%a' "$file")" == "$uid:$uid:400" ]]
}

shopt -s nullglob dotglob
entries=("$out"/*)
if ((${#entries[@]} == 0)); then
    work=$(mktemp -d)
    trap 'rm -rf -- "$work"' EXIT
    cp /config/certs.yml "$work/config.yml"
    cp /offline/wazuh-certs-tool.sh "$work/wazuh-certs-tool.sh"
    bash "$work/wazuh-certs-tool.sh" -A
    generated="$work/wazuh-certificates"
    validate="$generated"
else
    validate="$out"
fi

for name in admin wazuh.indexer wazuh.manager wazuh.dashboard; do
    openssl verify -CAfile "$validate/root-ca.pem" "$validate/$name.pem"
    if [[ "$name" != admin ]]; then
        openssl verify -CAfile "$validate/root-ca.pem" -verify_hostname "$name" "$validate/$name.pem"
    fi
    certificate_key=$(openssl x509 -in "$validate/$name.pem" -pubkey -noout)
    private_key=$(openssl pkey -in "$validate/$name-key.pem" -pubout)
    [[ "$certificate_key" == "$private_key" ]]
done

if [[ "$validate" != "$out" ]]; then
    for file in "${indexer_files[@]}"; do
        install -m 0400 -o 1000 -g 1000 "$generated/$file" "$out/$file"
    done
    install -m 0400 -o 999 -g 999 "$generated/root-ca.pem" "$out/root-ca-manager.pem"
    for file in wazuh.manager.pem wazuh.manager-key.pem; do
        install -m 0400 -o 999 -g 999 "$generated/$file" "$out/$file"
    done
    chmod 0500 "$out"
fi

entries=("$out"/*)
[[ ${#entries[@]} -eq $((${#manager_files[@]} + ${#indexer_files[@]})) ]]
[[ "$(stat -c '%u:%g:%a' "$out")" == '0:0:500' ]]
for file in "${indexer_files[@]}"; do verify_file "$out/$file" 1000; done
for file in "${manager_files[@]}"; do verify_file "$out/$file" 999; done
ca_checksum=$(sha256sum "$out/root-ca.pem")
manager_ca_checksum=$(sha256sum "$out/root-ca-manager.pem")
[[ "${ca_checksum%% *}" == "${manager_ca_checksum%% *}" ]]
echo 'Verified the Wazuh certificate set and its permissions.'
