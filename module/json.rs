#![allow(dead_code)]

use std::collections::BTreeMap;

#[derive(Debug, Clone, PartialEq)]
pub(crate) enum JsonValue {
    Null,
    Bool(bool),
    Num(String), // preserve original representation
    Str(String),
    Array(Vec<JsonValue>),
    Object(BTreeMap<String, JsonValue>),
}

pub(crate) fn parse_json(input: &str) -> Option<JsonValue> {
    let trimmed = input.trim();
    let (val, _) = parse_value(trimmed)?;
    Some(val)
}

pub(crate) fn parse_value(s: &str) -> Option<(JsonValue, &str)> {
    let s = s.trim_start();
    if s.is_empty() {
        return None;
    }
    match s.as_bytes()[0] {
        b'"' => parse_string(s).map(|(v, r)| (JsonValue::Str(v), r)),
        b'{' => parse_object(s),
        b'[' => parse_array(s),
        b't' | b'f' => parse_bool(s),
        b'n' => parse_null(s),
        _ => parse_number(s),
    }
}

pub(crate) fn parse_string(s: &str) -> Option<(String, &str)> {
    if !s.starts_with('"') {
        return None;
    }
    let s = &s[1..];
    let mut result = String::new();
    let mut chars = s.chars();
    loop {
        match chars.next()? {
            '"' => {
                let rest = chars.as_str();
                return Some((result, rest));
            }
            '\\' => match chars.next()? {
                '"' => result.push('"'),
                '\\' => result.push('\\'),
                '/' => result.push('/'),
                'b' => result.push('\u{0008}'),
                'f' => result.push('\u{000c}'),
                'n' => result.push('\n'),
                'r' => result.push('\r'),
                't' => result.push('\t'),
                'u' => {
                    let hex: String = chars.by_ref().take(4).collect();
                    if hex.len() != 4 {
                        return None;
                    }
                    let cp = u32::from_str_radix(&hex, 16).ok()?;
                    if let Some(c) = char::from_u32(cp) {
                        result.push(c);
                    } else {
                        // surrogate pair — just emit replacement
                        result.push('\u{FFFD}');
                    }
                }
                _ => return None,
            },
            c => result.push(c),
        }
    }
}

pub(crate) fn parse_object(s: &str) -> Option<(JsonValue, &str)> {
    let s = s.strip_prefix('{')?.trim_start();
    if let Some(rest) = s.strip_prefix('}') {
        return Some((JsonValue::Object(BTreeMap::new()), rest));
    }
    let mut map = BTreeMap::new();
    let mut s = s;
    loop {
        s = s.trim_start();
        let (key, rest) = parse_string(s)?;
        s = rest.trim_start().strip_prefix(':')?;
        let (val, rest) = parse_value(s)?;
        map.insert(key, val);
        s = rest.trim_start();
        if let Some(rest) = s.strip_prefix('}') {
            return Some((JsonValue::Object(map), rest));
        }
        s = s.strip_prefix(',')?;
    }
}

pub(crate) fn parse_array(s: &str) -> Option<(JsonValue, &str)> {
    let s = s.strip_prefix('[')?.trim_start();
    if let Some(rest) = s.strip_prefix(']') {
        return Some((JsonValue::Array(vec![]), rest));
    }
    let mut arr = Vec::new();
    let mut s = s;
    loop {
        let (val, rest) = parse_value(s)?;
        arr.push(val);
        s = rest.trim_start();
        if let Some(rest) = s.strip_prefix(']') {
            return Some((JsonValue::Array(arr), rest));
        }
        s = s.strip_prefix(',')?;
    }
}

pub(crate) fn parse_bool(s: &str) -> Option<(JsonValue, &str)> {
    if let Some(rest) = s.strip_prefix("true") {
        Some((JsonValue::Bool(true), rest))
    } else if let Some(rest) = s.strip_prefix("false") {
        Some((JsonValue::Bool(false), rest))
    } else {
        None
    }
}

pub(crate) fn parse_null(s: &str) -> Option<(JsonValue, &str)> {
    s.strip_prefix("null").map(|rest| (JsonValue::Null, rest))
}

pub(crate) fn parse_number(s: &str) -> Option<(JsonValue, &str)> {
    let end = s
        .find(|c: char| !c.is_ascii_digit() && c != '.' && c != '-' && c != '+' && c != 'e' && c != 'E')
        .unwrap_or(s.len());
    if end == 0 {
        return None;
    }
    Some((JsonValue::Num(s[..end].to_string()), &s[end..]))
}

pub(crate) fn format_json(val: &JsonValue) -> String {
    let mut out = String::new();
    format_value(val, &mut out, 0);
    out.push('\n');
    out
}

pub(crate) fn format_value(val: &JsonValue, out: &mut String, indent: usize) {
    match val {
        JsonValue::Null => out.push_str("null"),
        JsonValue::Bool(b) => out.push_str(if *b { "true" } else { "false" }),
        JsonValue::Num(n) => out.push_str(n),
        JsonValue::Str(s) => {
            out.push('"');
            for c in s.chars() {
                match c {
                    '"' => out.push_str("\\\""),
                    '\\' => out.push_str("\\\\"),
                    '\n' => out.push_str("\\n"),
                    '\r' => out.push_str("\\r"),
                    '\t' => out.push_str("\\t"),
                    c if c < '\x20' => {
                        out.push_str(&format!("\\u{:04x}", c as u32));
                    }
                    c => out.push(c),
                }
            }
            out.push('"');
        }
        JsonValue::Array(arr) => {
            if arr.is_empty() {
                out.push_str("[]");
                return;
            }
            out.push_str("[\n");
            for (i, v) in arr.iter().enumerate() {
                push_indent(out, indent + 1);
                format_value(v, out, indent + 1);
                if i + 1 < arr.len() {
                    out.push(',');
                }
                out.push('\n');
            }
            push_indent(out, indent);
            out.push(']');
        }
        JsonValue::Object(map) => {
            if map.is_empty() {
                out.push_str("{}");
                return;
            }
            out.push_str("{\n");
            let len = map.len();
            for (i, (k, v)) in map.iter().enumerate() {
                push_indent(out, indent + 1);
                out.push('"');
                out.push_str(k);
                out.push_str("\": ");
                format_value(v, out, indent + 1);
                if i + 1 < len {
                    out.push(',');
                }
                out.push('\n');
            }
            push_indent(out, indent);
            out.push('}');
        }
    }
}

pub(crate) fn push_indent(out: &mut String, level: usize) {
    for _ in 0..level {
        out.push_str("  ");
    }
}
