#!/usr/bin/env bash
# Builds NYMSec's custom VMware-tuned Linux LTS kernel as cached .deb packages.
# Usage: ./kernel/build-kernel.sh [--force] [--jobs N]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=../scripts/lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"

FORCE_BUILD=0
JOBS="$(nproc 2>/dev/null || echo 2)"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --force) FORCE_BUILD=1; shift ;;
    --jobs)  JOBS="${2:?--jobs requires a value}"; shift 2 ;;
    -h|--help)
      echo "Usage: $0 [--force] [--jobs N]"
      exit 0
      ;;
    *) die "Unknown option: $1" ;;
  esac
done

require_cmds curl tar make gcc bc bison flex sha256sum dpkg-deb

CONFIG_FRAG="${SCRIPT_DIR}/nymsec-vmware.config"
CACHE_DIR="${REPO_ROOT}/build/cache/kernel"
SRC_ROOT="${REPO_ROOT}/build/kernel-src"
HASH_FILE="${CACHE_DIR}/config.sha256"

mkdir -p "${CACHE_DIR}" "${SRC_ROOT}"

CONFIG_HASH="$( (cat "${CONFIG_FRAG}"; echo "KERNEL_VERSION=${KERNEL_VERSION}"; echo "LOCALVERSION=${KERNEL_LOCALVERSION}") | sha256sum | awk '{print $1}' )"

# Reuse cached kernel .debs if config hash matches
if [[ "${FORCE_BUILD}" -eq 0 && -f "${HASH_FILE}" ]]; then
  CACHED_HASH="$(cat "${HASH_FILE}")"
  if [[ "${CACHED_HASH}" == "${CONFIG_HASH}" ]] && compgen -G "${CACHE_DIR}/linux-image-*${KERNEL_LOCALVERSION}*.deb" >/dev/null; then
    log_ok "Using cached custom kernel packages from ${CACHE_DIR} (hash: ${CONFIG_HASH:0:12})"
    exit 0
  fi
fi

# Resolve kernel version tarball URL (supports "6.12-latest" or a pinned 6.12.x version)
resolve_latest_612() {
  curl -fsSL https://www.kernel.org/releases.json | python3 -c '
import json, sys
data = json.load(sys.stdin)
for r in data.get("releases", []):
    v = r.get("version", "")
    if v.startswith("6.12."):
        print(v)
        break
' || true
}

KVER="${KERNEL_VERSION}"
if [[ "${KVER}" == "6.12-latest" ]]; then
  LATEST_612="$(resolve_latest_612)"
  [[ -n "${LATEST_612}" ]] || die "Failed to resolve the latest Linux 6.12.x kernel version."
  KVER="${LATEST_612}"
  log_info "Resolved latest Linux 6.12 LTS kernel: ${KVER}"
fi

TARBALL_URL="https://cdn.kernel.org/pub/linux/kernel/${KERNEL_SERIES}/linux-${KVER}.tar.xz"
TARBALL_PATH="${SRC_ROOT}/linux-${KVER}.tar.xz"

if [[ ! -f "${TARBALL_PATH}" ]]; then
  log_step "Downloading Linux kernel ${KVER}"
  if ! curl -fsSL --retry 3 -o "${TARBALL_PATH}" "${TARBALL_URL}"; then
    log_warn "Pinned kernel ${KVER} unavailable; querying latest 6.12.x LTS from kernel.org"
    rm -f "${TARBALL_PATH}"
    LATEST_612="$(resolve_latest_612)"
    [[ -n "${LATEST_612}" ]] || die "Failed to resolve a Linux 6.12.x kernel version."
    KVER="${LATEST_612}"
    TARBALL_URL="https://cdn.kernel.org/pub/linux/kernel/${KERNEL_SERIES}/linux-${KVER}.tar.xz"
    TARBALL_PATH="${SRC_ROOT}/linux-${KVER}.tar.xz"
    log_info "Downloading fallback kernel ${KVER}"
    retry_cmd 3 5 curl -fsSL -o "${TARBALL_PATH}" "${TARBALL_URL}" || die "Failed to download ${TARBALL_URL}"
  fi
fi

KSRC_DIR="${SRC_ROOT}/linux-${KVER}"
if [[ ! -d "${KSRC_DIR}" ]]; then
  log_step "Extracting Linux ${KVER}"
  tar -xf "${TARBALL_PATH}" -C "${SRC_ROOT}"
fi

cd "${KSRC_DIR}"

log_step "Generating VMware-tuned .config"
make mrproper
make x86_64_defconfig
./scripts/kconfig/merge_config.sh -m .config "${CONFIG_FRAG}"
make olddefconfig

# Disable module signing keys so Debian bindeb-pkg succeeds cleanly without certs
./scripts/config --disable SYSTEM_TRUSTED_KEYS || true
./scripts/config --set-str SYSTEM_TRUSTED_KEYS "" || true
./scripts/config --disable SYSTEM_REVOCATION_KEYS || true
./scripts/config --set-str SYSTEM_REVOCATION_KEYS "" || true
./scripts/config --disable DEBUG_INFO || true
./scripts/config --enable DEBUG_INFO_NONE || true
./scripts/config --disable WERROR || true
make olddefconfig

PKG_VER="$(date +%Y%m%d)-1"
log_step "Compiling Linux ${KVER}${KERNEL_LOCALVERSION} with ${JOBS} job(s)"
make -j"${JOBS}" bindeb-pkg \
  KCFLAGS="-Wno-error" \
  LOCALVERSION="${KERNEL_LOCALVERSION}" \
  KDEB_PKGVERSION="${PKG_VER}" \
  KBUILD_BUILD_USER="${OS_ID}" \
  KBUILD_BUILD_HOST="${OS_HOSTNAME}"

log_step "Caching kernel .deb packages"
rm -f "${CACHE_DIR}"/*.deb
cp -v "${SRC_ROOT}"/linux-image-*${KERNEL_LOCALVERSION}*.deb "${CACHE_DIR}/"
if compgen -G "${SRC_ROOT}/linux-headers-*${KERNEL_LOCALVERSION}*.deb" >/dev/null; then
  cp -v "${SRC_ROOT}"/linux-headers-*${KERNEL_LOCALVERSION}*.deb "${CACHE_DIR}/"
fi
echo "${CONFIG_HASH}" > "${HASH_FILE}"

log_ok "Custom kernel build complete! Packages stored in ${CACHE_DIR}"
