#!/usr/bin/env bash
# 12-report-builder.sh — Compile engagement outputs into a clean Markdown report
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || -z "${1:-}" ]]; then
  echo "Usage: $0 <engagement-name>"
  echo "Compiles ~/engagements/<name>/ outputs into reports/report.md."
  exit 0
fi

NAME="$1"
BASE="${HOME}/engagements/${NAME}"
[[ -d "${BASE}" ]] || { echo "Engagement folder not found: ${BASE}" >&2; exit 1; }

OUT="${BASE}/reports/report.md"
mkdir -p "${BASE}/reports"

{
  echo "# Engagement Report: ${NAME}"
  echo "- Generated: $(date -u '+%Y-%m-%d %H:%M UTC')"
  echo
  if [[ -f "${BASE}/notes.md" ]]; then
    echo "## Notes"
    cat "${BASE}/notes.md"
    echo
  fi
  echo "## Collected Artifacts"
  find "${BASE}" -type f ! -path "${OUT}" | sort | while IFS= read -r f; do
    rel="${f#"${BASE}/"}"
    echo "- \`${rel}\`"
  done
} > "${OUT}"

echo "[OK] Report generated: ${OUT}"
