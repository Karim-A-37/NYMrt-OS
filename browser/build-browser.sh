#!/usr/bin/env bash
# Builds NYMrt's zero-dependency Rust suite (nym-browser, nym-status, nym-cli)
# and packages the Red Team WebExtension (.xpi).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=../scripts/lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

CACHE_DIR="${REPO_ROOT}/build/cache/browser"
EXT_DIR="${SCRIPT_DIR}/extension"
OUT_XPI="${CACHE_DIR}/nymrt-rt@nymrt.os.xpi"

mkdir -p "${CACHE_DIR}"

build_rust_bin() {
  local name="$1"
  local crate_dir="$2"
  local out_bin="${CACHE_DIR}/${name}"
  log_step "Building Rust binary: ${name}"
  if command -v cargo >/dev/null 2>&1; then
    cargo build --release --manifest-path "${crate_dir}/Cargo.toml"
    cp -f "${crate_dir}/target/release/${name}" "${out_bin}"
  elif command -v rustc >/dev/null 2>&1; then
    rustc --edition 2021 -O -C lto=yes -C codegen-units=1 -C strip=symbols \
      "${crate_dir}/src/main.rs" -o "${out_bin}"
  else
    die "Neither cargo nor rustc found. Install Rust toolchain to build ${name}."
  fi
  chmod 0755 "${out_bin}"
  log_ok "Built ${out_bin}"
}

build_rust_bin "nym-browser" "${SCRIPT_DIR}/rust-core"
build_rust_bin "nym-status"  "${REPO_ROOT}/rust-tools/nym-status"
build_rust_bin "nym-cli"     "${REPO_ROOT}/rust-tools/nym-cli"

log_step "Packaging NYMrt Red Team WebExtension (.xpi)"
rm -f "${OUT_XPI}"
if command -v zip >/dev/null 2>&1; then
  (
    cd "${EXT_DIR}"
    zip -r -q "${OUT_XPI}" .
  )
else
  python3 -c "
import pathlib, zipfile
ext_dir = pathlib.Path('${EXT_DIR}')
out_xpi = pathlib.Path('${OUT_XPI}')
with zipfile.ZipFile(out_xpi, 'w', zipfile.ZIP_DEFLATED) as zf:
    for p in sorted(ext_dir.rglob('*')):
        if p.is_file():
            zf.write(p, p.relative_to(ext_dir).as_posix())
"
fi
log_ok "Packaged extension: ${OUT_XPI}"
