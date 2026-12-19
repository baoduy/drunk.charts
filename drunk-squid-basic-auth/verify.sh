#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

VALUES_FILE="./values.local.yaml"
if [[ ! -f "$VALUES_FILE" ]]; then
    VALUES_FILE="./values.local.yaml.example"
fi
OUTPUT_DIR="../_output/drunk-squid-basic-auth"
mkdir -p "$OUTPUT_DIR"

helm template drunk-squid-proxy ./ --values "$VALUES_FILE" --output-dir "$OUTPUT_DIR"
helm lint ./ --values "$VALUES_FILE"
helm package ./ --destination "$OUTPUT_DIR"
