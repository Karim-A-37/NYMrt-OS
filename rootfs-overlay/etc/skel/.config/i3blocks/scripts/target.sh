#!/usr/bin/env bash
set -euo pipefail
TARGET_FILE="${HOME}/.nymrt_target"
if [[ -s "${TARGET_FILE}" ]]; then
  cat "${TARGET_FILE}"
else
  echo "none"
fi
