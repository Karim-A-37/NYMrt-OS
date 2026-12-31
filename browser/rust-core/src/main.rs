mod codec;
mod json;
mod proxy;
mod scanner;

use std::env;
use std::fs::{self, OpenOptions};
use std::io::{self, Read, Write};
use std::path::PathBuf;

fn home_dir() -> PathBuf {
    env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/tmp"))
}

fn target_file() -> PathBuf {
    home_dir().join(".nymrt_target")
}

fn read_target() -> String {
    fs::read_to_string(target_file())
        .map(|s| s.trim().to_string())
        .unwrap_or_default()
}

fn write_target(val: &str) -> io::Result<()> {
    let clean = val.trim();
    if clean.is_empty() {
        let _ = fs::remove_file(target_file());
        return Ok(());
    }
    fs::write(target_file(), format!("{}\n", clean))
}

fn read_stdin_all() -> String {
    let mut buf = String::new();
    let _ = io::stdin().read_to_string(&mut buf);
    buf
}

fn format_scan(val: &json::JsonValue) -> String {
    let mut out = String::new();
    for (label, key) in [
        ("SECRETS / TOKENS", "secrets"),
        ("JWT TOKENS", "jwts"),
        ("API ENDPOINTS", "endpoints"),
        ("EMBEDDED URLS", "urls"),
    ] {
        out.push_str(&format!("=== {} ===\n", label));
        if let Some(arr) = val.get(key).and_then(|v| v.as_arr()) {
            if arr.is_empty() {
                out.push_str("  (none found)\n");
            } else {
                for item in arr {
                    if let Some(s) = item.as_str() {
                        out.push_str(&format!("  {}\n", s));
                    }
                }
            }
        }
        out.push('\n');
    }
    out
}

fn export_stdin() -> io::Result<PathBuf> {
    let input = read_stdin_all();
    let dir = home_dir().join("engagements").join("browser");
    fs::create_dir_all(&dir)?;
    let path = dir.join("findings.txt");
    let mut f = OpenOptions::new().create(true).append(true).open(&path)?;
    writeln!(f, "{}", input.trim_end())?;
    Ok(path)
}

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.is_empty() {
        println!("{}", proxy::health_json().to_json_string());
        return;
    }

    match args[0].as_str() {
        "--health" => println!("{}", proxy::health_json().to_json_string()),
        "--target" => {
            let t = read_target();
            println!("{}", t);
        }
        "--set-target" => {
            let val = args.get(1).map(|s| s.as_str()).unwrap_or("");
            if let Err(e) = write_target(val) {
                eprintln!("error: {}", e);
                std::process::exit(1);
            }
            println!("{}", val.trim());
        }
        "--scan" => {
            let text = read_stdin_all();
            let res = scanner::scan_text(&text);
            if args.iter().any(|a| a == "--json") {
                println!("{}", res.to_json_string());
            } else {
                print!("{}", format_scan(&res));
            }
        }
        "--export" => match export_stdin() {
            Ok(p) => println!("Saved to {}", p.display()),
            Err(e) => {
                eprintln!("export error: {}", e);
                std::process::exit(1);
            }
        },
        "--decode-jwt" => {
            let tok = args.get(1).cloned().unwrap_or_else(read_stdin_all);
            match codec::decode_jwt(&tok) {
                Ok(out) => println!("{}", out),
                Err(e) => {
                    eprintln!("error: {}", e);
                    std::process::exit(1);
                }
            }
        }
        "--b64-enc" => {
            let s = args.get(1).cloned().unwrap_or_else(read_stdin_all);
            println!("{}", codec::base64_encode(s.trim_end_matches('\n').as_bytes()));
        }
        "--b64-dec" => {
            let s = args.get(1).cloned().unwrap_or_else(read_stdin_all);
            match codec::base64_decode(&s) {
                Ok(bytes) => println!("{}", String::from_utf8_lossy(&bytes)),
                Err(e) => {
                    eprintln!("error: {}", e);
                    std::process::exit(1);
                }
            }
        }
        "--url-enc" => {
            let s = args.get(1).cloned().unwrap_or_else(read_stdin_all);
            println!("{}", codec::url_encode(s.trim_end_matches('\n')));
        }
        "--url-dec" => {
            let s = args.get(1).cloned().unwrap_or_else(read_stdin_all);
            println!("{}", codec::url_decode(s.trim_end_matches('\n')));
        }
        "--hex-enc" => {
            let s = args.get(1).cloned().unwrap_or_else(read_stdin_all);
            println!("{}", codec::hex_encode(s.trim_end_matches('\n').as_bytes()));
        }
        "--hex-dec" => {
            let s = args.get(1).cloned().unwrap_or_else(read_stdin_all);
            match codec::hex_decode(&s) {
                Ok(bytes) => println!("{}", String::from_utf8_lossy(&bytes)),
                Err(e) => {
                    eprintln!("error: {}", e);
                    std::process::exit(1);
                }
            }
        }
        "-h" | "--help" => {
            println!(
                "NYMrt Browser Rust Core v2.0\n\
                 Usage: nym-browser-core <flag> [value]\n\
                   --health                JSON probe of local proxy ports\n\
                   --target                Print ~/.nymrt_target\n\
                   --set-target <host>     Write ~/.nymrt_target\n\
                   --scan [--json]         Scan stdin HTML/JS for endpoints, URLs, JWTs & secrets\n\
                   --export                Append stdin to ~/engagements/browser/findings.txt\n\
                   --decode-jwt <tok>      Offline JWT decoder\n\
                   --b64-enc|--b64-dec     Base64 codec\n\
                   --url-enc|--url-dec     URL codec\n\
                   --hex-enc|--hex-dec     Hex codec"
            );
        }
        other => {
            eprintln!("Unknown flag: {}", other);
            std::process::exit(1);
        }
    }
}
