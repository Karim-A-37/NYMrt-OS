# NYMrt OS — Automation Suite (`/opt/nymrt/automation` / `~/automation`)

Ready-to-use, modular Bash workflow scripts built for NYMrt OS.
Every script supports `-h` / `--help` and saves organized output under `~/engagements/<target>/`.

> **Quick Launcher:** Run `nym-auto` (or press `Alt + a`, or double-click **Automation Suite** on the Desktop) to browse and run any script interactively!

---

## Script Reference

| Script | Purpose | Usage |
| --- | --- | --- |
| `01-engagement-init.sh` | Scaffolds `~/engagements/<name>/` (`recon`, `web`, `ad`, `loot`, `reports`, `notes.md`) and syncs `nym-target`. | `~/automation/01-engagement-init.sh <target> [name]` |
| `02-fast-portscan.sh` | Fast port discovery (`rustscan` / `nmap`) with structured `-oA` output. | `~/automation/02-fast-portscan.sh <target>` |
| `03-subdomain-enum.sh` | Passive subdomain lookup (`subfinder`, `crt.sh`) + live HTTP check (`httpx`). | `~/automation/03-subdomain-enum.sh <domain>` |
| `04-web-recon.sh` | Web tech/WAF/TLS checks (`whatweb`, `wafw00f`, `sslscan`) + content discovery (`feroxbuster`/`ffuf`). | `~/automation/04-web-recon.sh <url> [wordlist]` |
| `05-vuln-triage.sh` | Runs `nuclei`, `nikto`, and `searchsploit --nmap` against an authorized target. | `~/automation/05-vuln-triage.sh <target> [nmap.xml]` |
| `06-ad-enum.sh` | Authorized AD/SMB/LDAP audit via `nxc`, `smbmap`, `enum4linux-ng`, and optional BloodHound. | `~/automation/06-ad-enum.sh <dc-ip> [domain] [user] [pass]` |
| `11-binary-triage.sh` | Non-destructive binary triage (`file`, `sha256sum`, `checksec`, `readelf`, `binwalk`). | `~/automation/11-binary-triage.sh <binary>` |
| `12-report-builder.sh` | Compiles engagement notes and artifact inventory into `reports/report.md`. | `~/automation/12-report-builder.sh <engagement-name>` |
