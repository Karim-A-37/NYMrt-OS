#!/usr/bin/env bash
# Stage 06: Build bootable VMware monolithicSparse VMDK + tuned VMX (5 GB RAM / 2 vCPUs)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"
require_root
require_cmds truncate parted losetup mkfs.vfat mkfs.ext4 rsync blkid qemu-img sha256sum
install_cleanup_trap

ROOTFS="${REPO_ROOT}/build/rootfs"
OUT_DIR="${REPO_ROOT}/output/vmware"
RAW_IMG="${REPO_ROOT}/build/nymsec-disk.raw"
MNT="${REPO_ROOT}/build/mnt-vmdk"

[[ -d "${ROOTFS}" ]] || die "Rootfs not found; run Stages 01-05 first."

mkdir -p "${OUT_DIR}" "${MNT}"
rm -f "${RAW_IMG}" "${OUT_DIR}/${OS_NAME}.vmdk" "${OUT_DIR}/${OS_NAME}.vmx" "${OUT_DIR}/SHA256SUMS"

log_step "Stage 06: Creating ${VMDK_SIZE_GB}G sparse GPT raw disk image"
truncate -s "${VMDK_SIZE_GB}G" "${RAW_IMG}"

parted -s "${RAW_IMG}" mklabel gpt \
  mkpart bios_grub 1MiB 2MiB \
  set 1 bios_grub on \
  mkpart ESP fat32 2MiB 258MiB \
  set 2 esp on \
  mkpart primary ext4 258MiB 100%

LOOP_DEV="$(losetup -Pf --show "${RAW_IMG}")"
register_loop_cleanup "${LOOP_DEV}"
partprobe "${LOOP_DEV}" 2>/dev/null || true
udevadm settle || sleep 1

P_EFI="${LOOP_DEV}p2"
P_ROOT="${LOOP_DEV}p3"

mkfs.vfat -F32 -n NYMSEC_EFI "${P_EFI}"
mkfs.ext4 -F -L NYMSEC_ROOT "${P_ROOT}"

mount "${P_ROOT}" "${MNT}"
register_mount_cleanup "${MNT}"
mkdir -p "${MNT}/boot/efi"
mount "${P_EFI}" "${MNT}/boot/efi"
register_mount_cleanup "${MNT}/boot/efi"

log_info "Syncing rootfs into disk image..."
rsync -aHAX --numeric-ids \
  --exclude='/dev/*' --exclude='/proc/*' --exclude='/sys/*' \
  --exclude='/tmp/*' --exclude='/run/*' \
  "${ROOTFS}/" "${MNT}/"
mkdir -p "${MNT}"/{dev,proc,sys,tmp,run}
chmod 1777 "${MNT}/tmp"

ROOT_UUID="$(blkid -s UUID -o value "${P_ROOT}")"
EFI_UUID="$(blkid -s UUID -o value "${P_EFI}")"
cat > "${MNT}/etc/fstab" <<EOF
UUID=${ROOT_UUID}  /          ext4  defaults,noatime,commit=60,errors=remount-ro  0  1
UUID=${EFI_UUID}   /boot/efi  vfat  umask=0077                                    0  2
EOF

log_info "Installing BIOS + UEFI GRUB bootloader..."
mount_chroot "${MNT}"
register_chroot_cleanup "${MNT}"
run_in_chroot "${MNT}" grub-install --target=i386-pc "${LOOP_DEV}"
run_in_chroot "${MNT}" grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id="${OS_NAME}" --no-nvram --removable
run_in_chroot "${MNT}" update-grub
umount_chroot "${MNT}"

sync
umount "${MNT}/boot/efi"
umount "${MNT}"
losetup -d "${LOOP_DEV}"

log_step "Converting raw image to VMware VMDK (${OUT_DIR}/${OS_NAME}.vmdk)"
qemu-img convert -f raw -O vmdk -o subformat=monolithicSparse "${RAW_IMG}" "${OUT_DIR}/${OS_NAME}.vmdk"
rm -f "${RAW_IMG}"

# Render VMX template
sed \
  -e "s|__OS_NAME__|${OS_NAME}|g" \
  -e "s|__VM_RAM_MB__|${VM_RAM_MB}|g" \
  -e "s|__VM_VCPUS__|${VM_VCPUS}|g" \
  -e "s|__VMDK_FILE__|${OS_NAME}.vmdk|g" \
  "${REPO_ROOT}/vmware/NYMSec.vmx.tmpl" > "${OUT_DIR}/${OS_NAME}.vmx"

(
  cd "${OUT_DIR}"
  sha256sum "${OS_NAME}.vmdk" "${OS_NAME}.vmx" > SHA256SUMS
)

log_ok "Stage 06 complete: ${OUT_DIR}/${OS_NAME}.vmdk + ${OS_NAME}.vmx"
