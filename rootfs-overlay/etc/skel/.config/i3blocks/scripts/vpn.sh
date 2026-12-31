#!/usr/bin/env bash
set -euo pipefail
for iface in tun0 tun1 wg0; do
  if ip link show "${iface}" >/dev/null 2>&1; then
    addr="$(ip -4 -o addr show dev "${iface}" | awk '{print $4}' | cut -d/ -f1 | head -n1)"
    if [[ -n "${addr}" ]]; then
      echo "${iface}:${addr}"
      exit 0
    fi
  fi
done
echo "off"
