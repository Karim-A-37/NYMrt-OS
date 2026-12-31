#!/usr/bin/env bash
# Stage 04: Install any offline tools NOT already installed via Kali/Debian APT
# (rustscan, caido-cli, GEF, plus fallbacks for MSF, Burp, Ghidra, SecLists, Go/pipx tools)

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

load_build_env "${REPO_ROOT}"
require_root
install_cleanup_trap

PROFILE="${1:-${DEFAULT_PROFILE}}"
ROOTFS="${REPO_ROOT}/build/rootfs"

[[ -d "${ROOTFS}" ]] || die "Rootfs not found; run Stage 01 first."

mount_chroot "${ROOTFS}"
register_chroot_cleanup "${ROOTFS}"
install_policy_rcd "${ROOTFS}"

log_step "Stage 04: Installing supplemental & fallback Red Team tools (profile=${PROFILE})"

if [[ "${PROFILE}" == "minimal" ]]; then
  remove_policy_rcd "${ROOTFS}"
  log_ok "Stage 04 complete (minimal profile)"
  exit 0
fi

run_in_chroot "${ROOTFS}" bash -c '
  set -uo pipefail
  export GOPATH=/tmp/gopath GOBIN=/usr/local/bin GOCACHE=/tmp/gocache
  export PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin
  mkdir -p "$GOPATH" "$GOBIN" "$PIPX_HOME" /opt/nymrt/ligolo-ng /opt/nymrt/peass /usr/share/wordlists

  # 1. Fallback Go tools only if missing from Kali APT
  install_go_if_missing() {
    local bin="$1" pkg="$2"
    if ! command -v "$bin" >/dev/null 2>&1; then
      go install "$pkg" || echo "[WARN] go install failed: $pkg"
    fi
  }
  install_go_if_missing ffuf       "github.com/ffuf/ffuf/v2@latest"
  install_go_if_missing nuclei     "github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest"
  install_go_if_missing subfinder  "github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest"
  install_go_if_missing gobuster   "github.com/OJ/gobuster/v3@latest"
  install_go_if_missing kerbrute   "github.com/ropnop/kerbrute@latest"
  install_go_if_missing chisel     "github.com/jpillora/chisel@latest"
  install_go_if_missing dalfox     "github.com/hahwul/dalfox/v2@latest"
  if ! command -v ligolo-proxy >/dev/null 2>&1; then
    go install github.com/nicocha30/ligolo-ng/cmd/proxy@latest || true
    go install github.com/nicocha30/ligolo-ng/cmd/agent@latest || true
    [[ -x /usr/local/bin/proxy ]] && mv -f /usr/local/bin/proxy /usr/local/bin/ligolo-proxy
    [[ -x /usr/local/bin/agent ]] && mv -f /usr/local/bin/agent /opt/nymrt/ligolo-ng/agent-linux
  fi
  rm -rf "$GOPATH" "$GOCACHE"

  # 2. Fallback pipx & Ruby tools
  command -v nxc >/dev/null 2>&1 || pipx install --force "git+https://github.com/Pennyw0rth/NetExec" || true
  command -v evil-winrm >/dev/null 2>&1 || gem install --no-document evil-winrm || true

  # 3. Fallback Exploit-DB / SecLists / rockyou / PEASS-ng
  if ! command -v searchsploit >/dev/null 2>&1 && [[ ! -d /opt/exploitdb ]]; then
    git clone --depth 1 https://gitlab.com/exploit-database/exploitdb.git /opt/exploitdb || true
    [[ -f /opt/exploitdb/searchsploit ]] && ln -sf /opt/exploitdb/searchsploit /usr/local/bin/searchsploit
  fi
  if [[ ! -f /opt/nymrt/peass/linpeas.sh ]]; then
    curl -fsSL -o /opt/nymrt/peass/linpeas.sh https://github.com/peass-ng/PEASS-ng/releases/latest/download/linpeas.sh || true
    chmod 0755 /opt/nymrt/peass/linpeas.sh 2>/dev/null || true
  fi
  if [[ ! -f /opt/nymrt/peass/winPEASx64.exe ]]; then
    curl -fsSL -o /opt/nymrt/peass/winPEASx64.exe https://github.com/peass-ng/PEASS-ng/releases/latest/download/winPEASx64.exe || true
  fi
  if [[ ! -d /usr/share/wordlists/seclists && ! -d /usr/share/seclists ]]; then
    git clone --depth 1 https://github.com/danielmiessler/SecLists.git /usr/share/wordlists/seclists || true
  fi
  if [[ ! -f /usr/share/wordlists/rockyou.txt && -f /usr/share/wordlists/rockyou.txt.gz ]]; then
    gunzip -k /usr/share/wordlists/rockyou.txt.gz || true
  fi
  if [[ ! -f /usr/share/wordlists/rockyou.txt ]]; then
    curl -fsSL -o /usr/share/wordlists/rockyou.txt https://github.com/brannondorsey/naive-hashcat/releases/download/data/rockyou.txt || true
  fi

  # 4. Fallback Metasploit / Burp / Ghidra if not installed via Kali APT
  if ! command -v msfconsole >/dev/null 2>&1; then
    if curl -fsSL -o /tmp/msfinstall https://raw.githubusercontent.com/rapid7/metasploit-omnibus/master/config/templates/metasploit-framework-wrappers/msfupdate.erb; then
      chmod 755 /tmp/msfinstall && /tmp/msfinstall || true
    fi
  fi
  if ! command -v burpsuite >/dev/null 2>&1; then
    mkdir -p /opt/burpsuite
    if curl -fsSL -o /opt/burpsuite/burpsuite_community.jar "https://portswigger-cdn.net/burp/releases/download?product=community&type=Jar"; then
      cat > /usr/local/bin/burpsuite <<'\''WRAP'\''
