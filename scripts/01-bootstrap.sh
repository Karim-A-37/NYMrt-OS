#!/usr/bin/env bash
# Stage 01: Bootstrap minimal Debian rootfs via debootstrap

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"
require_root
require_cmds debootstrap

ROOTFS="${REPO_ROOT}/build/rootfs"

if [[ -f "${ROOTFS}/etc/debian_version" ]]; then
  log_ok "Existing Debian rootfs detected at ${ROOTFS}; skipping debootstrap"
  exit 0
fi

mkdir -p "${ROOTFS}"
log_step "Stage 01: Bootstrapping Debian ${DEBIAN_RELEASE} (${DEBIAN_ARCH}, minbase)"
retry_cmd 3 5 debootstrap \
  --arch="${DEBIAN_ARCH}" \
  --variant=minbase \
  --include=ca-certificates,curl,gnupg,apt-transport-https \
  "${DEBIAN_RELEASE}" \
  "${ROOTFS}" \
  "${DEBIAN_MIRROR}"

log_info "Configuring APT sources (main contrib non-free non-free-firmware)"
cat > "${ROOTFS}/etc/apt/sources.list" <<EOF
deb ${DEBIAN_MIRROR} ${DEBIAN_RELEASE} main contrib non-free non-free-firmware
deb ${DEBIAN_MIRROR} ${DEBIAN_RELEASE}-updates main contrib non-free non-free-firmware
deb ${DEBIAN_SECURITY_MIRROR} ${DEBIAN_RELEASE}-security main contrib non-free non-free-firmware
EOF

echo "${OS_HOSTNAME}" > "${ROOTFS}/etc/hostname"
cat > "${ROOTFS}/etc/hosts" <<EOF
127.0.0.1   localhost
127.0.1.1   ${OS_HOSTNAME}
::1         localhost ip6-localhost ip6-loopback
EOF

log_ok "Stage 01 complete: ${ROOTFS}"
