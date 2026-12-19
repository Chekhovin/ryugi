use serde_json::Value;

pub fn js_number(f: f64) -> String {
    if !f.is_finite() {
        return "null".into();
    }
    if f == 0.0 {
        return "0".into();
    }
    let sci = format!("{:e}", f.abs());
    let (mantissa, exp) = sci.split_once('e').unwrap_or((&sci, "0"));
    let digits: String = mantissa.chars().filter(|c| *c != '.').collect();
    let k = digits.len() as i32;
    let n = exp.parse::<i32>().unwrap_or(0) + 1;
    let body = if k <= n && n <= 21 {
        format!("{digits}{}", "0".repeat((n - k) as usize))
    } else if 0 < n && n <= 21 {
        format!("{}.{}", &digits[..n as usize], &digits[n as usize..])
    } else if -6 < n && n <= 0 {
        format!("0.{}{digits}", "0".repeat((-n) as usize))
    } else {
        let e = n - 1;
        let m = if k == 1 { digits.clone() } else { format!("{}.{}", &digits[..1], &digits[1..]) };
        format!("{m}e{}{}", if e >= 0 { '+' } else { '-' }, e.abs())
    };
    if f < 0.0 {
        format!("-{body}")
    } else {
        body
    }
}

fn js_string(s: &str, out: &mut String) {
    out.push('"');
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\u{8}' => out.push_str("\\b"),
            '\u{c}' => out.push_str("\\f"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
}

fn array_index(key: &str) -> Option<u32> {
    if key == "0" {
        return Some(0);
    }
    if key.starts_with('0') || !key.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    key.parse::<u32>().ok().filter(|n| *n < u32::MAX)
}

fn write_js(value: &Value, out: &mut String) {
    match value {
        Value::Null => out.push_str("null"),
        Value::Bool(b) => out.push_str(if *b { "true" } else { "false" }),
        Value::Number(n) => out.push_str(&js_number(n.as_f64().unwrap_or(f64::NAN))),
        Value::String(s) => js_string(s, out),
        Value::Array(items) => {
            out.push('[');
            for (i, item) in items.iter().enumerate() {
                if i > 0 {
                    out.push(',');
                }
                write_js(item, out);
            }
            out.push(']');
        }
        Value::Object(map) => {
            let mut keys: Vec<&String> = map.keys().collect();
            let mut indexed: Vec<(u32, &String)> = keys.iter().filter_map(|k| array_index(k).map(|i| (i, *k))).collect();
            indexed.sort();
            keys.retain(|k| array_index(k).is_none());
            out.push('{');
            for (i, key) in indexed.into_iter().map(|(_, k)| k).chain(keys).enumerate() {
                if i > 0 {
                    out.push(',');
                }
                js_string(key, out);
                out.push(':');
                write_js(&map[key.as_str()], out);
            }
            out.push('}');
        }
    }
}

pub fn js_stringify(value: &Value) -> String {
    let mut out = String::new();
    write_js(value, &mut out);
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn stringify_matches_javascript() {
        let cases = [
            (json!([1.5e21, 1e-7, -0.0, 12.5, 1e21, 123456789012345680000.0, 0.30000000000000004]),
             "[1.5e+21,1e-7,0,12.5,1e+21,123456789012345680000,0.30000000000000004]"),
            (json!(["\u{1}\u{8}\u{c}\n\r\t\"\\ \u{2028}\u{7f}é", null, true, {"a": [1, {}]}]),
             "[\"\\u0001\\b\\f\\n\\r\\t\\\"\\\\ \u{2028}\u{7f}é\",null,true,{\"a\":[1,{}]}]"),
            (json!([100, 1e20, 0.000001, 5e-324]), "[100,100000000000000000000,0.000001,5e-324]"),
        ];
        for (value, expected) in cases {
            assert_eq!(js_stringify(&value), expected);
        }
    }
}
