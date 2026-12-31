#!/usr/bin/env bash
# NYMrt OS — Master Build Pipeline
# Usage: sudo ./build.sh [--profile full|minimal] [--kernel custom|prebuilt] [--target all|vmdk|iso|rootfs] [--jobs N] [--clean]

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"

PROFILE="${DEFAULT_PROFILE}"
KERNEL_MODE="${DEFAULT_KERNEL_MODE}"
TARGET="${DEFAULT_TARGET}"
JOBS="$(nproc 2>/dev/null || echo 2)"
CLEAN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile) PROFILE="${2:?--profile requires full|minimal}"; shift 2 ;;
    --kernel)  KERNEL_MODE="${2:?--kernel requires custom|prebuilt}"; shift 2 ;;
    --target)  TARGET="${2:?--target requires all|vmdk|iso|rootfs}"; shift 2 ;;
    --jobs)    JOBS="${2:?--jobs requires a number}"; shift 2 ;;
    --clean)   CLEAN=1; shift ;;
    -h|--help)
      cat <<'EOF'
Usage: sudo ./build.sh [options]
  --profile full|minimal      Tooling profile (default: full)
  --kernel custom|prebuilt    Kernel mode (default: custom)
  --target all|vmdk|iso|rootfs Output target (default: all)
  --jobs N                    Parallel build jobs (default: nproc)
  --clean                     Clean build/rootfs and output/ before building
EOF
      exit 0
      ;;
    *) die "Unknown option: $1" ;;
  esac
done

case "${PROFILE}" in full|minimal) ;; *) die "Invalid --profile: ${PROFILE}" ;; esac
case "${KERNEL_MODE}" in custom|prebuilt) ;; *) die "Invalid --kernel: ${KERNEL_MODE}" ;; esac
case "${TARGET}" in all|vmdk|iso|rootfs) ;; *) die "Invalid --target: ${TARGET}" ;; esac

require_root

# Ensure Unix execute bits even if repository was checked out from Windows
chmod +x "${REPO_ROOT}/build.sh" \
         "${REPO_ROOT}/kernel/"*.sh \
         "${REPO_ROOT}/browser/"*.sh \
         "${REPO_ROOT}/scripts/"*.sh \
         "${REPO_ROOT}/rootfs-overlay/usr/local/bin/nym-"* \
         "${REPO_ROOT}/rootfs-overlay/etc/skel/.config/i3blocks/scripts/"*.sh

if [[ "${CLEAN}" -eq 1 ]]; then
  log_step "Cleaning build/rootfs and output/"
  rm -rf "${REPO_ROOT}/build/rootfs" "${REPO_ROOT}/output"
fi

log_step "Building ${OS_NAME} ${OS_VERSION} (profile=${PROFILE}, kernel=${KERNEL_MODE}, target=${TARGET}, jobs=${JOBS})"

"${REPO_ROOT}/scripts/01-bootstrap.sh"
"${REPO_ROOT}/scripts/02-install-kernel.sh" "${KERNEL_MODE}" "${JOBS}"
"${REPO_ROOT}/scripts/03-install-packages.sh" "${PROFILE}"
"${REPO_ROOT}/scripts/04-install-tools.sh" "${PROFILE}"
"${REPO_ROOT}/scripts/04b-install-browser.sh"
"${REPO_ROOT}/scripts/05-configure-system.sh" "${PROFILE}"

if [[ "${TARGET}" == "vmdk" || "${TARGET}" == "all" ]]; then
  "${REPO_ROOT}/scripts/06-build-vmdk.sh"
fi

if [[ "${TARGET}" == "iso" || "${TARGET}" == "all" ]]; then
  "${REPO_ROOT}/scripts/07-build-iso.sh"
fi

log_ok "NYMrt OS build pipeline finished (target=${TARGET}). Artifacts are in ${REPO_ROOT}/output/"
