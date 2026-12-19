///|
fn numeric_char(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn version_parts(s : String) -> Array[String] {
  let chars = s.to_array()
  let parts = []
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '.' || chars[i] == '-' {
      i += 1
      continue
    }
    let start = i
    let numeric = numeric_char(chars[i])
    while i < chars.length() &&
          chars[i] != '.' &&
          chars[i] != '-' &&
          numeric_char(chars[i]) == numeric {
      i += 1
    }
    parts.push(String::from_array(chars[start:i]))
  }
  parts
}

///|
fn version_order(a : String, b : String) -> Int32 {
  let x = version_parts(a)
  let y = version_parts(b)
  for i in 0..<x.length().max(y.length()) {
    let l = x.get(i).unwrap_or("")
    let r = y.get(i).unwrap_or("")
    if l == r {
      continue
    }
    if l == "pre" {
      return -1
    }
    if r == "pre" {
      return 1
    }
    let ld = !l.is_empty() && numeric_char(l.get_char(0).unwrap())
    let rd = !r.is_empty() && numeric_char(r.get_char(0).unwrap())
    if ld && rd {
      let m = l.trim_start(chars="0").to_owned()
      let n = r.trim_start(chars="0").to_owned()
      if m == n {
        continue
      }
      if m.length() != n.length() {
        return m.length().compare(n.length())
      }
      return compare_text(m, n)
    }
    if ld != rd {
      return if ld { 1 } else { -1 }
    }
    return compare_text(l, r)
  }
  0
}

///|
fn drv_name(text : String, at : @syntax.Position) -> Value {
  let chars = text.to_array()
  let mut name = text
  let mut suffix = ""
  for i in 0..<chars.length() {
    if chars[i] == '-' &&
      chars.get(i + 1) is Some(next) &&
      !(('a' <= next && next <= 'z') || ('A' <= next && next <= 'Z')) {
      name = String::from_array(chars[:i])
      suffix = String::from_array(chars[i + 1:])
      break
    }
  }
  Set(
    Map([("name", ready(at, Str(name))), ("version", ready(at, Str(suffix)))]),
  )
}
