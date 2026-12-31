#!/usr/bin/env bash
# 03-subdomain-enum.sh — Passive subdomain discovery + live HTTP probing
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || -z "${1:-}" ]]; then
  echo "Usage: $0 <domain> [output-dir]"
  echo "Enumerates subdomains via subfinder & crt.sh, then probes live hosts with httpx."
  exit 0
fi

DOMAIN="$1"
OUT_DIR="${2:-${HOME}/engagements/${DOMAIN}/recon}"
mkdir -p "${OUT_DIR}"
RAW="${OUT_DIR}/subs_raw.txt"
UNIQ="${OUT_DIR}/subs.txt"
LIVE="${OUT_DIR}/live_hosts.txt"
: > "${RAW}"

if command -v subfinder >/dev/null 2>&1; then
  echo "[*] Running subfinder..."
  subfinder -silent -d "${DOMAIN}" >> "${RAW}" || true
fi

echo "[*] Querying crt.sh..."
curl -fsSL "https://crt.sh/?q=%25.${DOMAIN}&output=json" 2>/dev/null \
  | grep -oE '"name_value":"[^"]+"' \
  | cut -d'"' -f4 | tr '\\n' '\n' | sed 's/^\*\.//' >> "${RAW}" || true

sort -u "${RAW}" | grep -E "^[a-zA-Z0-9._-]+\.${DOMAIN}$" > "${UNIQ}" || true
COUNT="$(wc -l < "${UNIQ}")"
echo "[OK] Found ${COUNT} unique subdomain(s) -> ${UNIQ}"

if command -v httpx-toolkit >/dev/null 2>&1; then
  httpx-toolkit -silent -l "${UNIQ}" -title -status-code -tech-detect -o "${LIVE}" || true
elif command -v httpx >/dev/null 2>&1; then
  httpx -silent -l "${UNIQ}" -o "${LIVE}" || true
fi
[[ -f "${LIVE}" ]] && echo "[OK] Live web hosts saved -> ${LIVE}"
