#!/usr/bin/env bash
# Stage 04: Install offline non-Debian pentesting tools (Go, Rust, pipx, Ruby, MSF, Burp, Ghidra, GEF, Wordlists)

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

log_step "Stage 04: Installing external pentesting tools (profile=${PROFILE})"

# Minimal mode: install fast core CLI binaries only
if [[ "${PROFILE}" == "minimal" ]]; then
  run_in_chroot "${ROOTFS}" bash -c '
    set -euo pipefail
    export GOPATH=/tmp/gopath GOBIN=/usr/local/bin GOCACHE=/tmp/gocache CGO_ENABLED=0
    mkdir -p "$GOPATH" "$GOBIN"
    go install github.com/ffuf/ffuf/v2@latest || true
    go install github.com/jpillora/chisel@latest || true
    rm -rf /tmp/gopath /tmp/gocache
  '
  remove_policy_rcd "${ROOTFS}"
  log_ok "Stage 04 complete (minimal profile)"
  exit 0
fi

# Full offline suite inside chroot
run_in_chroot "${ROOTFS}" env GHIDRA_VERSION="${GHIDRA_VERSION}" bash -c '
  set -uo pipefail
  export GOPATH=/tmp/gopath GOBIN=/usr/local/bin GOCACHE=/tmp/gocache
  export PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin
  mkdir -p "$GOPATH" "$GOBIN" "$PIPX_HOME" /opt/nymsec/ligolo-ng /opt/nymsec/peass /usr/share/wordlists

  echo "[1/7] Installing Go pentest tools..."
  GO_PKGS=(
    "github.com/ffuf/ffuf/v2@latest"
    "github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest"
    "github.com/projectdiscovery/httpx/cmd/httpx@latest"
    "github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest"
    "github.com/projectdiscovery/katana/cmd/katana@latest"
    "github.com/OJ/gobuster/v3@latest"
    "github.com/ropnop/kerbrute@latest"
    "github.com/jpillora/chisel@latest"
    "github.com/hahwul/dalfox/v2@latest"
    "github.com/tomnomnom/waybackurls@latest"
    "github.com/lc/gau/v2/cmd/gau@latest"
    "github.com/nicocha30/ligolo-ng/cmd/proxy@latest"
    "github.com/nicocha30/ligolo-ng/cmd/agent@latest"
  )
  for pkg in "${GO_PKGS[@]}"; do
    go install "$pkg" || echo "[WARN] go install failed: $pkg"
  done
  [[ -x /usr/local/bin/proxy ]] && mv -f /usr/local/bin/proxy /usr/local/bin/ligolo-proxy
  [[ -x /usr/local/bin/agent ]] && mv -f /usr/local/bin/agent /opt/nymsec/ligolo-ng/agent-linux
  command -v nuclei >/dev/null 2>&1 && nuclei -update-templates || true
  rm -rf "$GOPATH" "$GOCACHE"

  echo "[2/7] Installing pipx Python security tools..."
  PIPX_PKGS=(
    "git+https://github.com/Pennyw0rth/NetExec"
    "bloodhound"
    "certipy-ad"
    "coercer"
    "pwntools"
    "ropper"
  )
  for pkg in "${PIPX_PKGS[@]}"; do
    pipx install --force "$pkg" || echo "[WARN] pipx install failed: $pkg"
  done

  echo "[3/7] Installing evil-winrm (Ruby gem)..."
  gem install --no-document evil-winrm || echo "[WARN] evil-winrm install failed"

  echo "[4/7] Installing Metasploit Framework..."
  if curl -fsSL -o /tmp/msfinstall https://raw.githubusercontent.com/rapid7/metasploit-omnibus/master/config/templates/metasploit-framework-wrappers/msfupdate.erb; then
    chmod 755 /tmp/msfinstall
    /tmp/msfinstall || echo "[WARN] Metasploit installer returned non-zero"
    rm -f /tmp/msfinstall
  fi

  echo "[5/7] Installing Exploit-DB, Responder, PEASS-ng, SecLists & rockyou..."
  if [[ ! -d /opt/exploitdb ]]; then
    git clone --depth 1 https://gitlab.com/exploit-database/exploitdb.git /opt/exploitdb || true
    [[ -f /opt/exploitdb/searchsploit ]] && ln -sf /opt/exploitdb/searchsploit /usr/local/bin/searchsploit
  fi
  if [[ ! -d /opt/Responder ]]; then
    git clone --depth 1 https://github.com/lgandx/Responder.git /opt/Responder || true
    cat > /usr/local/bin/responder <<'\''WRAP'\''
#!/usr/bin/env bash
exec python3 /opt/Responder/Responder.py "$@"
WRAP
    chmod 0755 /usr/local/bin/responder
  fi
  curl -fsSL -o /opt/nymsec/peass/linpeas.sh https://github.com/peass-ng/PEASS-ng/releases/latest/download/linpeas.sh || true
  curl -fsSL -o /opt/nymsec/peass/winPEASx64.exe https://github.com/peass-ng/PEASS-ng/releases/latest/download/winPEASx64.exe || true
  chmod 0755 /opt/nymsec/peass/linpeas.sh 2>/dev/null || true

  if [[ ! -d /usr/share/wordlists/seclists ]]; then
    git clone --depth 1 https://github.com/danielmiessler/SecLists.git /usr/share/wordlists/seclists || true
  fi
  if [[ ! -f /usr/share/wordlists/rockyou.txt ]]; then
    curl -fsSL -o /usr/share/wordlists/rockyou.txt https://github.com/brannondorsey/naive-hashcat/releases/download/data/rockyou.txt || true
  fi

  echo "[6/7] Installing Burp Suite Community (-Xmx1536m) & Ghidra (-Xmx2G)..."
  mkdir -p /opt/burpsuite
  if curl -fsSL -o /opt/burpsuite/burpsuite_community.jar "https://portswigger-cdn.net/burp/releases/download?product=community&type=Jar"; then
    cat > /usr/local/bin/burpsuite <<'\''WRAP'\''
#!/usr/bin/env bash
exec java -Xmx1536m -XX:+UseG1GC -jar /opt/burpsuite/burpsuite_community.jar "$@"
WRAP
    chmod 0755 /usr/local/bin/burpsuite
  else
    echo "[WARN] Burp Suite Community JAR download failed"
  fi

  GHIDRA_ZIP="/tmp/ghidra.zip"
  GHIDRA_URL="$(curl -fsSL https://api.github.com/repos/NationalSecurityAgency/ghidra/releases/latest | grep -oE "https://[^\"]+ghidra_[^\"]+_PUBLIC_[^\"]+\.zip" | head -n1 || true)"
  if [[ -n "$GHIDRA_URL" ]] && curl -fsSL -o "$GHIDRA_ZIP" "$GHIDRA_URL"; then
    rm -rf /opt/ghidra && mkdir -p /opt/ghidra
    unzip -q "$GHIDRA_ZIP" -d /opt/ghidra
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
    rm -f "$GHIDRA_ZIP"
  else
    echo "[WARN] Ghidra download failed"
  fi

  echo "[7/7] Installing GEF for GDB & cleaning caches..."
  mkdir -p /opt/gef
  curl -fsSL -o /opt/gef/gef.py https://gef.blah.cat/py || echo "[WARN] GEF download failed"
  rm -rf /root/.cache /tmp/*
'

remove_policy_rcd "${ROOTFS}"
log_ok "Stage 04 complete (full offline suite)"
