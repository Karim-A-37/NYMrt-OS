#!/usr/bin/env bash
# 04-web-recon.sh — Web fingerprinting, WAF check, TLS check & content fuzzing
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || -z "${1:-}" ]]; then
  echo "Usage: $0 <url> [wordlist]"
  echo "Runs whatweb, wafw00f, sslscan (if https), and feroxbuster/ffuf directory fuzzing."
  exit 0
fi

URL="$1"
HOST="$(echo "${URL}" | sed -E 's|^https?://||; s|/.*||; s|:.*||')"
WL="${2:-}"
if [[ -z "${WL}" ]]; then
  for cand in /usr/share/seclists/Discovery/Web-Content/common.txt \
              /usr/share/wordlists/seclists/Discovery/Web-Content/common.txt \
              /usr/share/wordlists/dirb/common.txt; do
    [[ -f "${cand}" ]] && { WL="${cand}"; break; }
  done
fi

OUT_DIR="${HOME}/engagements/${HOST}/web"
mkdir -p "${OUT_DIR}"

command -v whatweb >/dev/null 2>&1 && whatweb "${URL}" | tee "${OUT_DIR}/whatweb.txt" || true
command -v wafw00f >/dev/null 2>&1 && wafw00f "${URL}" | tee "${OUT_DIR}/waf.txt" || true
if [[ "${URL}" == https://* ]] && command -v sslscan >/dev/null 2>&1; then
  sslscan --no-colour "${HOST}" > "${OUT_DIR}/sslscan.txt" 2>&1 || true
fi

if [[ -n "${WL}" && -f "${WL}" ]]; then
  if command -v feroxbuster >/dev/null 2>&1; then
    feroxbuster -u "${URL}" -w "${WL}" -t 30 --no-state -o "${OUT_DIR}/ferox.txt" || true
  elif command -v ffuf >/dev/null 2>&1; then
    ffuf -u "${URL%/}/FUZZ" -w "${WL}" -mc 200,204,301,302,307,401,403 -of json -o "${OUT_DIR}/ffuf.json" || true
  fi
fi

echo "[OK] Web recon complete -> ${OUT_DIR}"
