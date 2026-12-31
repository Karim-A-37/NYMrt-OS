#!/usr/bin/env bash
# Stage 03: Install Debian base, pinned kali-rolling repo, and full Red Team package manifests
# Usage: ./scripts/03-install-packages.sh <profile: full|minimal> [phase: base|domains|all]

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"
require_root
install_cleanup_trap

PROFILE="${1:-${DEFAULT_PROFILE}}"
PHASE="${2:-all}"
ROOTFS="${REPO_ROOT}/build/rootfs"
PKG_DIR="${REPO_ROOT}/packages"

[[ -d "${ROOTFS}" ]] || die "Rootfs not found; run Stage 01 first."

mount_chroot "${ROOTFS}"
register_chroot_cleanup "${ROOTFS}"
install_policy_rcd "${ROOTFS}"

if [[ "${PHASE}" == "base" || "${PHASE}" == "all" ]]; then
  log_step "Stage 03 (base): Installing base Debian packages"
  run_in_chroot "${ROOTFS}" apt-get update -qq

  run_in_chroot "${ROOTFS}" bash -c '
    echo "wireshark-common wireshark-common/install-setuid boolean true" | debconf-set-selections || true
    echo "tzdata tzdata/Areas select UTC" | debconf-set-selections || true
    echo "tzdata tzdata/Zones/UTC select UTC" | debconf-set-selections || true
  '

  mapfile -t BASE_PKGS < <(read_package_list "${PKG_DIR}/01-base-system.list")
  run_in_chroot "${ROOTFS}" apt-get install -y --no-install-recommends "${BASE_PKGS[@]}"
  log_ok "Installed ${#BASE_PKGS[@]} base system packages"

  run_in_chroot "${ROOTFS}" bash -c '
    sed -i "s/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/" /etc/locale.gen
    locale-gen
    update-locale LANG=en_US.UTF-8
  '
fi

if [[ ( "${PHASE}" == "domains" || "${PHASE}" == "all" ) && "${PROFILE}" == "full" ]]; then
  SKIPPED_PKGS=()

  # Install standard Debian domain manifests (02..07)
  for list_file in "${PKG_DIR}"/0[2-7]-*.list; do
    [[ -f "${list_file}" ]] || continue
    list_name="$(basename "${list_file}")"
    log_step "Installing Debian manifest: ${list_name}"
    mapfile -t DOMAIN_PKGS < <(read_package_list "${list_file}")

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

  # Bind Kali rolling repository at low APT priority (100) so all Debian repos stay primary (900)
  log_step "Binding pinned kali-rolling APT repository (Pin-Priority: 100)"
  if run_in_chroot "${ROOTFS}" bash -c '
    set -euo pipefail
    mkdir -p /usr/share/keyrings /etc/apt/preferences.d
    curl -fsSL https://archive.kali.org/archive-key.asc | gpg --dearmor --yes -o /usr/share/keyrings/kali-archive-keyring.gpg
    echo "deb [signed-by=/usr/share/keyrings/kali-archive-keyring.gpg] http://http.kali.org/kali kali-rolling main contrib non-free non-free-firmware" > /etc/apt/sources.list.d/kali.list
    cat > /etc/apt/preferences.d/99-kali-pin <<PIN
Package: *
Pin: release o=Debian
Pin-Priority: 900

Package: *
Pin: release o=Kali
Pin-Priority: 100
PIN
    apt-get update -qq
  '; then
    log_ok "Pinned kali-rolling repo configured"
    if [[ -f "${PKG_DIR}/08-kali-redteam.list" ]]; then
      log_step "Installing Kali Red Team manifest: 08-kali-redteam.list"
      mapfile -t KALI_PKGS < <(read_package_list "${PKG_DIR}/08-kali-redteam.list")
      for (( i=0; i<${#KALI_PKGS[@]}; i+=10 )); do
        chunk=("${KALI_PKGS[@]:i:10}")
        if ! run_in_chroot "${ROOTFS}" apt-get install -y --no-install-recommends -t kali-rolling "${chunk[@]}"; then
          for pkg in "${chunk[@]}"; do
            if ! run_in_chroot "${ROOTFS}" apt-get install -y --no-install-recommends -t kali-rolling "${pkg}" >/dev/null 2>&1; then
              log_warn "  skipped kali package (will fallback if available): ${pkg}"
              SKIPPED_PKGS+=("kali:${pkg}")
            fi
          done
        fi
      done
    fi
  else
    log_warn "Could not configure kali-rolling repo; Stage 04 will install fallback tools."
  fi

  if (( ${#SKIPPED_PKGS[@]} > 0 )); then
    log_warn "Summary of skipped APT packages (${#SKIPPED_PKGS[@]}): ${SKIPPED_PKGS[*]}"
  fi
fi

remove_policy_rcd "${ROOTFS}"
log_ok "Stage 03 complete (profile=${PROFILE}, phase=${PHASE})"
