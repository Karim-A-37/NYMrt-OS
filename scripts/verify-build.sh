#!/usr/bin/env bash
# Post-build Linux verification for NYMrt OS

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"

TARGET="${1:-all}"
ROOTFS="${REPO_ROOT}/build/rootfs"
ERRORS=0

check() {
  local desc="$1"
  shift
  if "$@"; then
    log_ok "$desc"
  else
    log_err "$desc"
    ERRORS=$((ERRORS + 1))
  fi
}

log_step "Verifying NYMrt build artifacts (target=${TARGET})"

check "Rootfs exists" test -d "${ROOTFS}"
check "Kernel vmlinuz exists in rootfs/boot" bash -c "compgen -G '${ROOTFS}/boot/vmlinuz-*' >/dev/null"
check "Initrd exists in rootfs/boot" bash -c "compgen -G '${ROOTFS}/boot/initrd.img-*' >/dev/null"

for helper in nym-svc nym-opsec nym-menu nym-cheatsheet nym-install nym-apt nym-auto nym-update; do
  check "Helper executable: ${helper}" test -x "${ROOTFS}/usr/local/bin/${helper}"
done

check "Sudoers file present" test -f "${ROOTFS}/etc/sudoers.d/nymrt"
check "policy-rc.d removed" test ! -f "${ROOTFS}/usr/sbin/policy-rc.d"
check "zramswap config present" test -f "${ROOTFS}/etc/default/zramswap"
check "sysctl tuning present" test -f "${ROOTFS}/etc/sysctl.d/99-nymrt.conf"
check "NYMrt Browser binary executable" test -x "${ROOTFS}/usr/local/bin/nym-browser"
check "NYMrt Browser Rust core executable" test -x "${ROOTFS}/usr/local/bin/nym-browser-core"
check "NYMrt Browser startpage present" test -f "${ROOTFS}/opt/nymrt/browser/startpage.html"
check "Rust nym-status executable" test -x "${ROOTFS}/usr/local/bin/nym-status"
check "Rust nym-tools executable" test -x "${ROOTFS}/usr/local/bin/nym-tools"
check "Rust nym-target symlink" test -L "${ROOTFS}/usr/local/bin/nym-target"
check "Automation directory present" test -d "${ROOTFS}/opt/nymrt/automation"
check "Wallpaper PNG rendered" test -s "${ROOTFS}/usr/share/backgrounds/nymrt-wallpaper.png"
check "earlyoom config present" test -f "${ROOTFS}/etc/default/earlyoom"
check "systemd timeout config present" test -f "${ROOTFS}/etc/systemd/system.conf.d/99-nymrt.conf"

if [[ "${TARGET}" == "vmdk" || "${TARGET}" == "all" ]]; then
  check "VMDK exists" test -s "${REPO_ROOT}/output/vmware/${OS_NAME}.vmdk"
  check "VMX exists" test -s "${REPO_ROOT}/output/vmware/${OS_NAME}.vmx"
  check "VMX RAM=5120" grep -q 'memsize = "5120"' "${REPO_ROOT}/output/vmware/${OS_NAME}.vmx"
  check "VMX vCPUs=2" grep -q 'numvcpus = "2"' "${REPO_ROOT}/output/vmware/${OS_NAME}.vmx"
  check "VMX pvscsi" grep -q 'pvscsi' "${REPO_ROOT}/output/vmware/${OS_NAME}.vmx"
  check "VMX vmxnet3" grep -q 'vmxnet3' "${REPO_ROOT}/output/vmware/${OS_NAME}.vmx"
fi

if [[ "${TARGET}" == "iso" || "${TARGET}" == "all" ]]; then
  check "ISO exists" test -s "${REPO_ROOT}/output/iso/${OS_NAME}.iso"
fi

if (( ERRORS > 0 )); then
  die "Verification failed with ${ERRORS} error(s)."
fi

log_ok "All NYMrt verification checks passed!"
