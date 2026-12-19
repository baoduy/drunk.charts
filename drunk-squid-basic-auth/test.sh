#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

python3 tests/credential_check.py
helm unittest -f './tests/*.test.yaml' ./
