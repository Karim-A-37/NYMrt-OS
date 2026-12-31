use std::env;
use std::fs::{self, OpenOptions};
use std::io::{self, Read, Write};
use std::path::PathBuf;

use crate::json::{self, obj, JsonValue};
use crate::proxy;
use crate::scanner;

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

fn log_findings(items: &[String]) -> io::Result<PathBuf> {
    let dir = home_dir().join("engagements").join("browser");
    fs::create_dir_all(&dir)?;
    let path = dir.join("urls.txt");
    let mut file = OpenOptions::new().create(true).append(true).open(&path)?;
    for item in items {
        let clean = item.trim();
        if !clean.is_empty() {
            writeln!(file, "{}", clean)?;
        }
    }
    Ok(path)
}

fn burn_profile_cache() {
    let cache = home_dir().join(".nymrt-browser").join("profile").join("cache2");
    let _ = fs::remove_dir_all(cache);
}

fn handle_message(msg: &JsonValue) -> JsonValue {
    let cmd = msg.get_str("cmd").unwrap_or("");
    match cmd {
        "ping" => {
            let mut m = obj();
            m.insert("ok".into(), JsonValue::Bool(true));
            m.insert("name".into(), JsonValue::Str("nymrt-browser-host".into()));
            m.insert("version".into(), JsonValue::Str("1.0.0".into()));
            JsonValue::Obj(m)
        }
        "proxy_health" => proxy::health_json(),
        "get_target" => {
            let mut m = obj();
            m.insert("ok".into(), JsonValue::Bool(true));
            m.insert("target".into(), JsonValue::Str(read_target()));
            JsonValue::Obj(m)
        }
        "set_target" => {
            let val = msg.get_str("target").unwrap_or("");
            let ok = write_target(val).is_ok();
            let mut m = obj();
            m.insert("ok".into(), JsonValue::Bool(ok));
            m.insert("target".into(), JsonValue::Str(val.trim().into()));
            JsonValue::Obj(m)
        }
        "scan_content" => {
            let text = msg.get_str("text").unwrap_or("");
            scanner::scan_text(text)
        }
        "log_findings" => {
            let items: Vec<String> = msg
                .get("items")
                .and_then(|v| v.as_arr())
                .map(|arr| {
                    arr.iter()
                        .filter_map(|i| i.as_str().map(|s| s.to_string()))
                        .collect()
                })
                .unwrap_or_default();
            match log_findings(&items) {
                Ok(path) => {
                    let mut m = obj();
                    m.insert("ok".into(), JsonValue::Bool(true));
                    m.insert("count".into(), JsonValue::Num(items.len() as f64));
                    m.insert("path".into(), JsonValue::Str(path.to_string_lossy().into()));
                    JsonValue::Obj(m)
                }
                Err(e) => {
                    let mut m = obj();
                    m.insert("ok".into(), JsonValue::Bool(false));
                    m.insert("error".into(), JsonValue::Str(e.to_string()));
                    JsonValue::Obj(m)
                }
            }
        }
        "burn_profile_cache" => {
            burn_profile_cache();
            let mut m = obj();
            m.insert("ok".into(), JsonValue::Bool(true));
            JsonValue::Obj(m)
        }
        _ => {
            let mut m = obj();
            m.insert("ok".into(), JsonValue::Bool(false));
            m.insert("error".into(), JsonValue::Str(format!("unknown cmd: {}", cmd)));
            JsonValue::Obj(m)
        }
    }
}

fn read_frame<R: Read>(r: &mut R) -> io::Result<Option<String>> {
    let mut len_buf = [0u8; 4];
    match r.read_exact(&mut len_buf) {
        Ok(()) => {}
        Err(e) if e.kind() == io::ErrorKind::UnexpectedEof => return Ok(None),
        Err(e) => return Err(e),
    }
    let len = u32::from_ne_bytes(len_buf) as usize;
    if len == 0 || len > 16 * 1024 * 1024 {
        return Err(io::Error::new(io::ErrorKind::InvalidData, "invalid frame size"));
    }
    let mut buf = vec![0u8; len];
    r.read_exact(&mut buf)?;
    String::from_utf8(buf)
        .map(Some)
        .map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))
}

fn write_frame<W: Write>(w: &mut W, payload: &str) -> io::Result<()> {
    let bytes = payload.as_bytes();
    let len = (bytes.len() as u32).to_ne_bytes();
    w.write_all(&len)?;
    w.write_all(bytes)?;
    w.flush()
}

pub fn run() {
    let stdin = io::stdin();
    let stdout = io::stdout();
    let mut reader = stdin.lock();
    let mut writer = stdout.lock();

    while let Ok(Some(raw)) = read_frame(&mut reader) {
        let resp = match json::parse(&raw) {
            Ok(msg) => handle_message(&msg),
            Err(e) => {
                let mut m = obj();
                m.insert("ok".into(), JsonValue::Bool(false));
                m.insert("error".into(), JsonValue::Str(format!("json parse error: {}", e)));
                JsonValue::Obj(m)
            }
        };
        if write_frame(&mut writer, &resp.to_json_string()).is_err() {
            break;
        }
    }
}
