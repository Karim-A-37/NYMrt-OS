#!/usr/bin/env bash
# Stage 07: Build hybrid BIOS/UEFI Live + Installable ISO using 3 live-boot squashfs layers
# (ensures every single file stays well under ISO9660's 4 GB limit even with full Kali suite)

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
LAYER_SHARE="${REPO_ROOT}/build/iso-layer-share"
LAYER_OPT="${REPO_ROOT}/build/iso-layer-opt"
OUT_DIR="${REPO_ROOT}/output/iso"

[[ -d "${ROOTFS}" ]] || die "Rootfs not found; run Stages 01-05 first."

rm -rf "${ISO_WORK}" "${LAYER_SHARE}" "${LAYER_OPT}"
mkdir -p "${ISO_WORK}/live" "${ISO_WORK}/boot/grub" "${OUT_DIR}"
mkdir -p "${ROOTFS}/opt" "${ROOTFS}/usr/share"

log_step "Stage 07: Staging kernel & initrd for Live ISO"
VMLINUZ="$(find "${ROOTFS}/boot" -maxdepth 1 -name 'vmlinuz-*' | sort -V | tail -n1)"
INITRD="$(find "${ROOTFS}/boot" -maxdepth 1 -name 'initrd.img-*' | sort -V | tail -n1)"
[[ -n "${VMLINUZ}" && -n "${INITRD}" ]] || die "Kernel vmlinuz or initrd.img missing in ${ROOTFS}/boot"

cp -f "${VMLINUZ}" "${ISO_WORK}/live/vmlinuz"
cp -f "${INITRD}" "${ISO_WORK}/live/initrd.img"

log_info "Compressing layer 1/3: 01-base.squashfs (excluding /opt and /usr/share)..."
mksquashfs "${ROOTFS}" "${ISO_WORK}/live/01-base.squashfs" \
  -b 1M -comp zstd -Xcompression-level 15 \
  -e boot proc sys dev run tmp var/cache/apt/archives opt usr/share

log_info "Compressing layer 2/3: 02-usr-share.squashfs (/usr/share)..."
mkdir -p "${LAYER_SHARE}/usr/share"
mount --bind "${ROOTFS}/usr/share" "${LAYER_SHARE}/usr/share"
register_mount_cleanup "${LAYER_SHARE}/usr/share"
mksquashfs "${LAYER_SHARE}" "${ISO_WORK}/live/02-usr-share.squashfs" \
  -b 1M -comp zstd -Xcompression-level 15
umount "${LAYER_SHARE}/usr/share"
rm -rf "${LAYER_SHARE}"

log_info "Compressing layer 3/3: 03-redteam-opt.squashfs (/opt)..."
mkdir -p "${LAYER_OPT}/opt"
mount --bind "${ROOTFS}/opt" "${LAYER_OPT}/opt"
register_mount_cleanup "${LAYER_OPT}/opt"
mksquashfs "${LAYER_OPT}" "${ISO_WORK}/live/03-redteam-opt.squashfs" \
  -b 1M -comp zstd -Xcompression-level 15
umount "${LAYER_OPT}/opt"
rm -rf "${LAYER_OPT}"

cat > "${ISO_WORK}/live/filesystem.module" <<'EOF'
01-base.squashfs
02-usr-share.squashfs
03-redteam-opt.squashfs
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
