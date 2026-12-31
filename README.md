# NYMSec OS

A lightweight, high-speed, custom Linux distribution built specifically for penetration testing inside **VMware Workstation / Player** (**5 GB RAM / 2 vCPUs**).

NYMSec replaces Kali Linux's heavy defaults with a **Debian Minimal (`trixie`)** base, a **custom VMware-tuned Linux 6.12 LTS kernel**, **i3wm** on X11, **zram** compressed swap, and an **eye-comfortable Catppuccin Mocha** dark theme — while still shipping the full offline pentesting suite across every domain with **zero background daemons autostarting at boot**.

---

## Why NYMSec Is Faster Than Kali on a 5 GB / 2 vCPU VM

- **Custom VMware Kernel (`kernel/nymsec-vmware.config`)**: `CONFIG_PREEMPT=y`, `CONFIG_HZ_1000=y`, `TCP_CONG_BBR`, built-in `vmxnet3`, `pvscsi`, `vmwgfx`, `vmware_balloon`, `vmci`, `zram` (`lz4`), `zstd`, and bare-metal GPU/debug bloat stripped. Wireless USB injection, serial, Bluetooth, and `nftables`/`WireGuard` stay compiled as on-demand modules (`=m`).
- **Low Idle Footprint**: i3wm + i3blocks + Rofi + pure-X11 `xfce4-terminal` (zero OpenGL/compositor lag), GTK animations disabled, and heavy services (`postgresql`, `tor`, `ssh`, `bluetooth`, `cups`, `avahi-daemon`, `ModemManager`) masked at boot.
- **Full Offline Tooling**: Network/Recon, Web, Active Directory, Exploitation/Cracking, Wireless/Hardware, and Reverse Engineering/Pwn (including Metasploit Framework, Burp Suite Community pinned to `-Xmx1536m`, Ghidra pinned to `-Xmx2G`, GEF, Exploit-DB, Responder, PEASS-ng, Ligolo-ng, Chisel, SecLists, and `rockyou.txt`).
- **Zero Windows Installs Required**: Build cleanly in **GitHub Actions** (or inside a Debian VMware builder VM sharing this folder). Nothing is ever installed on your Windows host.

---

## Default Credentials & VM Specs

| Setting | Value |
| --- | --- |
| Default User | `nymsec` (passwordless `sudo`) |
| Default Password | `nymsec` |
| Hostname | `nymsec` |
| VMware Profile | `5120 MB` RAM, `2` vCPUs, `pvscsi`, `vmxnet3`, `EFI` |
| Theme | Catppuccin Mocha (`#1e1e2e` base, `#cdd6f4` text, low eye strain) |

---

## Keybindings (`Mod` = Super / Windows Key)

| Keybind | Action |
| --- | --- |
| `Mod + Return` | Open `xfce4-terminal` |
| `Mod + d` | Rofi application launcher |
| `Mod + p` | `nym-menu` interactive pentest hub |
| `Mod + b` | Firefox ESR (telemetry off, Burp cert & pentest bookmarks) |
| `Mod + e` | Thunar file manager |
| `Mod + 1..6` | Workspaces: `TERM`, `WEB`, `PROXY`, `EXPLOIT`, `RE`, `NOTES` |
| `Mod + Shift + /` | Open cheat sheet |
| `Mod + Shift + x` | Lock screen (`i3lock`) |
| `Print` | Save screenshot to `~/Pictures/screenshots/` |

## NYMSec CLI Helpers

- `nym-svc status | start <msf-db|ssh|tor|bluetooth|http|smb> | stop <service>`
- `nym-opsec mac <iface> | vpn <cfg> [--killswitch] | killswitch off | tor-route on|off | status`
- `nym-target set <ip> | get | clear` (updates shell prompt & `i3blocks` bar instantly)
- `nym-tools [list | search <term> | doctor]`
- `nym-menu` (Rofi launcher for GUIs, services, and OpSec)
- `nym-cheatsheet` (quick terminal reference)
- `nym-install` (install the Live ISO to a VMware virtual disk)

---

## Building NYMSec (Zero Installs on Windows)

### Option A: GitHub Actions Cloud Build (Recommended)
1. Push this repository to GitHub.
2. Open **Actions → Build NYMSec OS → Run workflow**.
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
   tar -xf NYMSec-vmware.tar.zst
   ```
   Then open `NYMSec.vmx` in VMware Workstation/Player (or extract `NYMSec-iso.tar.zst` to boot `NYMSec.iso`).

### Option B: Build Inside a Debian VMware Builder VM
Share this project folder into a Debian VMware VM and run:
```bash
sudo ./build.sh --profile full --kernel custom --target all
```
Outputs are written to `output/vmware/` (`NYMSec.vmdk`, `NYMSec.vmx`, `SHA256SUMS`) and `output/iso/` (`NYMSec.iso`, `SHA256SUMS`).

---

## Local Static Validation (Windows)

Run the zero-dependency validator using standard Python 3:
```powershell
python scripts/validate-repo.py --fix-crlf
```
