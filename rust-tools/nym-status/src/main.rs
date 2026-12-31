use std::env;
use std::fs;
use std::path::Path;
use std::process::Command;
use std::thread;
use std::time::Duration;

fn home_dir() -> String {
    env::var("HOME").unwrap_or_else(|_| "/tmp".to_string())
}

fn show_target() {
    let path = format!("{}/.nymrt_target", home_dir());
    let val = fs::read_to_string(path).unwrap_or_default();
    let trimmed = val.trim();
    if trimmed.is_empty() {
        println!("none");
    } else {
        println!("{}", trimmed);
    }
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

fn show_cpu() {
    let Some((i1, t1)) = read_cpu_sample() else {
        println!("0%");
        return;
    };
    thread::sleep(Duration::from_millis(150));
    let Some((i2, t2)) = read_cpu_sample() else {
        println!("0%");
        return;
    };
    let dt = t2.saturating_sub(t1);
    let di = i2.saturating_sub(i1);
    if dt == 0 {
        println!("0%");
    } else {
        let pct = (100u64.saturating_mul(dt.saturating_sub(di))) / dt;
        println!("{}%", pct);
    }
}

fn show_mem() {
    let Ok(text) = fs::read_to_string("/proc/meminfo") else {
        println!("?");
        return;
    };
    let mut total_kb: u64 = 0;
    let mut avail_kb: u64 = 0;
    for line in text.lines() {
        if let Some(rest) = line.strip_prefix("MemTotal:") {
            total_kb = rest.split_whitespace().next().and_then(|v| v.parse().ok()).unwrap_or(0);
        } else if let Some(rest) = line.strip_prefix("MemAvailable:") {
            avail_kb = rest.split_whitespace().next().and_then(|v| v.parse().ok()).unwrap_or(0);
        }
    }
    if total_kb == 0 {
        println!("?");
        return;
    }
    let used_gb = total_kb.saturating_sub(avail_kb) as f64 / (1024.0 * 1024.0);
    let total_gb = total_kb as f64 / (1024.0 * 1024.0);
    println!("{:.1}G/{:.1}G", used_gb, total_gb);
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

fn show_vpn() {
    for iface in ["tun0", "tun1", "wg0"] {
        if Path::new(&format!("/sys/class/net/{}", iface)).exists() {
            if let Some(ip) = iface_ipv4(iface) {
                println!("{}:{}", iface, ip);
                return;
            }
        }
    }
    println!("off");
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

fn show_ip() {
    let Some(iface) = default_iface() else {
        println!("offline");
        return;
    };
    if let Some(ip) = iface_ipv4(&iface) {
        println!("{}", ip);
    } else {
        println!("down");
    }
}

fn main() {
    let arg = env::args().nth(1).unwrap_or_else(|| "mem".to_string());
    match arg.as_str() {
        "target" => show_target(),
        "vpn" => show_vpn(),
        "ip" => show_ip(),
        "cpu" => show_cpu(),
        "mem" => show_mem(),
        _ => eprintln!("Usage: nym-status <target|vpn|ip|cpu|mem>"),
    }
}
