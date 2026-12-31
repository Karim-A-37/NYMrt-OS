#!/usr/bin/env bash
# Stage 04b: Install NYMrt standalone native Red Team Browser (GTK3 + WebKit2GTK + Rust core)
# plus compiled Rust OS utilities (nym-status, nym-tools, nym-target)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"
require_root
install_cleanup_trap

ROOTFS="${REPO_ROOT}/build/rootfs"
CACHE_DIR="${REPO_ROOT}/build/cache/browser"
UI_SRC="${REPO_ROOT}/browser/native-ui/nym-browser-ui.c"
STARTPAGE_SRC="${REPO_ROOT}/browser/native-ui/startpage.html"
ENGINES_SRC="${REPO_ROOT}/browser/data/engines.json"

[[ -d "${ROOTFS}" ]] || die "Rootfs not found; run Stage 01 first."

if [[ ! -f "${CACHE_DIR}/nym-browser-core" || ! -f "${CACHE_DIR}/nym-status" || ! -f "${CACHE_DIR}/nym-cli" ]]; then
  log_info "Rust binaries not cached; building via browser/build-browser.sh"
  "${REPO_ROOT}/browser/build-browser.sh"
fi

log_step "Stage 04b: Installing Rust core binaries & browser assets"
install -D -m 0755 "${CACHE_DIR}/nym-browser-core" "${ROOTFS}/usr/local/bin/nym-browser-core"
install -D -m 0755 "${CACHE_DIR}/nym-status"       "${ROOTFS}/usr/local/bin/nym-status"
install -D -m 0755 "${CACHE_DIR}/nym-cli"          "${ROOTFS}/usr/local/bin/nym-tools"
ln -sfn nym-tools "${ROOTFS}/usr/local/bin/nym-target"

mkdir -p "${ROOTFS}/opt/nymrt/browser" "${ROOTFS}/opt/nymrt/certs"
install -D -m 0644 "${STARTPAGE_SRC}" "${ROOTFS}/opt/nymrt/browser/startpage.html"
install -D -m 0644 "${ENGINES_SRC}"   "${ROOTFS}/opt/nymrt/browser/engines.json"

# Copy C source temporarily into chroot and compile against Debian's GTK3 + WebKit2GTK 4.1
log_step "Compiling native NYMrt Browser UI (GTK3 + WebKit2GTK 4.1)"
cp -f "${UI_SRC}" "${ROOTFS}/tmp/nym-browser-ui.c"

mount_chroot "${ROOTFS}"
register_chroot_cleanup "${ROOTFS}"
install_policy_rcd "${ROOTFS}"

run_in_chroot "${ROOTFS}" bash -c '
  set -euo pipefail
  apt-get update -qq
  apt-get install -y --no-install-recommends libgtk-3-dev libwebkit2gtk-4.1-dev
  gcc -O2 -Wno-deprecated-declarations /tmp/nym-browser-ui.c \
    $(pkg-config --cflags --libs gtk+-3.0 webkit2gtk-4.1) \
    -o /usr/local/bin/nym-browser
  chmod 0755 /usr/local/bin/nym-browser
  apt-get purge -y libgtk-3-dev libwebkit2gtk-4.1-dev >/dev/null 2>&1 || true
  apt-get autoremove -y >/dev/null 2>&1 || true
  rm -f /tmp/nym-browser-ui.c
'

remove_policy_rcd "${ROOTFS}"
log_ok "Stage 04b complete: standalone NYMrt Browser + Rust OS tools installed"
