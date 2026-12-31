# NYMrt OS — Lean, high-speed Zsh configuration (no heavy Oh-My-Zsh)

HISTFILE=~/.zsh_history
HISTSIZE=50000
SAVEHIST=50000
setopt APPEND_HISTORY SHARE_HISTORY HIST_IGNORE_DUPS HIST_IGNORE_SPACE AUTO_CD INTERACTIVE_COMMENTS PROMPT_SUBST

autoload -Uz compinit && compinit -C -d ~/.zcompdump
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'

# Keybindings (Emacs-style + history prefix search)
bindkey -e
bindkey '^[[A' history-search-backward
bindkey '^[[B' history-search-forward
bindkey '^[[H' beginning-of-line
bindkey '^[[F' end-of-line
bindkey '^[[3~' delete-char

# Load lightweight Debian Zsh plugins
[[ -r /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]] && source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
[[ -r /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] && source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

# Dynamic badges for tun0 VPN and active $TARGET
_nym_vpn_badge() {
  local ip
  for iface in tun0 tun1 wg0; do
    ip="$(ip -4 -o addr show dev "$iface" 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1)"
    if [[ -n "$ip" ]]; then
      printf " %%F{114}[%s:%s]%%f" "$iface" "$ip"
      return
    fi
  done
}

_nym_target_badge() {
  if [[ -s ~/.nymrt_target ]]; then
    printf " %%F{221}[TGT:%s]%%f" "$(< ~/.nymrt_target)"
  fi
}

_nym_git_branch() {
  local br
  br="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)" || return
  [[ -n "$br" ]] && printf " %%F{183}(%s)%%f" "$br"
}

PROMPT='%F{117}nymrt%f%F{245}@%f%F{116}%m%f %F{252}%~%f$(_nym_git_branch)$(_nym_vpn_badge)$(_nym_target_badge)
%F{117}❯%f '

# Export active target into shell environment
[[ -s ~/.nymrt_target ]] && export TARGET="$(< ~/.nymrt_target)"

# Pentest aliases
alias ll='ls -lah --color=auto'
alias grep='grep --color=auto'
alias myip='ip -4 -brief addr show'
alias ports='ss -tulpn'
alias serve='python3 -m http.server 8000'
alias smbserve='impacket-smbserver share . -smb2support'
alias burp='burpsuite >/dev/null 2>&1 &'
alias browser='nym-browser >/dev/null 2>&1 &'
alias caido='caido-cli --listen 127.0.0.1:8080'
command -v batcat >/dev/null 2>&1 && alias cat='batcat --paging=never'
command -v eza >/dev/null 2>&1 && alias ls='eza --group-directories-first'
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init zsh)"
alias ghidra='/usr/local/bin/ghidra >/dev/null 2>&1 &'
alias msf='msfconsole -q'
alias target='nym-target'
alias svc='nym-svc'
alias opsec='nym-opsec'

# Helper: extract open TCP ports from an nmap greppable file (-oG)
extract-ports() {
  [[ -f "$1" ]] || { echo "Usage: extract-ports <nmap.gnmap>"; return 1; }
  local p
  p="$(grep -oP '\d{1,5}/open' "$1" | cut -d/ -f1 | sort -nu | paste -sd, -)"
  echo "$p"
  command -v xclip >/dev/null 2>&1 && printf '%s' "$p" | xclip -selection clipboard
}

# Helper: scaffold a clean engagement directory
mkeng() {
  local name="${1:?Usage: mkeng <engagement-name>}"
  local dir="${HOME}/engagements/${name}"
  mkdir -p "${dir}"/{recon,web,loot,exploits,notes,logs}
  cd "${dir}" || return
  echo "Created engagement workspace: ${dir}"
}

export PATH="${HOME}/.local/bin:/usr/local/bin:${PATH}"