#!/usr/bin/env bash
exec java -Xmx1536m -XX:+UseG1GC -jar /opt/burpsuite/burpsuite_community.jar "$@"
WRAP
      chmod 0755 /usr/local/bin/burpsuite
    fi
  fi
  if ! command -v ghidra >/dev/null 2>&1; then
    GH_URL="$(curl -fsSL https://api.github.com/repos/NationalSecurityAgency/ghidra/releases/latest | grep -oE "https://[^\"]+ghidra_[^\"]+_PUBLIC_[^\"]+\.zip" | head -n1 || true)"
    if [[ -n "$GH_URL" ]] && curl -fsSL -o /tmp/ghidra.zip "$GH_URL"; then
      rm -rf /opt/ghidra && mkdir -p /opt/ghidra && unzip -q /tmp/ghidra.zip -d /opt/ghidra
      GH_DIR="$(find /opt/ghidra -maxdepth 1 -mindepth 1 -type d | head -n1)"
      if [[ -n "$GH_DIR" ]]; then
        ln -sfn "$GH_DIR" /opt/ghidra/current
        cat > /usr/local/bin/ghidra <<'\''WRAP'\''
#!/usr/bin/env bash
export _JAVA_OPTIONS="-Xmx2G"
exec /opt/ghidra/current/ghidraRun "$@"
WRAP
        chmod 0755 /usr/local/bin/ghidra
      fi
    fi
  fi

  # 5. Always install GEF + Rust Red Team binaries (feroxbuster, rustscan, caido-cli)
  mkdir -p /opt/gef
  curl -fsSL -o /opt/gef/gef.py https://gef.blah.cat/py || true

  if ! command -v feroxbuster >/dev/null 2>&1; then
    FEROX_URL="$(curl -fsSL https://api.github.com/repos/epi052/feroxbuster/releases/latest | grep -oE "https://[^\"]+x86_64-linux-feroxbuster\.zip" | head -n1 || true)"
    if [[ -n "$FEROX_URL" ]] && curl -fsSL -o /tmp/ferox.zip "$FEROX_URL"; then
      unzip -qo /tmp/ferox.zip -d /tmp/ferox && install -m 0755 /tmp/ferox/feroxbuster /usr/local/bin/feroxbuster || true
    fi
  fi

  if ! command -v rustscan >/dev/null 2>&1; then
    RSCAN_URL="$(curl -fsSL https://api.github.com/repos/bee-san/RustScan/releases/latest | grep -oE "https://[^\"]+x86_64-linux-rustscan\.(zip|tar\.gz)" | head -n1 || true)"
    if [[ -n "$RSCAN_URL" ]] && curl -fsSL -o /tmp/rscan.pkg "$RSCAN_URL"; then
      mkdir -p /tmp/rscan
      if [[ "$RSCAN_URL" == *.zip ]]; then unzip -qo /tmp/rscan.pkg -d /tmp/rscan || true; else tar -xf /tmp/rscan.pkg -C /tmp/rscan || true; fi
      RSCAN_BIN="$(find /tmp/rscan -type f -name rustscan | head -n1 || true)"
      [[ -n "$RSCAN_BIN" ]] && install -m 0755 "$RSCAN_BIN" /usr/local/bin/rustscan || true
    fi
  fi

  if ! command -v caido-cli >/dev/null 2>&1; then
    CAIDO_URL="$(curl -fsSL https://caido.download/releases/latest | grep -oE "https://[^\"]+caido-cli-[^\"]+linux-x86_64\.tar\.gz" | head -n1 || true)"
    if [[ -n "$CAIDO_URL" ]] && curl -fsSL -o /tmp/caido.tar.gz "$CAIDO_URL"; then
      mkdir -p /tmp/caido && tar -xf /tmp/caido.tar.gz -C /tmp/caido || true
      CAIDO_BIN="$(find /tmp/caido -type f -name caido-cli | head -n1 || true)"
      [[ -n "$CAIDO_BIN" ]] && install -m 0755 "$CAIDO_BIN" /usr/local/bin/caido-cli || true
    fi
  fi

  rm -rf /root/.cache /tmp/*
'

remove_policy_rcd "${ROOTFS}"
log_ok "Stage 04 complete"
