#!/usr/bin/env bash
# Disable inherited tracing before handling credentials.
set +x
set -euo pipefail

: "${SQUID_PROXY_PASSWORD:?Set SQUID_PROXY_PASSWORD to the proxy password before running install.sh}"
cd "$(dirname "$0")"

RELEASE_NAME="drunk-squid-proxy"
NAMESPACE="drunk-proxy"
VALUES_FILE="./values.local.yaml"
if [[ ! -f "$VALUES_FILE" ]]; then
    VALUES_FILE="./values.local.yaml.example"
fi

# Keep the password out of command arguments and remove it when Helm exits.
umask 077
PASSWORD_FILE="$(mktemp "${TMPDIR:-/tmp}/squid-password.XXXXXX")"
trap 'rm -f "$PASSWORD_FILE"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
printf '%s' "$SQUID_PROXY_PASSWORD" > "$PASSWORD_FILE"
unset SQUID_PROXY_PASSWORD

if helm status "$RELEASE_NAME" --namespace "$NAMESPACE" > /dev/null 2>&1; then
    echo "Release $RELEASE_NAME already exists in the namespace $NAMESPACE. Upgrading..."
    helm upgrade "$RELEASE_NAME" ./ -f values.yaml -f "$VALUES_FILE" \
        --namespace "$NAMESPACE" --set-file "proxy.secrets.PROXY_PASSWORD=$PASSWORD_FILE"
else
    echo "Release $RELEASE_NAME does not exist in the namespace $NAMESPACE. Installing..."
    helm install "$RELEASE_NAME" ./ -f values.yaml -f "$VALUES_FILE" \
        --create-namespace --namespace "$NAMESPACE" --set-file "proxy.secrets.PROXY_PASSWORD=$PASSWORD_FILE"
fi
