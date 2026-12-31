#!/usr/bin/env bash
# Builds NYMrt Browser's zero-dependency Rust native core & packages the Red Team WebExtension.
# Outputs: build/cache/browser/nym-browser and build/cache/browser/nymrt-rt@nymrt.os.xpi

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=../scripts/lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

CACHE_DIR="${REPO_ROOT}/build/cache/browser"
RUST_DIR="${SCRIPT_DIR}/rust-core"
EXT_DIR="${SCRIPT_DIR}/extension"
OUT_BIN="${CACHE_DIR}/nym-browser"
OUT_XPI="${CACHE_DIR}/nymrt-rt@nymrt.os.xpi"

mkdir -p "${CACHE_DIR}"

log_step "Building NYMrt Browser Rust native core"
if command -v cargo >/dev/null 2>&1; then
  cargo build --release --manifest-path "${RUST_DIR}/Cargo.toml"
  cp -f "${RUST_DIR}/target/release/nym-browser" "${OUT_BIN}"
elif command -v rustc >/dev/null 2>&1; then
  rustc --edition 2021 -O -C lto=yes -C codegen-units=1 -C strip=symbols \
    "${RUST_DIR}/src/main.rs" -o "${OUT_BIN}"
else
  die "Neither cargo nor rustc found. Install Rust toolchain to build nym-browser."
fi
chmod 0755 "${OUT_BIN}"
log_ok "Built native binary: ${OUT_BIN}"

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
