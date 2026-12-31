#!/usr/bin/env bash
# Stage 02: Install high-speed kernel (custom VMware-tuned LTS OR prebuilt XanMod)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"
require_root
install_cleanup_trap

KERNEL_MODE="${1:-${DEFAULT_KERNEL_MODE}}"
JOBS="${2:-$(nproc 2>/dev/null || echo 2)}"
ROOTFS="${REPO_ROOT}/build/rootfs"
CACHE_DIR="${REPO_ROOT}/build/cache/kernel"

[[ -d "${ROOTFS}" ]] || die "Rootfs not found; run Stage 01 first."

log_step "Stage 02: Installing kernel (mode=${KERNEL_MODE})"

# Ensure initramfs-tools + zstd are available inside chroot first
mount_chroot "${ROOTFS}"
register_chroot_cleanup "${ROOTFS}"
install_policy_rcd "${ROOTFS}"

run_in_chroot "${ROOTFS}" apt-get update -qq
run_in_chroot "${ROOTFS}" apt-get install -y --no-install-recommends initramfs-tools zstd lz4 kmod

cat > "${ROOTFS}/etc/initramfs-tools/conf.d/nymsec.conf" <<'EOF'
COMPRESS=zstd
MODULES=most
EOF

if [[ "${KERNEL_MODE}" == "custom" ]]; then
  if ! compgen -G "${CACHE_DIR}/linux-image-*.deb" >/dev/null; then
    log_info "No cached custom kernel .deb found; building via kernel/build-kernel.sh"
    "${REPO_ROOT}/kernel/build-kernel.sh" --jobs "${JOBS}"
  fi

  mkdir -p "${ROOTFS}/tmp/kernel-debs"
  cp -f "${CACHE_DIR}"/*.deb "${ROOTFS}/tmp/kernel-debs/"
  run_in_chroot "${ROOTFS}" bash -c 'dpkg -i /tmp/kernel-debs/linux-image-*.deb || apt-get install -f -y'
  rm -rf "${ROOTFS}/tmp/kernel-debs"
  log_ok "Installed custom VMware-tuned Linux kernel"
else
  log_info "Installing prebuilt XanMod LTS kernel (fallback: linux-image-cloud-amd64)"
  if run_in_chroot "${ROOTFS}" bash -c '
      set -euo pipefail
      curl -fsSL https://dl.xanmod.org/archive.key | gpg --dearmor -o /usr/share/keyrings/xanmod-archive-keyring.gpg
      echo "deb [signed-by=/usr/share/keyrings/xanmod-archive-keyring.gpg] https://deb.xanmod.org releases main" > /etc/apt/sources.list.d/xanmod-release.list
      apt-get update -qq
      apt-get install -y --no-install-recommends linux-xanmod-lts-x64v2
    '; then
    log_ok "Installed prebuilt XanMod LTS kernel"
  else
    log_warn "XanMod unavailable; falling back to Debian linux-image-cloud-amd64"
    run_in_chroot "${ROOTFS}" apt-get install -y --no-install-recommends linux-image-cloud-amd64
  fi
fi

# Guarantee initramfs exists for installed kernel(s)
run_in_chroot "${ROOTFS}" bash -c '
  for kdir in /lib/modules/*; do
    [[ -d "$kdir" ]] || continue
    kver="$(basename "$kdir")"
    update-initramfs -c -k "$kver" || update-initramfs -u -k "$kver"
  done
'

remove_policy_rcd "${ROOTFS}"
log_ok "Stage 02 complete"
