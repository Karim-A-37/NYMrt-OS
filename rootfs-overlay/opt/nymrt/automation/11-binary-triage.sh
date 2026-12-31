#!/usr/bin/env bash
# 11-binary-triage.sh — Non-destructive binary metadata & static triage helper
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || -z "${1:-}" ]]; then
  echo "Usage: $0 <path-to-binary>"
  echo "Runs file, sha256sum, readelf headers, checksec (if installed), and binwalk."
  exit 0
fi

BIN="$1"
[[ -f "${BIN}" ]] || { echo "File not found: ${BIN}" >&2; exit 1; }

echo "=== File Info ==="
file "${BIN}"
sha256sum "${BIN}"
echo
if command -v checksec >/dev/null 2>&1; then
  echo "=== Binary Protections (checksec) ==="
  checksec --file="${BIN}" || true
  echo
fi
if command -v readelf >/dev/null 2>&1; then
  echo "=== ELF Sections (readelf -S) ==="
  readelf -S "${BIN}" 2>/dev/null | head -n 40 || true
  echo
fi
if command -v binwalk >/dev/null 2>&1; then
  echo "=== Embedded Signatures (binwalk) ==="
  binwalk "${BIN}" 2>/dev/null | head -n 30 || true
fi
