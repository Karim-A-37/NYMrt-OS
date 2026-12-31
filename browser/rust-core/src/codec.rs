//! Offline encoding/decoding utilities (zero external crates).

const B64_TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

pub fn base64_encode(input: &[u8]) -> String {
    let mut out = String::with_capacity(((input.len() + 2) / 3) * 4);
    let mut i = 0;
    while i < input.len() {
        let b0 = input[i] as u32;
        let b1 = if i + 1 < input.len() { input[i + 1] as u32 } else { 0 };
        let b2 = if i + 2 < input.len() { input[i + 2] as u32 } else { 0 };
        let triple = (b0 << 16) | (b1 << 8) | b2;

        out.push(B64_TABLE[((triple >> 18) & 0x3F) as usize] as char);
        out.push(B64_TABLE[((triple >> 12) & 0x3F) as usize] as char);
        if i + 1 < input.len() {
            out.push(B64_TABLE[((triple >> 6) & 0x3F) as usize] as char);
        } else {
            out.push('=');
        }
        if i + 2 < input.len() {
            out.push(B64_TABLE[(triple & 0x3F) as usize] as char);
        } else {
            out.push('=');
        }
        i += 3;
    }
    out
}

fn b64_val(b: u8) -> Option<u32> {
    match b {
        b'A'..=b'Z' => Some((b - b'A') as u32),
        b'a'..=b'z' => Some((b - b'a' + 26) as u32),
        b'0'..=b'9' => Some((b - b'0' + 52) as u32),
        b'+' | b'-' => Some(62),
        b'/' | b'_' => Some(63),
        _ => None,
    }
}

pub fn base64_decode(input: &str) -> Result<Vec<u8>, String> {
    let clean: Vec<u8> = input
        .bytes()
        .filter(|b| !b.is_ascii_whitespace() && *b != b'=')
        .collect();
    let mut out = Vec::with_capacity((clean.len() * 3) / 4);
    let mut i = 0;
    while i < clean.len() {
        let a = b64_val(clean[i]).ok_or("invalid base64 character")?;
        let b = if i + 1 < clean.len() {
            b64_val(clean[i + 1]).ok_or("invalid base64 character")?
        } else {
            return Err("truncated base64 input".to_string());
        };
        out.push((((a << 2) | (b >> 4)) & 0xFF) as u8);
        if i + 2 < clean.len() {
            let c = b64_val(clean[i + 2]).ok_or("invalid base64 character")?;
            out.push((((b << 4) | (c >> 2)) & 0xFF) as u8);
            if i + 3 < clean.len() {
                let d = b64_val(clean[i + 3]).ok_or("invalid base64 character")?;
                out.push((((c << 6) | d) & 0xFF) as u8);
            }
        }
        i += 4;
    }
    Ok(out)
}

pub fn url_encode(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for b in input.bytes() {
        if b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'~') {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{:02X}", b));
        }
    }
    out
}

pub fn url_decode(input: &str) -> String {
    let bytes = input.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            if let Ok(hex) = std::str::from_utf8(&bytes[i + 1..i + 3]) {
                if let Ok(val) = u8::from_str_radix(hex, 16) {
                    out.push(val);
                    i += 3;
                    continue;
                }
            }
        } else if bytes[i] == b'+' {
            out.push(b' ');
            i += 1;
            continue;
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).to_string()
}

pub fn hex_encode(input: &[u8]) -> String {
    let mut out = String::with_capacity(input.len() * 2);
    for b in input {
        out.push_str(&format!("{:02x}", b));
    }
    out
}

pub fn hex_decode(input: &str) -> Result<Vec<u8>, String> {
    let clean: String = input.chars().filter(|c| !c.is_whitespace() && *c != ':' && *c != '-').collect();
    if clean.len() % 2 != 0 {
        return Err("hex input length must be even".to_string());
    }
    let mut out = Vec::with_capacity(clean.len() / 2);
    for i in (0..clean.len()).step_by(2) {
        let byte = u8::from_str_radix(&clean[i..i + 2], 16)
            .map_err(|_| format!("invalid hex byte '{}'", &clean[i..i + 2]))?;
        out.push(byte);
    }
    Ok(out)
}

pub fn decode_jwt(token: &str) -> Result<String, String> {
    let parts: Vec<&str> = token.trim().split('.').collect();
    if parts.len() < 2 {
        return Err("invalid JWT format (expected header.payload[.signature])".to_string());
    }
    let hdr_bytes = base64_decode(parts[0])?;
    let pay_bytes = base64_decode(parts[1])?;
    let hdr = String::from_utf8_lossy(&hdr_bytes);
    let pay = String::from_utf8_lossy(&pay_bytes);
    let sig = if parts.len() >= 3 && !parts[2].is_empty() {
        parts[2]
    } else {
        "<unsigned / none>"
    };
    Ok(format!(
        "=== HEADER ===\n{}\n\n=== PAYLOAD ===\n{}\n\n=== SIGNATURE ===\n{}",
        hdr, pay, sig
    ))
}
