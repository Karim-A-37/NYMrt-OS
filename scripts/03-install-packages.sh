#!/usr/bin/env bash
# Stage 03: Install Debian base & domain pentesting package manifests

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"
require_root
install_cleanup_trap

PROFILE="${1:-${DEFAULT_PROFILE}}"
ROOTFS="${REPO_ROOT}/build/rootfs"
PKG_DIR="${REPO_ROOT}/packages"

[[ -d "${ROOTFS}" ]] || die "Rootfs not found; run Stage 01 first."

mount_chroot "${ROOTFS}"
register_chroot_cleanup "${ROOTFS}"
install_policy_rcd "${ROOTFS}"

log_step "Stage 03: Installing base Debian packages"
run_in_chroot "${ROOTFS}" apt-get update -qq

# Pre-seed wireshark non-root capture debconf question
run_in_chroot "${ROOTFS}" bash -c '
  echo "wireshark-common wireshark-common/install-setuid boolean true" | debconf-set-selections || true
  echo "tzdata tzdata/Areas select UTC" | debconf-set-selections || true
  echo "tzdata tzdata/Zones/UTC select UTC" | debconf-set-selections || true
'

mapfile -t BASE_PKGS < <(read_package_list "${PKG_DIR}/01-base-system.list")
run_in_chroot "${ROOTFS}" apt-get install -y --no-install-recommends "${BASE_PKGS[@]}"
log_ok "Installed ${#BASE_PKGS[@]} base system packages"

# Generate UTF-8 locale
run_in_chroot "${ROOTFS}" bash -c '
  sed -i "s/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/" /etc/locale.gen
  locale-gen
  update-locale LANG=en_US.UTF-8
'

if [[ "${PROFILE}" == "full" ]]; then
  SKIPPED_PKGS=()
  for list_file in "${PKG_DIR}"/0[2-7]-*.list; do
    [[ -f "${list_file}" ]] || continue
    list_name="$(basename "${list_file}")"
    log_step "Installing domain manifest: ${list_name}"
    mapfile -t DOMAIN_PKGS < <(read_package_list "${list_file}")

    # Try batch install first (fast); on missing package in snapshot, fall back per-package
    if ! run_in_chroot "${ROOTFS}" apt-get install -y --no-install-recommends "${DOMAIN_PKGS[@]}"; then
      log_warn "Batch install had unavailable package(s) in ${list_name}; retrying individually"
      for pkg in "${DOMAIN_PKGS[@]}"; do
        if ! run_in_chroot "${ROOTFS}" apt-get install -y --no-install-recommends "${pkg}" >/dev/null 2>&1; then
          log_warn "  skipped unavailable package: ${pkg}"
          SKIPPED_PKGS+=("${pkg}")
        fi
      done
    fi
  done

  if (( ${#SKIPPED_PKGS[@]} > 0 )); then
    log_warn "Summary of skipped APT packages (${#SKIPPED_PKGS[@]}): ${SKIPPED_PKGS[*]}"
  fi
fi

remove_policy_rcd "${ROOTFS}"
log_ok "Stage 03 complete (profile=${PROFILE})"
