use std::net::{SocketAddr, TcpStream};
use std::time::Duration;

use crate::json::{obj, JsonValue};

pub fn port_open(host: &str, port: u16) -> bool {
    let addr_str = format!("{}:{}", host, port);
    let Ok(addr) = addr_str.parse::<SocketAddr>() else {
        return false;
    };
    TcpStream::connect_timeout(&addr, Duration::from_millis(60)).is_ok()
}

pub fn health_json() -> JsonValue {
    let p8080 = port_open("127.0.0.1", 8080);
    let p8081 = port_open("127.0.0.1", 8081);
    let p9050 = port_open("127.0.0.1", 9050);
    let p1080 = port_open("127.0.0.1", 1080);

    let auto_mode = if p8080 {
        "http_8080"
    } else if p8081 {
        "http_8081"
    } else if p9050 {
        "tor_9050"
    } else {
        "direct"
    };

    let mut m = obj();
    m.insert("ok".into(), JsonValue::Bool(true));
    m.insert("port_8080".into(), JsonValue::Bool(p8080));
    m.insert("port_8081".into(), JsonValue::Bool(p8081));
    m.insert("port_9050".into(), JsonValue::Bool(p9050));
    m.insert("port_1080".into(), JsonValue::Bool(p1080));
    m.insert("auto_mode".into(), JsonValue::Str(auto_mode.into()));
    JsonValue::Obj(m)
}
