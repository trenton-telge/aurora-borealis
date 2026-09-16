#!/usr/bin/env bash
set -euo pipefail

certificate_dir="${HOME}/.local/share/trentontelge.com"
fullchain_file="${certificate_dir}/tls.fullchain.pem"
key_file="${certificate_dir}/tls.key"

microk8s kubectl -n web create secret tls trentontelge-com-tls \
  --cert="${fullchain_file}" \
  --key="${key_file}" \
  --dry-run=client \
  -o yaml | microk8s kubectl apply -f -
