#!/usr/bin/env bash
# 01-engagement-init.sh — Scaffold a Red Team engagement workspace & sync nym-target
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || -z "${1:-}" ]]; then
  echo "Usage: $0 <target-ip-or-domain> [engagement-name]"
  echo "Creates ~/engagements/<name>/{recon,web,ad,loot,exploits,reports} and sets nym-target."
  exit 0
fi

TARGET="$1"
NAME="${2:-${TARGET//[^a-zA-Z0-9._-]/_}}"
DIR="${HOME}/engagements/${NAME}"

mkdir -p "${DIR}"/{recon,web,ad,loot,exploits,reports,logs}
cat > "${DIR}/notes.md" <<EOF
# Engagement: ${NAME}
- **Target:** \`${TARGET}\`
- **Started:** $(date -u '+%Y-%m-%d %H:%M UTC')

## Scope & Rules

## Key Findings

## Credentials / Loot
EOF

command -v nym-target >/dev/null 2>&1 && nym-target set "${TARGET}" || true
echo "[OK] Engagement workspace ready: ${DIR}"
echo "[OK] Next: ~/automation/02-fast-portscan.sh ${TARGET}"
