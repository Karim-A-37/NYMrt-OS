use std::env;
use std::fs;
use std::path::Path;
use std::process::Command;
use std::thread;
use std::time::Duration;

fn home_dir() -> String {
    env::var("HOME").unwrap_or_else(|_| "/tmp".to_string())
}

fn read_target() -> String {
    let path = format!("{}/.nymrt_target", home_dir());
    let val = fs::read_to_string(path).unwrap_or_default();
    let t = val.trim();
    if t.is_empty() { "none".to_string() } else { t.to_string() }
}

fn read_cpu_sample() -> Option<(u64, u64)> {
    let text = fs::read_to_string("/proc/stat").ok()?;
    let line = text.lines().next()?;
    let nums: Vec<u64> = line
        .split_whitespace()
        .skip(1)
        .filter_map(|s| s.parse::<u64>().ok())
        .collect();
    if nums.len() < 4 {
        return None;
    }
    let idle = nums[3].saturating_add(*nums.get(4).unwrap_or(&0));
    let total: u64 = nums.iter().take(8).sum();
    Some((idle, total))
}

fn cpu_pct() -> u64 {
    let Some((i1, t1)) = read_cpu_sample() else { return 0; };
    thread::sleep(Duration::from_millis(120));
    let Some((i2, t2)) = read_cpu_sample() else { return 0; };
    let dt = t2.saturating_sub(t1);
    let di = i2.saturating_sub(i1);
    if dt == 0 { 0 } else { (100u64.saturating_mul(dt.saturating_sub(di))) / dt }
}

fn mem_str() -> String {
    let Ok(text) = fs::read_to_string("/proc/meminfo") else { return "?".to_string(); };
    let mut total_kb: u64 = 0;
    let mut avail_kb: u64 = 0;
    for line in text.lines() {
        if let Some(rest) = line.strip_prefix("MemTotal:") {
            total_kb = rest.split_whitespace().next().and_then(|v| v.parse().ok()).unwrap_or(0);
        } else if let Some(rest) = line.strip_prefix("MemAvailable:") {
            avail_kb = rest.split_whitespace().next().and_then(|v| v.parse().ok()).unwrap_or(0);
        }
    }
    if total_kb == 0 { return "?".to_string(); }
    let used_gb = total_kb.saturating_sub(avail_kb) as f64 / (1024.0 * 1024.0);
    let total_gb = total_kb as f64 / (1024.0 * 1024.0);
    format!("{:.1}G/{:.1}G", used_gb, total_gb)
}

fn iface_ipv4(iface: &str) -> Option<String> {
    let out = Command::new("ip")
        .args(["-4", "-o", "addr", "show", "dev", iface])
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let text = String::from_utf8_lossy(&out.stdout);
    let line = text.lines().next()?;
    let cidr = line.split_whitespace().nth(3)?;
    Some(cidr.split('/').next()?.to_string())
}

fn vpn_str() -> String {
    for iface in ["tun0", "tun1", "wg0"] {
        if Path::new(&format!("/sys/class/net/{}", iface)).exists() {
            if let Some(ip) = iface_ipv4(iface) {
                return format!("{}:{}", iface, ip);
            }
        }
    }
    "off".to_string()
}

fn default_iface() -> Option<String> {
    let text = fs::read_to_string("/proc/net/route").ok()?;
    for line in text.lines().skip(1) {
        let mut cols = line.split_whitespace();
        let iface = cols.next()?;
        let dest = cols.next()?;
        if dest == "00000000" {
            return Some(iface.to_string());
        }
    }
    None
}

fn ip_str() -> String {
    let Some(iface) = default_iface() else { return "offline".to_string(); };
    iface_ipv4(&iface).unwrap_or_else(|| "down".to_string())
}

fn print_pango(kind: &str) {
    match kind {
        "target" => {
            let t = read_target();
            println!(
                "<txt><span background='#2b2538' foreground='#f9e2af' weight='bold'>  TGT {}  </span></txt>\
                 <txtclick>xfce4-terminal --title='Set Target' -e \"sh -c 'read -r -p \\\"Target IP/host: \\\" t; nym-target set \\\"$t\\\"'\"</txtclick>\
                 <tool>Click to set active engagement target</tool>",
                t
            );
        }
        "vpn" => {
            let v = vpn_str();
            let fg = if v == "off" { "#a6adc8" } else { "#a6e3a1" };
            println!(
                "<txt><span background='#1e292d' foreground='{}' weight='bold'>  VPN {}  </span></txt>\
                 <txtclick>xfce4-terminal -e \"sh -c 'nym-opsec status; read -r _'\"</txtclick>\
                 <tool>Click for VPN &amp; OpSec status</tool>",
                fg, v
            );
        }
        "ip" => {
            let ip = ip_str();
            println!(
                "<txt><span background='#1e2833' foreground='#94e2d5' weight='bold'>  LAN {}  </span></txt>\
                 <txtclick>sh -c 'nym-status ip | tr -d \"\\n\" | xclip -selection clipboard'</txtclick>\
                 <tool>Click to copy LAN IP to clipboard</tool>",
                ip
            );
        }
        "sys" => {
            let cpu = cpu_pct();
            let mem = mem_str();
            println!(
                "<txt><span background='#24263b' foreground='#89b4fa' weight='bold'>  CPU {}%  </span><span background='#2a243d' foreground='#cba6f7' weight='bold'>  RAM {}  </span></txt>\
                 <txtclick>xfce4-terminal -e btop</txtclick>\
                 <tool>Click to open system monitor (btop)</tool>",
                cpu, mem
            );
        }
        _ => print_pango("sys"),
    }
}

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.iter().any(|a| a == "--pango") {
        let kind = args.iter().find(|a| *a != "--pango").map(|s| s.as_str()).unwrap_or("sys");
        print_pango(kind);
        return;
    }

    let arg = args.first().map(|s| s.as_str()).unwrap_or("mem");
    match arg {
        "target" => println!("{}", read_target()),
        "vpn" => println!("{}", vpn_str()),
        "ip" => println!("{}", ip_str()),
        "cpu" => println!("{}%", cpu_pct()),
        "mem" => println!("{}", mem_str()),
        "sys" => println!("CPU {}% | RAM {}", cpu_pct(), mem_str()),
        _ => eprintln!("Usage: nym-status [--pango] <target|vpn|ip|cpu|mem|sys>"),
    }
}
