///|
/// Four hexadecimal digits after DXF's U/u+ marker; no recursive expansion.
/// Surrogates follow Go strings.Builder.WriteRune and become U+FFFD rather
/// than being paired. Unknown/malformed escapes remain literal. Legacy M+
/// multibyte interchange sequences are outside this Unicode-only change.
fn dxf_unescape_unicode(value : String) -> String {
  if !value.contains("\\U+") && !value.contains("\\u+") {
    return value
  }
  let chars = value.to_array()
  let out = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    if i + 7 <= chars.length() && chars[i] == '\\' &&
      (chars[i + 1] == 'U' || chars[i + 1] == 'u') && chars[i + 2] == '+' {
      let mut number = 0
      let mut valid = true
      for j = i + 3; j < i + 7; j = j + 1 {
        let c = chars[j].to_int()
        let digit = if c >= 48 && c <= 57 {
          c - 48
        } else if c >= 65 && c <= 70 {
          c - 55
        } else if c >= 97 && c <= 102 {
          c - 87
        } else {
          -1
        }
        if digit < 0 { valid = false } else { number = number * 16 + digit }
      }
      if valid {
        out.write_char(number.to_char().unwrap_or('\u{FFFD}'))
        i += 7
        continue
      }
    }
    out.write_char(chars[i])
    i += 1
  }
  out.to_string()
}
