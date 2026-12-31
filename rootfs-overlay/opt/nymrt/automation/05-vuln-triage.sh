#!/usr/bin/env bash
# 05-vuln-triage.sh — Automated nuclei CVE/misconfig + nikto + searchsploit triage
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || -z "${1:-}" ]]; then
  echo "Usage: $0 <target-url-or-ip> [nmap-xml-file]"
  echo "Runs nuclei, nikto (for http/https), and searchsploit --nmap (if XML provided)."
  exit 0
fi

TARGET="$1"
XML="${2:-}"
SAFE="$(echo "${TARGET}" | sed -E 's|^https?://||; s|[^a-zA-Z0-9._-]|_|g')"
OUT_DIR="${HOME}/engagements/${SAFE}/recon"
mkdir -p "${OUT_DIR}"

if command -v nuclei >/dev/null 2>&1; then
  echo "[*] Running nuclei (critical, high, medium)..."
  nuclei -u "${TARGET}" -severity critical,high,medium -silent -o "${OUT_DIR}/nuclei.txt" || true
fi

if [[ "${TARGET}" == http* ]] && command -v nikto >/dev/null 2>&1; then
  echo "[*] Running nikto..."
  nikto -h "${TARGET}" -maxtime 120 -o "${OUT_DIR}/nikto.txt" || true
fi

if [[ -n "${XML}" && -f "${XML}" ]] && command -v searchsploit >/dev/null 2>&1; then
  echo "[*] Matching Nmap services with searchsploit..."
  searchsploit --nmap "${XML}" > "${OUT_DIR}/searchsploit.txt" 2>&1 || true
fi

echo "[OK] Vulnerability triage saved -> ${OUT_DIR}"
