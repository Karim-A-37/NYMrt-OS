#!/usr/bin/env bash
# Stage 05: Apply rootfs-overlay, user setup, service masking, branding, and cleanup

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"
require_root
install_cleanup_trap

ROOTFS="${REPO_ROOT}/build/rootfs"
OVERLAY="${REPO_ROOT}/rootfs-overlay"

[[ -d "${ROOTFS}" ]] || die "Rootfs not found; run Stage 01 first."

log_step "Stage 05: Applying rootfs overlay & system configuration"
rsync -a "${OVERLAY}/" "${ROOTFS}/"

# Enforce strict permissions
chmod 0440 "${ROOTFS}/etc/sudoers.d/nymrt"
find "${ROOTFS}/usr/local/bin" -maxdepth 1 -type f -name 'nym-*' -exec chmod 0755 {} +
find "${ROOTFS}/opt/nymrt/automation" -type f -name '*.sh' -exec chmod 0755 {} + 2>/dev/null || true
find "${ROOTFS}/etc/skel/Desktop" -type f -name '*.desktop' -exec chmod 0755 {} + 2>/dev/null || true

mount_chroot "${ROOTFS}"
register_chroot_cleanup "${ROOTFS}"

# Brand /etc/os-release while preserving Debian compatibility (ID_LIKE=debian)
cat > "${ROOTFS}/etc/os-release" <<EOF
PRETTY_NAME="${OS_NAME} Linux ${OS_VERSION}"
NAME="${OS_NAME}"
VERSION_ID="${OS_VERSION}"
VERSION="${OS_VERSION} (${DEBIAN_RELEASE})"
VERSION_CODENAME=${DEBIAN_RELEASE}
ID=${OS_ID}
ID_LIKE=debian
HOME_URL="https://github.com/Karim-A-37/NYMrt-OS"
EOF

# Configure default non-root user with passwordless sudo & zsh
run_in_chroot "${ROOTFS}" env OS_USER="${OS_USER}" OS_PASS="${OS_PASS}" bash -c '
  set -euo pipefail
  if ! id -u "$OS_USER" >/dev/null 2>&1; then
    useradd -m -s /usr/bin/zsh "$OS_USER"
  else
    usermod -s /usr/bin/zsh "$OS_USER"
  fi
  echo "${OS_USER}:${OS_PASS}" | chpasswd
  echo "root:${OS_PASS}" | chpasswd

  for grp in sudo wireshark dialout netdev video audio; do
    getent group "$grp" >/dev/null 2>&1 && usermod -aG "$grp" "$OS_USER" || true
  done

  cp -a /etc/skel/. "/home/${OS_USER}/"
  mkdir -p "/home/${OS_USER}/engagements" "/home/${OS_USER}/Pictures/screenshots"
  ln -sfn /opt/nymrt/automation "/home/${OS_USER}/automation"
  chown -R "${OS_USER}:${OS_USER}" "/home/${OS_USER}"

  # Render NYMrt tactical wallpaper & LightDM avatar SVG -> PNG
  if command -v rsvg-convert >/dev/null 2>&1; then
    [[ -f /usr/share/backgrounds/nymrt-wallpaper.svg ]] && rsvg-convert -w 1920 -h 1080 /usr/share/backgrounds/nymrt-wallpaper.svg -o /usr/share/backgrounds/nymrt-wallpaper.png || true
    [[ -f /usr/share/pixmaps/nymrt-avatar.svg ]] && rsvg-convert -w 256 -h 256 /usr/share/pixmaps/nymrt-avatar.svg -o /usr/share/pixmaps/nymrt-avatar.png || true
  fi

  # Non-root packet capture for Wireshark/tshark
  if [[ -x /usr/bin/dumpcap ]]; then
    setcap cap_net_raw,cap_net_admin=eip /usr/bin/dumpcap || true
  fi
'

# Disable/mask heavy background services at boot (start on demand via nym-svc)
log_info "Masking non-essential & heavy pentest background services"
run_in_chroot "${ROOTFS}" bash -c '
  set -euo pipefail
  systemctl enable lightdm.service NetworkManager.service open-vm-tools.service zramswap.service earlyoom.service >/dev/null 2>&1 || true

  if [[ -f /etc/nymrt/masked-services.list ]]; then
    while IFS= read -r svc; do
      svc="${svc%%#*}"
      svc="${svc// /}"
      [[ -n "$svc" ]] || continue
      systemctl disable "$svc" >/dev/null 2>&1 || true
      systemctl mask "$svc" >/dev/null 2>&1 || true
    done < /etc/nymrt/masked-services.list
  fi
'

# Fast GRUB defaults with classic eth0/wlan0 interface names
mkdir -p "${ROOTFS}/etc/default/grub.d"
cat > "${ROOTFS}/etc/default/grub.d/99-nymrt.cfg" <<EOF
GRUB_DISTRIBUTOR="${OS_NAME}"
GRUB_TIMEOUT=2
GRUB_CMDLINE_LINUX_DEFAULT="quiet net.ifnames=0 biosdevname=0"
EOF

# Remove policy-rc.d & shrink APT cache
remove_policy_rcd "${ROOTFS}"
run_in_chroot "${ROOTFS}" apt-get clean
rm -rf "${ROOTFS}/var/lib/apt/lists/"* "${ROOTFS}/var/cache/apt/archives/"*.deb

log_ok "Stage 05 complete"
