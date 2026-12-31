# NYMrt OS v2.0

A fast, clickable, custom Linux Red Teaming distribution tuned specifically for **VMware Workstation / Player** (**5 GB RAM / 2 vCPUs**).

NYMrt v2.0 combines a **Debian Minimal (`trixie`)** base, a **custom VMware-tuned Linux 6.12 LTS kernel**, a **pinned `kali-rolling` APT repository** (full Red Team toolset with automatic dependency resolution), a **stripped clickable XFCE4 desktop** with modern pill-styled Rust status widgets, a **custom tactical login screen**, a **standalone native Rust + WebKit2GTK Red Team Browser**, and a ready-to-use **Automation Suite** — all with **zero background daemons autostarting at boot**.

---

## Highlights

- **Standalone Native Red Team Browser (`nym-browser`)**: 100% custom GTK3 + WebKit2GTK 4.1 shell backed by zero-dependency Rust (`nym-browser-core`). Zero Firefox chrome, ~150–220 MB RAM, built-in **Proxy Switcher** (`AUTO :8080`, `DIRECT`, `BURP`, `CAIDO`, `TOR`, `SOCKS`), isolated **Role Sessions** (`Admin`, `User-A`, `User-B`, `Unauth`), **Scope Lock**, **Burn Session**, built-in **Workbench Dock** (Recon & Secrets scanner, HTTP History → Copy as `curl`/`ffuf`/`sqlmap`, offline JWT/B64/URL/Hex Decoder, Cookies & DOM inspector), and **52 OSINT & world search engines** (excluding Israel) + Dork Builder & Fan-Out.
- **Clickable Stripped XFCE4 Desktop**: Zero compositor lag, custom dark tactical NYMrt wallpaper & LightDM login screen, **Kali-style categorized Start Menu** (`01 Info Gathering` → `08 Automation Suite`), Desktop shortcuts, and clickable **Rust `nym-status --pango`** pill widgets in the top bar (click `LAN` to copy IP, `TGT` to set target, `CPU/RAM` for `btop`).
- **Full Kali Toolset (`kali-rolling` Pinned at Priority 100)**: `packages/08-kali-redteam.list` + `sudo nym-apt install <pkg>` alongside Debian `trixie` (`900`), `rustscan`, `feroxbuster`, `caido-cli`, `bat`, `eza`, and `zoxide`.
- **Automation Suite (`/opt/nymrt/automation` / `~/automation`)**: Ready-to-use workflow scripts with `README.md` docs and interactive launcher `nym-auto` (`Alt + a`).
- **Anti-Crash & Live Updates**: `earlyoom` protects desktop/shell processes, fast 10s `systemd` timeouts, stripped VMware `.vmx` (`MemTrimRate=0`, `mainMem.useNamedFile=FALSE`, no legacy floppy/parallel/serial), `windows\launch-nymrt.ps1` 1-click launcher, and **`nym-update`** for fast in-place live updates.

---

## Default Credentials & VM Specs

| Setting | Value |
| --- | --- |
| User / Password / Hostname | `nymrt` / `nymrt` / `nymrt` (passwordless `sudo`) |
| Desktop | Clickable Stripped **XFCE4** (compositor off) + optional `i3wm` |
| VMware Profile | `5120 MB` RAM, `2` vCPUs, `pvscsi`, `vmxnet3`, `EFI`, `120 GB` sparse disk |

## Key Commands

- `nym-browser` (`Alt + b`) — Standalone native Red Team Browser
- `nym-auto` (`Alt + a`) — Launch automation scripts & docs (`~/automation/`)
- `nym-apt install <pkg> | search <kw>` — Install/search Kali rolling tools
- `nym-update` — Pull latest overlay, browser assets & automation scripts live from GitHub
- `nym-svc status | start <msf-db|ssh|tor|bluetooth|http|smb> | stop <service>`
- `nym-opsec mac <iface> | vpn <cfg> [--killswitch] | tor-route on|off | status`
- `nym-target set <ip> | get | clear` — Syncs shell prompt, top bar & browser Scope Lock
- `nym-tools [list | search <term> | doctor]` — Instant Rust tool inventory

## Windows Quick Start (Zero Installs)

1. Download `NYMrt-vmware.tar.zst*` + `SHA256SUMS` from **Releases**.
2. Reassemble if split:
   ```powershell
   .\windows\reassemble.ps1 -Directory "D:\NYMrt-VM"
   ```
3. Extract using built-in Windows `tar`:
   ```powershell
   tar -xf "D:\NYMrt-VM\NYMrt-vmware.tar.zst" -C "D:\NYMrt-VM"
   ```
4. Launch directly:
   ```powershell
   .\windows\launch-nymrt.ps1 -VmxPath "D:\NYMrt-VM\NYMrt.vmx"
   ```
