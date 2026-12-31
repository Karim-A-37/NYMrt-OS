#!/usr/bin/env bash
# Shared helper library for NYMSec OS build scripts

set -euo pipefail

# Ensure clean colors only when attached to a TTY or requested
if [[ -t 1 || "${NO_COLOR:-0}" == "0" ]]; then
  _C_RESET='\033[0m'
  _C_BLUE='\033[38;2;137;180;250m'
  _C_TEAL='\033[38;2;148;226;213m'
  _C_GREEN='\033[38;2;166;227;161m'
  _C_AMBER='\033[38;2;249;226;175m'
  _C_RED='\033[38;2;243;139;168m'
else
  _C_RESET=''
  _C_BLUE=''
  _C_TEAL=''
  _C_GREEN=''
  _C_AMBER=''
  _C_RED=''
fi

log_info() { printf "%b[INFO]%b %s\n" "${_C_BLUE}" "${_C_RESET}" "$*"; }
log_step() { printf "\n%b==>%b %s\n" "${_C_TEAL}" "${_C_RESET}" "$*"; }
log_ok()   { printf "%b[ OK ]%b %s\n" "${_C_GREEN}" "${_C_RESET}" "$*"; }
log_warn() { printf "%b[WARN]%b %s\n" "${_C_AMBER}" "${_C_RESET}" "$*" >&2; }
log_err()  { printf "%b[ERR ]%b %s\n" "${_C_RED}" "${_C_RESET}" "$*" >&2; }

die() {
  log_err "$*"
  exit 1
}

require_root() {
  if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    die "This script must be run as root (try: sudo $0 $*)"
  fi
}

require_cmds() {
  local missing=()
  local cmd
  for cmd in "$@"; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
      missing+=("$cmd")
    fi
  done
  if (( ${#missing[@]} > 0 )); then
    die "Missing required command(s): ${missing[*]}"
  fi
}

retry_cmd() {
  local attempts="$1"
  local delay="$2"
  shift 2
  local n=1
  until "$@"; do
    if (( n >= attempts )); then
      return 1
    fi
    log_warn "Command failed (attempt ${n}/${attempts}), retrying in ${delay}s: $*"
    sleep "${delay}"
    n=$((n + 1))
  done
}

# Cleanup tracking for chroot bind mounts and loop devices
_NYMSEC_MOUNTED_ROOTFS=()
_NYMSEC_LOOP_DEVS=()
_NYMSEC_MOUNT_DIRS=()

register_chroot_cleanup() {
  local rootfs="$1"
  _NYMSEC_MOUNTED_ROOTFS+=("${rootfs}")
}

register_loop_cleanup() {
  local dev="$1"
  _NYMSEC_LOOP_DEVS+=("${dev}")
}

register_mount_cleanup() {
  local mnt="$1"
  _NYMSEC_MOUNT_DIRS+=("${mnt}")
}

cleanup_all() {
  local i mnt rootfs dev
  # Unmount tracked generic mount dirs in reverse order
  if (( ${#_NYMSEC_MOUNT_DIRS[@]} > 0 )); then
    for (( i=${#_NYMSEC_MOUNT_DIRS[@]}-1; i>=0; i-- )); do
      mnt="${_NYMSEC_MOUNT_DIRS[i]}"
      if mountpoint -q "${mnt}" 2>/dev/null; then
        umount -lf "${mnt}" 2>/dev/null || true
      fi
    done
  fi

  # Unmount tracked chroots in reverse order
  if (( ${#_NYMSEC_MOUNTED_ROOTFS[@]} > 0 )); then
    for (( i=${#_NYMSEC_MOUNTED_ROOTFS[@]}-1; i>=0; i-- )); do
      rootfs="${_NYMSEC_MOUNTED_ROOTFS[i]}"
      umount_chroot "${rootfs}" || true
    done
  fi

  # Detach tracked loop devices in reverse order
  if (( ${#_NYMSEC_LOOP_DEVS[@]} > 0 )); then
    for (( i=${#_NYMSEC_LOOP_DEVS[@]}-1; i>=0; i-- )); do
      dev="${_NYMSEC_LOOP_DEVS[i]}"
      if [[ -b "${dev}" ]]; then
        losetup -d "${dev}" 2>/dev/null || true
      fi
    done
  fi
}

install_cleanup_trap() {
  trap cleanup_all EXIT INT TERM
}

mount_chroot() {
  local rootfs="$1"
  [[ -d "${rootfs}" ]] || die "Rootfs directory does not exist: ${rootfs}"

  mkdir -p "${rootfs}/dev/pts" "${rootfs}/proc" "${rootfs}/sys" "${rootfs}/run" "${rootfs}/tmp"

  if ! mountpoint -q "${rootfs}/dev"; then
    mount --bind /dev "${rootfs}/dev"
  fi
  if ! mountpoint -q "${rootfs}/dev/pts"; then
    mount --bind /dev/pts "${rootfs}/dev/pts"
  fi
  if ! mountpoint -q "${rootfs}/proc"; then
    mount -t proc proc "${rootfs}/proc"
  fi
  if ! mountpoint -q "${rootfs}/sys"; then
    mount -t sysfs sysfs "${rootfs}/sys"
  fi
  if ! mountpoint -q "${rootfs}/run"; then
    mount -t tmpfs tmpfs "${rootfs}/run"
  fi

  # Ensure DNS resolution inside chroot
  if [[ -f /etc/resolv.conf ]]; then
    if [[ -L "${rootfs}/etc/resolv.conf" ]]; then
      rm -f "${rootfs}/etc/resolv.conf"
    fi
    cp -f /etc/resolv.conf "${rootfs}/etc/resolv.conf"
  fi
}

umount_chroot() {
  local rootfs="$1"
  [[ -d "${rootfs}" ]] || return 0
  local sub
  for sub in run sys proc dev/pts dev; do
    if mountpoint -q "${rootfs}/${sub}" 2>/dev/null; then
      umount -lf "${rootfs}/${sub}" 2>/dev/null || true
    fi
  done
}

run_in_chroot() {
  local rootfs="$1"
  shift
  chroot "${rootfs}" /usr/bin/env -i \
    HOME=/root \
    TERM="${TERM:-xterm-256color}" \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    DEBIAN_FRONTEND=noninteractive \
    LC_ALL=C.UTF-8 \
    LANG=C.UTF-8 \
    "$@"
}

install_policy_rcd() {
  local rootfs="$1"
  mkdir -p "${rootfs}/usr/sbin"
  cat > "${rootfs}/usr/sbin/policy-rc.d" <<'EOF'
#!/bin/sh
exit 101
EOF
  chmod 0755 "${rootfs}/usr/sbin/policy-rc.d"
}

remove_policy_rcd() {
  local rootfs="$1"
  rm -f "${rootfs}/usr/sbin/policy-rc.d"
}

# Read a .list manifest stripping blank lines and # comments
read_package_list() {
  local file="$1"
  [[ -f "${file}" ]] || die "Package list not found: ${file}"
  sed -e 's/#.*$//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^$/d' "${file}"
}

load_build_env() {
  local repo_root="$1"
  local env_file="${repo_root}/config/build.env"
  [[ -f "${env_file}" ]] || die "Missing build config: ${env_file}"
  # shellcheck disable=SC1090
  source "${env_file}"
}
