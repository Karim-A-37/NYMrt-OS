# NYMrt OS

A lightweight, high-speed, custom Linux distribution built specifically for penetration testing inside **VMware Workstation / Player** (**5 GB RAM / 2 vCPUs**).

NYMrt replaces Kali Linux's heavy defaults with a **Debian Minimal (`trixie`)** base, a **custom VMware-tuned Linux 6.12 LTS kernel**, **i3wm** on X11, **zram** compressed swap, and an **eye-comfortable Catppuccin Mocha** dark theme — while still shipping the full offline pentesting suite across every domain with **zero background daemons autostarting at boot**.

---

## Why NYMrt Is Faster Than Kali on a 5 GB / 2 vCPU VM

- **Custom VMware Kernel (`kernel/nymrt-vmware.config`)**: `CONFIG_PREEMPT=y`, `CONFIG_HZ_1000=y`, `TCP_CONG_BBR`, built-in `vmxnet3`, `pvscsi`, `vmwgfx`, `vmware_balloon`, `vmci`, `zram` (`lz4`), `zstd`, and bare-metal GPU/debug bloat stripped. Wireless USB injection, serial, Bluetooth, and `nftables`/`WireGuard` stay compiled as on-demand modules (`=m`).
- **Low Idle Footprint & Anti-Crash Protection**: i3wm + compiled Rust **`nym-status`** bar + Rofi + pure-X11 `xfce4-terminal` (zero OpenGL/compositor lag), GTK animations disabled, **`earlyoom`** protecting desktop/shell processes from OOM freezes, fast 10s `systemd` timeouts, and heavy services masked at boot.
- **Rust Red Team & Shell Suite**: Compiled zero-dependency Rust **`nym-browser`**, **`nym-status`**, **`nym-tools`**, and **`nym-target`**, plus **`rustscan`**, **`feroxbuster`**, **`caido-cli`**, **`rg`**, **`fd`**, **`bat`**, **`eza`**, and **`zoxide`**.
- **Full Offline Tooling**: Network/Recon, Web, Active Directory, Exploitation/Cracking, Wireless/Hardware, and Reverse Engineering/Pwn (including Metasploit Framework, Burp Suite Community pinned to `-Xmx1536m`, Ghidra pinned to `-Xmx2G`, GEF, Exploit-DB, Responder, PEASS-ng, Ligolo-ng, Chisel, SecLists, and `rockyou.txt`).
- **Zero Windows Installs Required**: Build cleanly in **GitHub Actions** (or inside a Debian VMware builder VM sharing this folder). Nothing is ever installed on your Windows host.

---

## Default Credentials & VM Specs

| Setting | Value |
| --- | --- |
| Default User | `nymrt` (passwordless `sudo`) |
| Default Password | `nymrt` |
| Hostname | `nymrt` |
| VMware Profile | `5120 MB` RAM, `2` vCPUs, `pvscsi`, `vmxnet3`, `EFI` |
| Theme | Catppuccin Mocha (`#1e1e2e` base, `#cdd6f4` text, low eye strain) |

---

## Keybindings (`Mod` = Super / Windows Key)

| Keybind | Action |
| --- | --- |
| `Mod + Return` | Open `xfce4-terminal` |
| `Mod + d` | Rofi application launcher |
| `Mod + p` | `nym-menu` interactive pentest hub |
| `Mod + b` | Launch **NYMrt Browser** (`nym-browser`, Rust core + hardened Firefox ESR) |
| `Mod + e` | Thunar file manager |
| `Mod + 1..6` | Workspaces: `TERM`, `WEB`, `PROXY`, `EXPLOIT`, `RE`, `NOTES` |
| `Mod + Shift + /` | Open cheat sheet |
| `Mod + Shift + x` | Lock screen (`i3lock`) |
| `Print` | Save screenshot to `~/Pictures/screenshots/` |

## NYMrt CLI Helpers

- `nym-svc status | start <msf-db|ssh|tor|bluetooth|http|smb> | stop <service>`
- `nym-opsec mac <iface> | vpn <cfg> [--killswitch] | killswitch off | tor-route on|off | status`
- `nym-target set <ip> | get | clear` (updates shell prompt & `i3blocks` bar instantly)
- `nym-tools [list | search <term> | doctor]`
- `nym-menu` (Rofi launcher for GUIs, services, and OpSec)
- `nym-cheatsheet` (quick terminal reference)
- `nym-install` (install the Live ISO to a VMware virtual disk)

## NYMrt Browser (`nym-browser`)

A dedicated Red Team browser powered by a zero-dependency compiled **Rust** native backend (`browser/rust-core/`) and a hardened, RAM-tuned **Firefox ESR** shell (`browser/firefox-config/` + `browser/extension/`):

- **Smart Proxy & Pivot Switcher**: Auto-detects live `:8080` (Burp/Caido) or toggles Direct / Tor SOCKS5 `:9050` / Custom proxy with automatic NSS CA trust import.
- **Multi-Role Containers**: 1-click isolated `Admin`, `User-A`, `User-B`, and `Unauth` tabs for side-by-side IDOR/BOLA testing.
- **Rust Passive Recon & Audit Sidebar**: Extracts API endpoints, embedded URLs, JWTs, and token leaks; audits CSP/CORS/HSTS/Cookie flags; decodes JWTs offline; copies requests as `curl`/`ffuf`; exports straight to `~/engagements/browser/urls.txt`.
- **Scope Guard & Burn Session**: Syncs with `nym-target`, blocks out-of-scope main-frame requests when locked, and wipes session state + rotates User-Agent in one click.
- **52 Integrated Search Engines**: Built-in Omni-Search new tab (`@shodan`, `@censys`, `@fofa`, `@naver`, `@baidu`, `@yandex`, `@yaani`, `@seznam`, `@coccoc`, etc.), `$TARGET` Dork Builder, and Multi-Engine Fan-Out (DuckDuckGo default).

---

## Building NYMrt (Zero Installs on Windows)

### Option A: GitHub Actions Cloud Build (Recommended)
1. Push this repository to GitHub.
2. Open **Actions → Build NYMrt OS → Run workflow**.
3. Choose:
   - `profile`: `full` (offline suite) or `minimal` (fast smoke test)
   - `kernel`: `custom` (VMware-tuned 6.12 LTS, cached) or `prebuilt` (XanMod fast build)
   - `target`: `all` (both VMDK+VMX and ISO), `vmdk`, or `iso`
4. Download the release files from **Releases**. If split into `.part00`, `.part01`, ..., reassemble and verify on Windows with pure PowerShell:
   ```powershell
   .\windows\reassemble.ps1 -Directory "C:\path\to\downloads"
   ```
5. Extract using built-in Windows `tar` (no extra tools needed):
   ```powershell
   tar -xf NYMrt-vmware.tar.zst
   ```
   Then open `NYMrt.vmx` in VMware Workstation/Player (or extract `NYMrt-iso.tar.zst` to boot `NYMrt.iso`).

### Option B: Build Inside a Debian VMware Builder VM
Share this project folder into a Debian VMware VM and run:
```bash
sudo ./build.sh --profile full --kernel custom --target all
```
Outputs are written to `output/vmware/` (`NYMrt.vmdk`, `NYMrt.vmx`, `SHA256SUMS`) and `output/iso/` (`NYMrt.iso`, `SHA256SUMS`).

---

## Local Static Validation (Windows)

Run the zero-dependency validator using standard Python 3:
```powershell
python scripts/validate-repo.py --fix-crlf
```
