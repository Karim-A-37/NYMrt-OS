use std::fs;
use std::path::Path;
use std::process::{Command, Stdio};

use crate::proxy::port_open;

const CERT_DIR: &str = "/opt/nymrt/certs";

/// Import local CA certificates (Burp / Caido / mitmproxy) into the Firefox NSS database.
pub fn sync_certs(profile_dir: &Path) {
    let certutil_ok = Command::new("certutil")
        .arg("-H")
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .is_ok();
    if !certutil_ok {
        return;
    }

    let db_arg = format!("sql:{}", profile_dir.display());
    if !profile_dir.join("cert9.db").exists() {
        let _ = Command::new("certutil")
            .args(["-N", "--empty-password", "-d", &db_arg])
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status();
    }

    // Attempt to fetch Burp/Caido CA if :8080 is live and cached DER is absent
    let cached_burp = Path::new(CERT_DIR).join("burp-ca.der");
    if !cached_burp.exists() && port_open("127.0.0.1", 8080) {
        let user_cert = profile_dir.join("burp-ca.der");
        if !user_cert.exists() {
            let _ = Command::new("curl")
                .args([
                    "-fsSL",
                    "--max-time",
                    "2",
                    "-x",
                    "http://127.0.0.1:8080",
                    "-o",
                    &user_cert.to_string_lossy(),
                    "http://burpsuite/cert",
                ])
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status();
        }
        if user_cert.exists() {
            import_cert(&db_arg, "NYMrt-Burp-CA", &user_cert);
        }
    }

    // Import all certs dropped into /opt/nymrt/certs/
    let Ok(entries) = fs::read_dir(CERT_DIR) else {
        return;
    };
    for entry in entries.flatten() {
        let path = entry.path();
        let ext = path
            .extension()
            .and_then(|e| e.to_str())
            .unwrap_or("")
            .to_ascii_lowercase();
        if matches!(ext.as_str(), "der" | "pem" | "crt" | "cer") {
            let nick = path
                .file_stem()
                .and_then(|s| s.to_str())
                .unwrap_or("NYMrt-CA");
            import_cert(&db_arg, nick, &path);
        }
    }
}

fn import_cert(db_arg: &str, nickname: &str, cert_path: &Path) {
    let _ = Command::new("certutil")
        .args([
            "-A",
            "-n",
            nickname,
            "-t",
            "CT,,",
            "-i",
            &cert_path.to_string_lossy(),
            "-d",
            db_arg,
        ])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
}
