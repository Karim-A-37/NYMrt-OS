use std::env;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::Path;
use std::process::Command;

const CATEGORIES: &[(&str, &[&str])] = &[
    (
        "RUST_CORE",
        &[
            "nym-browser",
            "nym-status",
            "nym-tools",
            "nym-target",
            "rustscan",
            "feroxbuster",
            "caido-cli",
            "rg",
            "fdfind",
            "batcat",
            "eza",
            "zoxide",
        ],
    ),
    (
        "RECON",
        &[
            "nmap",
            "masscan",
            "tcpdump",
            "tshark",
            "wireshark",
            "arp-scan",
            "netdiscover",
            "dnsrecon",
            "whois",
            "socat",
            "nc",
            "rlwrap",
        ],
    ),
    (
        "WEB",
        &[
            "ffuf",
            "nuclei",
            "httpx",
            "subfinder",
            "katana",
            "gobuster",
            "sqlmap",
            "nikto",
            "whatweb",
            "wafw00f",
            "mitmproxy",
            "dalfox",
            "burpsuite",
        ],
    ),
    (
        "AD",
        &[
            "impacket-smbclient",
            "nxc",
            "bloodhound-python",
            "certipy",
            "coercer",
            "evil-winrm",
            "kerbrute",
            "xfreerdp3",
            "smbclient",
            "ldapsearch",
        ],
    ),
    (
        "EXPLOIT",
        &[
            "msfconsole",
            "searchsploit",
            "john",
            "hashcat",
            "hydra",
            "medusa",
            "ncrack",
            "cewl",
            "crunch",
            "chisel",
            "ligolo-proxy",
        ],
    ),
    (
        "WIRELESS",
        &[
            "aircrack-ng",
            "wifite",
            "hcxdumptool",
            "hcxpcapngtool",
            "reaver",
            "iw",
            "macchanger",
        ],
    ),
    (
        "RE_PWN",
        &[
            "gdb",
            "gdb-multiarch",
            "radare2",
            "r2",
            "binwalk",
            "ghidra",
            "strace",
            "ltrace",
            "patchelf",
            "nasm",
            "foremost",
            "exiftool",
        ],
    ),
];

fn in_path(bin: &str) -> bool {
    let path_var = env::var("PATH").unwrap_or_else(|_| "/usr/local/bin:/usr/bin:/bin".to_string());
    for dir in path_var.split(':') {
        let candidate = Path::new(dir).join(bin);
        if let Ok(meta) = fs::metadata(&candidate) {
            if meta.is_file() && (meta.permissions().mode() & 0o111 != 0) {
                return true;
            }
        }
    }
    false
}

fn target_path() -> String {
    let home = env::var("HOME").unwrap_or_else(|_| "/tmp".to_string());
    format!("{}/.nymrt_target", home)
}

fn refresh_bar() {
    let _ = Command::new("pkill").args(["-RTMIN+10", "i3blocks"]).status();
}

fn run_target(args: &[String]) {
    let cmd = args.first().map(|s| s.as_str()).unwrap_or("get");
    let path = target_path();
    match cmd {
        "set" => {
            let Some(val) = args.get(1) else {
                eprintln!("Usage: nym-target set <ip-or-host>");
                std::process::exit(1);
            };
            if let Err(e) = fs::write(&path, format!("{}\n", val.trim())) {
                eprintln!("Failed to write {}: {}", path, e);
                std::process::exit(1);
            }
            refresh_bar();
            println!("Target set to: {}", val.trim());
        }
        "get" => {
            let val = fs::read_to_string(&path).unwrap_or_default();
            let t = val.trim();
            println!("{}", if t.is_empty() { "none" } else { t });
        }
        "clear" => {
            let _ = fs::remove_file(&path);
            refresh_bar();
            println!("Target cleared");
        }
        _ => {
            eprintln!("Usage: nym-target <set <ip>|get|clear>");
            std::process::exit(1);
        }
    }
}

fn run_tools(args: &[String]) {
    let cmd = args.first().map(|s| s.as_str()).unwrap_or("list");
    match cmd {
        "list" => {
            for (cat, tools) in CATEGORIES {
                println!("\n\x1b[38;2;137;180;250m[{}]\x1b[0m", cat);
                for tool in *tools {
                    if in_path(tool) {
                        println!("  \x1b[38;2;166;227;161m✓\x1b[0m {}", tool);
                    } else {
                        println!("  \x1b[38;2;243;139;168m✗\x1b[0m {}", tool);
                    }
                }
            }
            println!();
        }
        "search" => {
            let Some(query) = args.get(1) else {
                eprintln!("Usage: nym-tools search <keyword>");
                std::process::exit(1);
            };
            let q = query.to_ascii_lowercase();
            for (cat, tools) in CATEGORIES {
                for tool in *tools {
                    if tool.to_ascii_lowercase().contains(&q) {
                        let status = if in_path(tool) { "installed" } else { "missing" };
                        println!("[{}] {:<22} {}", cat, tool, status);
                    }
                }
            }
        }
        "doctor" => {
            let mut ok = 0usize;
            let mut miss = 0usize;
            for (_cat, tools) in CATEGORIES {
                for tool in *tools {
                    if in_path(tool) {
                        ok += 1;
                    } else {
                        miss += 1;
                        println!("MISSING: {}", tool);
                    }
                }
            }
            println!("Summary: {} installed, {} missing", ok, miss);
        }
        _ => {
            eprintln!("Usage: nym-tools [list|search <term>|doctor]");
            std::process::exit(1);
        }
    }
}

fn main() {
    let argv0 = env::args().next().unwrap_or_default();
    let prog = Path::new(&argv0)
        .file_name()
        .and_then(|s| s.to_str())
        .unwrap_or("nym-tools");
    let args: Vec<String> = env::args().skip(1).collect();

    if prog == "nym-target" {
        run_target(&args);
    } else if prog == "nym-tools" {
        run_tools(&args);
    } else if let Some(first) = args.first() {
        match first.as_str() {
            "target" => run_target(&args[1..]),
            "tools" => run_tools(&args[1..]),
            _ => run_tools(&args),
        }
    } else {
        run_tools(&args);
    }
}
