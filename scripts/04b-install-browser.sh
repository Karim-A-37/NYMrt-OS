#!/usr/bin/env bash
# Stage 04b: Install NYMrt Browser (Rust core + hardened Firefox ESR config + Red Team XPI)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"
require_root

ROOTFS="${REPO_ROOT}/build/rootfs"
CACHE_DIR="${REPO_ROOT}/build/cache/browser"
CFG_DIR="${REPO_ROOT}/browser/firefox-config"

[[ -d "${ROOTFS}" ]] || die "Rootfs not found; run Stage 01 first."

if [[ ! -f "${CACHE_DIR}/nym-browser" || ! -f "${CACHE_DIR}/nymrt-rt@nymrt.os.xpi" ]]; then
  log_info "Browser artifacts not cached; building via browser/build-browser.sh"
  "${REPO_ROOT}/browser/build-browser.sh"
fi

log_step "Stage 04b: Installing NYMrt Browser into rootfs"

# 1. Rust launcher binary + Native Messaging host wrapper + Rust OS tools
install -D -m 0755 "${CACHE_DIR}/nym-browser" "${ROOTFS}/usr/local/bin/nym-browser"
install -D -m 0755 "${CACHE_DIR}/nym-status"  "${ROOTFS}/usr/local/bin/nym-status"
install -D -m 0755 "${CACHE_DIR}/nym-cli"     "${ROOTFS}/usr/local/bin/nym-tools"
ln -sfn /usr/local/bin/nym-tools "${ROOTFS}/usr/local/bin/nym-target"
mkdir -p "${ROOTFS}/usr/local/libexec"
cat > "${ROOTFS}/usr/local/libexec/nymrt-browser-host" <<'EOF'
#!/usr/bin/env bash
exec /usr/local/bin/nym-browser --host
EOF
chmod 0755 "${ROOTFS}/usr/local/libexec/nymrt-browser-host"

# 2. Native Messaging manifest
install -D -m 0644 "${CFG_DIR}/native-host.json" \
  "${ROOTFS}/usr/lib/mozilla/native-messaging-hosts/nymrt_browser_host.json"

# 3. Hardened Firefox ESR AutoConfig
install -D -m 0644 "${CFG_DIR}/autoconfig.js" \
  "${ROOTFS}/usr/lib/firefox-esr/defaults/pref/autoconfig.js"
install -D -m 0644 "${CFG_DIR}/nymrt.cfg" \
  "${ROOTFS}/usr/lib/firefox-esr/nymrt.cfg"

# 4. Pre-installed Red Team WebExtension (.xpi)
install -D -m 0644 "${CACHE_DIR}/nymrt-rt@nymrt.os.xpi" \
  "${ROOTFS}/usr/lib/firefox-esr/distribution/extensions/nymrt-rt@nymrt.os.xpi"

# 5. Catppuccin Mocha userChrome.css template & certs directory
install -D -m 0644 "${CFG_DIR}/userChrome.css" \
  "${ROOTFS}/etc/skel/.config/nymrt-browser/userChrome.css"
mkdir -p "${ROOTFS}/opt/nymrt/certs"

# 6. Desktop entry for Rofi / app launchers
mkdir -p "${ROOTFS}/usr/share/applications"
cat > "${ROOTFS}/usr/share/applications/nymrt-browser.desktop" <<'EOF'
[Desktop Entry]
Name=NYMrt Browser
Comment=Dedicated Red Team Browser (Rust Core + Hardened Firefox ESR)
Exec=/usr/local/bin/nym-browser %u
Icon=firefox-esr
Terminal=false
Type=Application
Categories=Network;WebBrowser;Security;
EOF

log_ok "Stage 04b complete: NYMrt Browser installed as primary browser"
