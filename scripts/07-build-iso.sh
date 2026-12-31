#!/usr/bin/env bash
# Stage 07: Build hybrid BIOS/UEFI Live + Installable ISO using 2 live-boot squashfs layers
# (keeps every single file well under ISO9660's 4 GB limit and FAT32 compatible)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"
require_root
require_cmds mksquashfs grub-mkrescue xorriso sha256sum
install_cleanup_trap

ROOTFS="${REPO_ROOT}/build/rootfs"
ISO_WORK="${REPO_ROOT}/build/iso-work"
LAYER_TOOLS="${REPO_ROOT}/build/iso-layer-tools"
OUT_DIR="${REPO_ROOT}/output/iso"

[[ -d "${ROOTFS}" ]] || die "Rootfs not found; run Stages 01-05 first."

rm -rf "${ISO_WORK}" "${LAYER_TOOLS}"
mkdir -p "${ISO_WORK}/live" "${ISO_WORK}/boot/grub" "${OUT_DIR}"
mkdir -p "${ROOTFS}/opt" "${ROOTFS}/usr/share/wordlists"

log_step "Stage 07: Staging kernel & initrd for Live ISO"
VMLINUZ="$(find "${ROOTFS}/boot" -maxdepth 1 -name 'vmlinuz-*' | sort -V | tail -n1)"
INITRD="$(find "${ROOTFS}/boot" -maxdepth 1 -name 'initrd.img-*' | sort -V | tail -n1)"
[[ -n "${VMLINUZ}" && -n "${INITRD}" ]] || die "Kernel vmlinuz or initrd.img missing in ${ROOTFS}/boot"

cp -f "${VMLINUZ}" "${ISO_WORK}/live/vmlinuz"
cp -f "${INITRD}" "${ISO_WORK}/live/initrd.img"

log_info "Compressing layer 1/2: 01-base.squashfs (zstd level 15, 1M blocks)..."
mksquashfs "${ROOTFS}" "${ISO_WORK}/live/01-base.squashfs" \
  -b 1M -comp zstd -Xcompression-level 15 \
  -e boot proc sys dev run tmp var/cache/apt/archives opt usr/share/wordlists

log_info "Compressing layer 2/2: 02-redteam.squashfs (/opt + /usr/share/wordlists)..."
mkdir -p "${LAYER_TOOLS}/opt" "${LAYER_TOOLS}/usr/share/wordlists"
mount --bind "${ROOTFS}/opt" "${LAYER_TOOLS}/opt"
register_mount_cleanup "${LAYER_TOOLS}/opt"
mount --bind "${ROOTFS}/usr/share/wordlists" "${LAYER_TOOLS}/usr/share/wordlists"
register_mount_cleanup "${LAYER_TOOLS}/usr/share/wordlists"

mksquashfs "${LAYER_TOOLS}" "${ISO_WORK}/live/02-redteam.squashfs" \
  -b 1M -comp zstd -Xcompression-level 15

umount "${LAYER_TOOLS}/usr/share/wordlists"
umount "${LAYER_TOOLS}/opt"
rm -rf "${LAYER_TOOLS}"

cat > "${ISO_WORK}/live/filesystem.module" <<'EOF'
01-base.squashfs
02-redteam.squashfs
EOF

cat > "${ISO_WORK}/boot/grub/grub.cfg" <<EOF
set default=0
set timeout=5

menuentry "${OS_NAME} Live (Fast Boot)" {
    linux /live/vmlinuz boot=live components quiet net.ifnames=0 biosdevname=0
    initrd /live/initrd.img
}

menuentry "${OS_NAME} Live (Copy to RAM - toram)" {
    linux /live/vmlinuz boot=live components toram quiet net.ifnames=0 biosdevname=0
    initrd /live/initrd.img
}

menuentry "${OS_NAME} Live (Safe Graphics / nomodeset)" {
    linux /live/vmlinuz boot=live components nomodeset net.ifnames=0 biosdevname=0
    initrd /live/initrd.img
}
EOF

log_step "Generating hybrid BIOS+UEFI ISO (${OUT_DIR}/${OS_NAME}.iso)"
grub-mkrescue -o "${OUT_DIR}/${OS_NAME}.iso" "${ISO_WORK}" -- -volid "${OS_NAME}"

(
  cd "${OUT_DIR}"
  sha256sum "${OS_NAME}.iso" > SHA256SUMS
)

rm -rf "${ISO_WORK}"
log_ok "Stage 07 complete: ${OUT_DIR}/${OS_NAME}.iso"
