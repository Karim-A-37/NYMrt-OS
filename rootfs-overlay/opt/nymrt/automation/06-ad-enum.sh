#!/usr/bin/env bash
# 06-ad-enum.sh — Active Directory / SMB / LDAP reconnaissance
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || -z "${1:-}" ]]; then
  echo "Usage: $0 <dc-ip> [domain] [username] [password]"
  echo "Runs NetExec SMB/LDAP checks, smbmap, enum4linux-ng, and optional BloodHound collector."
  exit 0
fi

DC="$1"
DOMAIN="${2:-}"
USER="${3:-}"
PASS="${4:-}"
OUT_DIR="${HOME}/engagements/${DC}/ad"
mkdir -p "${OUT_DIR}"

AUTH=(-u "${USER:-}" -p "${PASS:-}")
command -v nxc >/dev/null 2>&1 && nxc smb "${DC}" "${AUTH[@]}" --shares --users | tee "${OUT_DIR}/nxc_smb.txt" || true
command -v smbmap >/dev/null 2>&1 && smbmap -H "${DC}" -u "${USER:-guest}" -p "${PASS:-}" > "${OUT_DIR}/smbmap.txt" 2>&1 || true
command -v enum4linux-ng >/dev/null 2>&1 && enum4linux-ng -A "${DC}" -oY "${OUT_DIR}/enum4linux" || true

if [[ -n "${DOMAIN}" && -n "${USER}" && -n "${PASS}" ]] && command -v bloodhound-python >/dev/null 2>&1; then
  echo "[*] Collecting BloodHound data..."
  (cd "${OUT_DIR}" && bloodhound-python -u "${USER}" -p "${PASS}" -d "${DOMAIN}" -ns "${DC}" -c All --zip) || true
fi

echo "[OK] AD enumeration saved -> ${OUT_DIR}"
