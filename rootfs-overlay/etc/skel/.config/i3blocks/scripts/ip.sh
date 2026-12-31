#!/usr/bin/env bash
set -euo pipefail
iface="$(ip -4 route show default 2>/dev/null | awk '{print $5; exit}')"
if [[ -n "${iface}" ]]; then
  addr="$(ip -4 -o addr show dev "${iface}" 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1)"
  echo "${addr:-down}"
else
  echo "offline"
fi
