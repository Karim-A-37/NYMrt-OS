#!/usr/bin/env bash
# 02-fast-portscan.sh — Fast full-port discovery -> targeted nmap -sC -sV
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || -z "${1:-}" ]]; then
  echo "Usage: $0 <target-ip-or-host> [output-dir]"
  echo "Runs fast rustscan (or nmap -p-) followed by nmap -sC -sV on open ports."
  exit 0
fi

TARGET="$1"
SAFE="${TARGET//[^a-zA-Z0-9._-]/_}"
OUT_DIR="${2:-${HOME}/engagements/${SAFE}/recon}"
mkdir -p "${OUT_DIR}"

echo "[*] Phase 1: Discovering open TCP ports on ${TARGET}..."
if command -v rustscan >/dev/null 2>&1; then
  rustscan -a "${TARGET}" --ulimit 5000 -- -sC -sV -Pn -oA "${OUT_DIR}/nmap_${SAFE}"
else
  nmap -T4 -p- --min-rate 1500 -Pn -oG "${OUT_DIR}/allports_${SAFE}.gnmap" "${TARGET}"
  PORTS="$(grep -oP '\d{1,5}/open' "${OUT_DIR}/allports_${SAFE}.gnmap" | cut -d/ -f1 | sort -nu | paste -sd, - || true)"
  if [[ -z "${PORTS}" ]]; then
    echo "[!] No open TCP ports detected."
    exit 0
  fi
  echo "[*] Phase 2: Service & script scan on ports: ${PORTS}"
  nmap -sC -sV -Pn -p "${PORTS}" -oA "${OUT_DIR}/nmap_${SAFE}" "${TARGET}"
fi

echo "[OK] Scan saved under ${OUT_DIR}/nmap_${SAFE}.*"
