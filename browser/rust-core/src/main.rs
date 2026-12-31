mod ca;
mod host;
mod json;
mod proxy;
mod scanner;

use std::env;
use std::fs;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::Command;

const SKEL_CHROME_CSS: &str = "/etc/skel/.config/nymrt-browser/userChrome.css";

fn home_dir() -> PathBuf {
    env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/tmp"))
}

fn ensure_profile(profile_dir: &Path) {
    let chrome_dir = profile_dir.join("chrome");
    let _ = fs::create_dir_all(&chrome_dir);

    let dest_css = chrome_dir.join("userChrome.css");
    if !dest_css.exists() && Path::new(SKEL_CHROME_CSS).exists() {
        let _ = fs::copy(SKEL_CHROME_CSS, dest_css);
    }

    // Ensure userChrome stylesheets are enabled in user.js
    let user_js = profile_dir.join("user.js");
    if !user_js.exists() {
        let _ = fs::write(
            user_js,
            "user_pref(\"toolkit.legacyUserProfileCustomizations.stylesheets\", true);\n\
             user_pref(\"privacy.userContext.enabled\", true);\n\
             user_pref(\"privacy.userContext.ui.enabled\", true);\n",
        );
    }
}

fn write_proxy_hint(profile_dir: &Path, mode: &str) {
    let _ = fs::write(profile_dir.join("nymrt_proxy_hint"), format!("{}\n", mode));
}

fn burn_profile(profile_dir: &Path) {
    for rel in [
        "cookies.sqlite",
        "cookies.sqlite-wal",
        "cookies.sqlite-shm",
        "places.sqlite",
        "places.sqlite-wal",
        "places.sqlite-shm",
        "formhistory.sqlite",
        "webappsstore.sqlite",
        "storage",
        "cache2",
        "sessionstore-backups",
        "sessionstore.jsonlz4",
    ] {
        let p = profile_dir.join(rel);
        if p.is_dir() {
            let _ = fs::remove_dir_all(p);
        } else if p.is_file() {
            let _ = fs::remove_file(p);
        }
    }
}

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();

    if args.iter().any(|a| a == "--host") {
        host::run();
        return;
    }

    if args.iter().any(|a| a == "-h" || a == "--help") {
        println!(
            "NYMrt Browser (nym-browser) — Dedicated Red Team Browser\n\
             Usage: nym-browser [options] [url...]\n\
               --burn                 Wipe session cookies/history/cache before launch\n\
               --direct               Force Direct proxy hint on startup\n\
               --proxy <host:port>    Set initial proxy hint on startup\n\
               --host                 Run WebExtension Native Messaging host (stdin/stdout)\n\
               --health               Print local proxy port health JSON and exit"
        );
        return;
    }

    if args.iter().any(|a| a == "--health") {
        println!("{}", proxy::health_json().to_json_string());
        return;
    }

    let profile_dir = home_dir().join(".nymrt-browser").join("profile");
    ensure_profile(&profile_dir);

    let mut urls: Vec<String> = Vec::new();
    let mut i = 0usize;
    while i < args.len() {
        match args[i].as_str() {
            "--burn" => burn_profile(&profile_dir),
            "--direct" => write_proxy_hint(&profile_dir, "direct"),
            "--proxy" => {
                if let Some(val) = args.get(i + 1) {
                    write_proxy_hint(&profile_dir, val);
                    i += 1;
                }
            }
            "--url" => {
                if let Some(val) = args.get(i + 1) {
                    urls.push(val.clone());
                    i += 1;
                }
            }
            other if !other.starts_with('-') => urls.push(other.to_string()),
            _ => {}
        }
        i += 1;
    }

    // Sync local CA certificates (Burp / Caido / mitmproxy) into NSS DB
    ca::sync_certs(&profile_dir);

    let mut cmd = Command::new("firefox-esr");
    cmd.arg("--no-remote")
        .arg("--profile")
        .arg(&profile_dir)
        .args(&urls);

    let err = cmd.exec();
    eprintln!("[ERR] Failed to launch firefox-esr: {}", err);
    std::process::exit(1);
}
