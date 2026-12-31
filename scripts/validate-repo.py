#!/usr/bin/env python3
"""Static repository validator for NYMrt OS v2.0 (zero external dependencies).

Runs cleanly on Windows Python 3 stdlib without installing anything.
Usage:
    python scripts/validate-repo.py [--fix-crlf]
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent

REQUIRED_FILES = [
    ".gitattributes",
    ".gitignore",
    "LICENSE",
    "README.md",
    "build.sh",
    "config/build.env",
    "kernel/nymrt-vmware.config",
    "kernel/build-kernel.sh",
    "scripts/lib/common.sh",
    "scripts/01-bootstrap.sh",
    "scripts/02-install-kernel.sh",
    "scripts/03-install-packages.sh",
    "scripts/04-install-tools.sh",
    "scripts/04b-install-browser.sh",
    "scripts/05-configure-system.sh",
    "scripts/06-build-vmdk.sh",
    "scripts/07-build-iso.sh",
    "scripts/verify-build.sh",
    "browser/build-browser.sh",
    "browser/data/engines.json",
    "browser/native-ui/nym-browser-ui.c",
    "browser/native-ui/startpage.html",
    "browser/rust-core/Cargo.toml",
    "browser/rust-core/src/main.rs",
    "browser/rust-core/src/json.rs",
    "browser/rust-core/src/proxy.rs",
    "browser/rust-core/src/scanner.rs",
    "browser/rust-core/src/codec.rs",
    "rust-tools/nym-status/Cargo.toml",
    "rust-tools/nym-status/src/main.rs",
    "rust-tools/nym-cli/Cargo.toml",
    "rust-tools/nym-cli/src/main.rs",
    "packages/01-base-system.list",
    "packages/02-network-recon.list",
    "packages/03-web-pentest.list",
    "packages/04-ad-internal.list",
    "packages/05-exploitation-cracking.list",
    "packages/06-wireless-hardware.list",
    "packages/07-reverse-pwn.list",
    "packages/08-kali-redteam.list",
    "rootfs-overlay/etc/default/zramswap",
    "rootfs-overlay/etc/default/earlyoom",
    "rootfs-overlay/etc/systemd/system.conf.d/99-nymrt.conf",
    "rootfs-overlay/etc/sysctl.d/99-nymrt.conf",
    "rootfs-overlay/etc/sudoers.d/nymrt",
    "rootfs-overlay/etc/nymrt/masked-services.list",
    "rootfs-overlay/etc/motd",
    "rootfs-overlay/etc/lightdm/lightdm.conf.d/50-nymrt.conf",
    "rootfs-overlay/etc/lightdm/lightdm-gtk-greeter.conf",
    "rootfs-overlay/etc/xdg/menus/applications-merged/nymrt-redteam.menu",
    "rootfs-overlay/usr/share/backgrounds/nymrt-wallpaper.svg",
    "rootfs-overlay/usr/share/pixmaps/nymrt-avatar.svg",
    "rootfs-overlay/etc/skel/.Xresources",
    "rootfs-overlay/etc/skel/.config/gtk-3.0/settings.ini",
    "rootfs-overlay/etc/skel/.config/gtk-3.0/gtk.css",
    "rootfs-overlay/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml",
    "rootfs-overlay/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml",
    "rootfs-overlay/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml",
    "rootfs-overlay/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml",
    "rootfs-overlay/etc/skel/.config/xfce4/terminal/terminalrc",
    "rootfs-overlay/etc/skel/.config/i3/config",
    "rootfs-overlay/etc/skel/.config/i3blocks/config",
    "rootfs-overlay/etc/skel/.config/rofi/config.rasi",
    "rootfs-overlay/etc/skel/.zshrc",
    "rootfs-overlay/etc/skel/.tmux.conf",
    "rootfs-overlay/etc/skel/.gdbinit",
    "rootfs-overlay/usr/local/bin/nym-svc",
    "rootfs-overlay/usr/local/bin/nym-opsec",
    "rootfs-overlay/usr/local/bin/nym-menu",
    "rootfs-overlay/usr/local/bin/nym-cheatsheet",
    "rootfs-overlay/usr/local/bin/nym-install",
    "rootfs-overlay/usr/local/bin/nym-apt",
    "rootfs-overlay/usr/local/bin/nym-auto",
    "rootfs-overlay/usr/local/bin/nym-update",
    "rootfs-overlay/opt/nymrt/automation/README.md",
    "rootfs-overlay/opt/nymrt/automation/01-engagement-init.sh",
    "rootfs-overlay/opt/nymrt/automation/02-fast-portscan.sh",
    "rootfs-overlay/opt/nymrt/automation/03-subdomain-enum.sh",
    "rootfs-overlay/opt/nymrt/automation/04-web-recon.sh",
    "rootfs-overlay/opt/nymrt/automation/05-vuln-triage.sh",
    "rootfs-overlay/opt/nymrt/automation/06-ad-enum.sh",
    "rootfs-overlay/opt/nymrt/automation/11-binary-triage.sh",
    "rootfs-overlay/opt/nymrt/automation/12-report-builder.sh",
    "vmware/NYMrt.vmx.tmpl",
    "windows/reassemble.ps1",
    "windows/launch-nymrt.ps1",
    ".github/workflows/build-nymrt.yml",
]

LF_SUFFIXES = {
    ".sh", ".list", ".config", ".conf", ".rasi", ".ini",
    ".json", ".yml", ".yaml", ".env", ".tmpl", ".xml", ".svg",
    ".rs", ".toml", ".cfg", ".css", ".js", ".html", ".c",
    ".desktop", ".directory", ".menu",
}

LF_NAMES = {
    ".zshrc", ".tmux.conf", ".Xresources", ".gdbinit",
    "config", "terminalrc", "zramswap", "earlyoom", "nymrt",
}

REQUIRED_KERNEL_OPTIONS = [
    "CONFIG_PREEMPT=y",
    "CONFIG_HZ_1000=y",
    "CONFIG_VMXNET3=y",
    "CONFIG_VMWARE_PVSCSI=y",
    "CONFIG_DRM_VMWGFX=y",
    "CONFIG_VMWARE_BALLOON=y",
    "CONFIG_VMWARE_VMCI=y",
    "CONFIG_TCP_CONG_BBR=y",
    "CONFIG_ZRAM=y",
    "CONFIG_KERNEL_ZSTD=y",
    "CONFIG_SQUASHFS_ZSTD=y",
    "CONFIG_EXT4_FS=y",
    "CONFIG_MAC80211=m",
    "CONFIG_TUN=m",
    "CONFIG_WIREGUARD=m",
    "CONFIG_NF_TABLES=m",
    "CONFIG_BPF_SYSCALL=y",
    "# CONFIG_DEBUG_INFO is not set",
    "# CONFIG_WERROR is not set",
]

REQUIRED_VMX_SUBSTRINGS = [
    'memsize = "__VM_RAM_MB__"',
    'numvcpus = "__VM_VCPUS__"',
    'scsi0.virtualDev = "pvscsi"',
    'ethernet0.virtualDev = "vmxnet3"',
    'MemTrimRate = "0"',
    'floppy0.present = "FALSE"',
    'isolation.tools.copy.disable = "FALSE"',
    'isolation.tools.paste.disable = "FALSE"',
]


def is_lf_file(path: Path) -> bool:
    if path.suffix in LF_SUFFIXES:
        return True
    if path.name in LF_NAMES or path.name.startswith("nym-"):
        return True
    return False


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate NYMrt OS repository")
    parser.add_argument("--fix-crlf", action="store_true", help="Convert CRLF -> LF on Linux files")
    args = parser.parse_args()

    errors: list[str] = []
    fixed_lf = 0

    for rel in REQUIRED_FILES:
        if not (REPO_ROOT / rel).is_file():
            errors.append(f"Missing required file: {rel}")

    for p in REPO_ROOT.rglob("*"):
        if not p.is_file() or ".git" in p.parts:
            continue
        if not is_lf_file(p):
            continue
        data = p.read_bytes()
        if b"\r\n" in data:
            rel = p.relative_to(REPO_ROOT)
            if args.fix_crlf:
                p.write_bytes(data.replace(b"\r\n", b"\n"))
                fixed_lf += 1
            else:
                errors.append(f"CRLF detected in Linux file (run with --fix-crlf): {rel}")

    for p in REPO_ROOT.rglob("*.json"):
        if ".git" in p.parts:
            continue
        try:
            json.loads(p.read_text(encoding="utf-8"))
        except Exception as exc:
            errors.append(f"Invalid JSON in {p.relative_to(REPO_ROOT)}: {exc}")

    shell_files = list(REPO_ROOT.rglob("*.sh")) + list((REPO_ROOT / "rootfs-overlay/usr/local/bin").glob("nym-*"))
    for p in shell_files:
        if not p.is_file() or ".git" in p.parts:
            continue
        text = p.read_text(encoding="utf-8")
        lines = text.splitlines()
        rel = p.relative_to(REPO_ROOT)
        if not lines or not lines[0].startswith("#!/usr/bin/env bash"):
            errors.append(f"Missing '#!/usr/bin/env bash' shebang: {rel}")
        if "set -euo pipefail" not in text:
            errors.append(f"Missing 'set -euo pipefail': {rel}")

    kcfg = REPO_ROOT / "kernel/nymrt-vmware.config"
    if kcfg.is_file():
        ktext = kcfg.read_text(encoding="utf-8")
        for req in REQUIRED_KERNEL_OPTIONS:
            if req not in ktext:
                errors.append(f"Missing required kernel config option: {req}")

    benv = REPO_ROOT / "config/build.env"
    if benv.is_file():
        bt = benv.read_text(encoding="utf-8")
        for expected in ['OS_NAME="NYMrt"', 'OS_VERSION="2.0.0"', 'VM_RAM_MB="5120"', 'VM_VCPUS="2"']:
            if expected not in bt:
                errors.append(f"config/build.env missing {expected}")

    vmx = REPO_ROOT / "vmware/NYMrt.vmx.tmpl"
    if vmx.is_file():
        vtext = vmx.read_text(encoding="utf-8")
        for sub in REQUIRED_VMX_SUBSTRINGS:
            if sub not in vtext:
                errors.append(f"vmware/NYMrt.vmx.tmpl missing: {sub}")

    # Verify Debian APT manifests (01..07) do not include Kali-only packages
    forbidden_debian_apt = {"metasploit-framework", "evil-winrm", "objdump", "burpsuite", "ghidra"}
    for plist in (REPO_ROOT / "packages").glob("0[1-7]-*.list"):
        for line in plist.read_text(encoding="utf-8").splitlines():
            pkg = line.split("#", 1)[0].strip()
            if pkg in forbidden_debian_apt:
                errors.append(f"Non-Debian-APT package '{pkg}' in {plist.relative_to(REPO_ROOT)}")

    wf = REPO_ROOT / ".github/workflows/build-nymrt.yml"
    if wf.is_file():
        wtext = wf.read_text(encoding="utf-8")
        if "\t" in wtext:
            errors.append("Tab character found in .github/workflows/build-nymrt.yml")
        for key in ("name:", "on:", "jobs:", "build-kernel:", "build-browser:", "build-os:"):
            if key not in wtext:
                errors.append(f"Workflow missing required section '{key}'")

    iso_script = REPO_ROOT / "scripts/07-build-iso.sh"
    if iso_script.is_file():
        iso_txt = iso_script.read_text(encoding="utf-8")
        for marker in ("01-base.squashfs", "02-usr-share.squashfs", "03-redteam-opt.squashfs", "filesystem.module"):
            if marker not in iso_txt:
                errors.append(f"scripts/07-build-iso.sh missing '{marker}' 3-layer squashfs entry")

    eng_file = REPO_ROOT / "browser/data/engines.json"
    if eng_file.is_file():
        data = json.loads(eng_file.read_text(encoding="utf-8"))
        engines = data.get("engines", [])
        if len(engines) < 45:
            errors.append(f"engines.json expected >= 45 engines, found {len(engines)}")
        for eng in engines:
            if "{q}" not in eng.get("url", ""):
                errors.append(f"engines.json entry '{eng.get('id')}' missing '{{q}}' placeholder")

    if fixed_lf:
        print(f"[INFO] Converted CRLF -> LF in {fixed_lf} file(s).")
    if errors:
        for e in errors:
            print(f"[ERR ] {e}")
        print(f"\nValidation FAILED with {len(errors)} error(s).")
        return 1

    print(f"[ OK ] Validation passed: {len(REQUIRED_FILES)} required files checked, 0 errors.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
