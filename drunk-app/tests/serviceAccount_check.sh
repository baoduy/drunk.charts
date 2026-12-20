#!/usr/bin/env bash
# Verify complete app renders never add RBAC, including token opt-in.
set -euo pipefail
CHART_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CHECK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/drunk-service-account-check.XXXXXX")"
trap 'rm -rf "$CHECK_DIR"' EXIT

for token in false true; do
  helm template test "$CHART_DIR" \
    --values "$CHART_DIR/tests/values/service-account.yaml" \
    --set serviceAccount.automountToken="$token" > "$CHECK_DIR/render.yaml"
  if grep -qE '^kind: (Role|ClusterRole|RoleBinding|ClusterRoleBinding)$' "$CHECK_DIR/render.yaml"; then
    echo "FAIL token=$token created RBAC"
    exit 1
  fi
  count="$(grep -c "automountServiceAccountToken: $token$" "$CHECK_DIR/render.yaml")"
  if [ "$count" -ne 5 ]; then
    echo "FAIL token=$token: expected account and 4 pod specs, found $count"
    exit 1
  fi
done
echo 'PASS account and all 4 pod specs share token settings; neither setting creates RBAC'

# A library consumer need not declare serviceAccount at all.
mkdir -p "$CHECK_DIR/consumer/templates" "$CHECK_DIR/consumer/charts"
cat > "$CHECK_DIR/consumer/Chart.yaml" <<'YAML'
apiVersion: v2
name: consumer
version: 0.1.0
dependencies:
  - name: drunk-lib
    version: 2.*.*
YAML
cp "$CHART_DIR"/charts/drunk-lib-*.tgz "$CHECK_DIR/consumer/charts/"
printf '{{ include "drunk-lib.all" . }}\n{{ include "drunk-lib.statefulset" . }}\n' > "$CHECK_DIR/consumer/templates/all.yaml"
helm template test "$CHECK_DIR/consumer" \
  --values "$CHART_DIR/tests/values/service-account.yaml" > "$CHECK_DIR/consumer.yaml"
if grep -qE '^kind: ServiceAccount$|^[[:space:]]+serviceAccountName:' "$CHECK_DIR/consumer.yaml"; then
  echo 'FAIL library consumer created an account without opting in'
  exit 1
fi
count="$(grep -c 'automountServiceAccountToken: false$' "$CHECK_DIR/consumer.yaml")"
if [ "$count" -ne 4 ]; then
  echo "FAIL library consumer: expected 4 pods with tokens off, found $count"
  exit 1
fi
echo 'PASS library consumer without serviceAccount keeps token mounting off and creates no account'
