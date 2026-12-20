#!/usr/bin/env bash
# Exercise missing parent values and scan complete renders for forbidden host access.
set -euo pipefail
CHART_DIR="$(cd "$(dirname "$0")/.." && pwd)"
REPO_ROOT="$(cd "$CHART_DIR/.." && pwd)"
CHECK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/drunk-security-check.XXXXXX")"
trap 'rm -rf "$CHECK_DIR"' EXIT

cp -R "$REPO_ROOT/drunk-lib/tests/consumer" "$CHECK_DIR/consumer"
mkdir -p "$CHECK_DIR/consumer/charts"
cp "$CHART_DIR"/charts/drunk-lib-*.tgz "$CHECK_DIR/consumer/charts/"
helm unittest "$CHECK_DIR/consumer"

for chart in "$CHART_DIR" "$CHECK_DIR/consumer"; do
  helm template test "$chart" \
    --values "$CHART_DIR/tests/values/security-contexts.yaml" \
    --set hostNetwork=true --set hostPID=true --set hostIPC=true \
    --set deployment.hostPort=8080 --set statefulset.hostPort=8080 \
    --set global.initContainer.hostPort=8080 > "$CHECK_DIR/render.yaml"
  if grep -qE '^[[:space:]]+hostPort:|^[[:space:]]+host(Network|PID|IPC): true|^kind: (Role|ClusterRole|RoleBinding|ClusterRoleBinding)$' "$CHECK_DIR/render.yaml"; then
    echo "FAIL $chart rendered host access or RBAC"
    exit 1
  fi
  for field in hostNetwork hostPID hostIPC; do
    count="$(grep -c "$field: false$" "$CHECK_DIR/render.yaml")"
    if [ "$count" -ne 4 ]; then
      echo "FAIL $chart: expected 4 pods with $field off, found $count"
      exit 1
    fi
  done
done
echo 'PASS app and library: all 4 workloads block host namespaces, host ports and implicit RBAC'
