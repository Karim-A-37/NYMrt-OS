use std::collections::BTreeSet;

use crate::json::{obj, str_arr, JsonValue};

const MAX_ITEMS: usize = 80;

const SECRET_PREFIXES: &[(&str, &str)] = &[
    ("AWS Access Key", "AKIA"),
    ("GitHub Token", "ghp_"),
    ("GitHub PAT", "github_pat_"),
    ("Slack Token", "xoxb-"),
    ("Slack User Token", "xoxp-"),
    ("Google API Key", "AIza"),
    ("Private Key", "-----BEGIN "),
    ("Bearer Token", "Bearer eyJ"),
    ("Stripe Live Key", "sk_live_"),
];

const ENDPOINT_MARKERS: &[&str] = &[
    "/api/",
    "/v1/",
    "/v2/",
    "/v3/",
    "/graphql",
    "/admin",
    "/internal/",
    "/oauth/",
    "/auth/",
    ".json",
    ".env",
    ".config",
    ".bak",
];

fn is_url_char(b: u8) -> bool {
    b.is_ascii_alphanumeric()
        || matches!(
            b,
            b'/' | b'.' | b'-' | b'_' | b':' | b'?' | b'&' | b'=' | b'%' | b'#' | b'~'
        )
}

fn is_jwt_char(b: u8) -> bool {
    b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.')
}

fn is_token_char(b: u8) -> bool {
    b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'+' | b'/' | b'=')
}

pub fn scan_text(input: &str) -> JsonValue {
    let bytes = input.as_bytes();
    let mut endpoints = BTreeSet::new();
    let mut urls = BTreeSet::new();
    let mut jwts = BTreeSet::new();
    let mut secrets = BTreeSet::new();

    // 1. Extract API/interesting relative paths
    for marker in ENDPOINT_MARKERS {
        let mut offset = 0usize;
        while let Some(rel) = input[offset..].find(marker) {
            let idx = offset + rel;
            offset = idx + marker.len();
            if endpoints.len() >= MAX_ITEMS {
                break;
            }
            let mut start = idx;
            while start > 0 && start > idx.saturating_sub(64) {
                let b = bytes[start - 1];
                if b == b'/' || b.is_ascii_alphanumeric() || b == b'-' || b == b'_' || b == b'.' {
                    start -= 1;
                } else {
                    break;
                }
            }
            let mut end = idx + marker.len();
            while end < bytes.len() && end < idx + 140 && is_url_char(bytes[end]) {
                end += 1;
            }
            let cand = input[start..end].trim_end_matches(|c: char| matches!(c, '.' | ',' | ';' | ')' | ']'));
            if cand.len() >= 5 && cand.starts_with('/') && !cand.starts_with("//") {
                endpoints.insert(cand.to_string());
            }
        }
    }

    // 2. Extract embedded http(s):// URLs
    for scheme in ["https://", "http://"] {
        let mut offset = 0usize;
        while let Some(rel) = input[offset..].find(scheme) {
            let idx = offset + rel;
            offset = idx + scheme.len();
            if urls.len() >= MAX_ITEMS {
                break;
            }
            let mut end = idx + scheme.len();
            while end < bytes.len() && end < idx + 200 && is_url_char(bytes[end]) {
                end += 1;
            }
            let cand = input[idx..end].trim_end_matches(|c: char| matches!(c, '.' | ',' | ';' | ')' | ']'));
            if cand.len() > scheme.len() + 3 {
                urls.insert(cand.to_string());
            }
        }
    }

    // 3. Extract JWTs (eyJ... . ... . ...)
    let mut offset = 0usize;
    while let Some(rel) = input[offset..].find("eyJ") {
        let idx = offset + rel;
        offset = idx + 3;
        if jwts.len() >= MAX_ITEMS {
            break;
        }
        let mut end = idx;
        while end < bytes.len() && end < idx + 1024 && is_jwt_char(bytes[end]) {
            end += 1;
        }
        let cand = &input[idx..end];
        if cand.matches('.').count() == 2 && cand.len() >= 30 {
            jwts.insert(cand.to_string());
        }
    }

    // 4. Extract common secret/token prefixes
    for (label, prefix) in SECRET_PREFIXES {
        let mut offset = 0usize;
        while let Some(rel) = input[offset..].find(prefix) {
            let idx = offset + rel;
            offset = idx + prefix.len();
            if secrets.len() >= MAX_ITEMS {
                break;
            }
            let mut end = idx + prefix.len();
            while end < bytes.len() && end < idx + 96 && is_token_char(bytes[end]) {
                end += 1;
            }
            let snippet = &input[idx..end];
            if snippet.len() >= prefix.len() + 8 {
                let preview = if snippet.len() > 48 {
                    format!("{}...", &snippet[..48])
                } else {
                    snippet.to_string()
                };
                secrets.insert(format!("{}: {}", label, preview));
            }
        }
    }

    let mut m = obj();
    m.insert("ok".into(), JsonValue::Bool(true));
    m.insert("endpoints".into(), str_arr(endpoints.into_iter().collect()));
    m.insert("urls".into(), str_arr(urls.into_iter().collect()));
    m.insert("jwts".into(), str_arr(jwts.into_iter().collect()));
    m.insert("secrets".into(), str_arr(secrets.into_iter().collect()));
    JsonValue::Obj(m)
}
