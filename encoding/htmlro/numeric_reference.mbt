///|
/// Consume a numeric character reference from the original input only.
/// Accumulation stops above the Unicode range, but every digit is consumed.
/// This bounds arithmetic even for arbitrarily long malformed references.
fn html_numeric_reference(chars : Bytes, start : Int32) -> (Char, Int32)? {
  if start + 2 >= chars.length() ||
    chars[start] != b'&' ||
    chars[start + 1] != b'#' {
    return None
  }
  let mut i = start + 2
  let radix = if chars[i] == b'x' || chars[i] == b'X' {
    i += 1
    16
  } else {
    10
  }
  let first = i
  let mut value = 0
  while i < chars.length() {
    let c = chars[i].to_int().unsafe_to_char()
    let digit = if c >= '0' && c <= '9' {
      c.to_int() - 48
    } else if radix == 16 && c >= 'a' && c <= 'f' {
      c.to_int() - 97 + 10
    } else if radix == 16 && c >= 'A' && c <= 'F' {
      c.to_int() - 65 + 10
    } else {
      break
    }
    if value <= 0x10FFFF {
      value = value * radix + digit
    }
    i += 1
  }
  if i == first {
    return None
  }
  if i < chars.length() && chars[i] == b';' {
    i += 1
  }
  // HTML numeric references in the C1 range use Windows-1252 replacements.
  let c1 = [
    0x20AC, 0x81, 0x201A, 0x192, 0x201E, 0x2026, 0x2020, 0x2021, 0x2C6, 0x2030, 0x160,
    0x2039, 0x152, 0x8D, 0x17D, 0x8F, 0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022,
    0x2013, 0x2014, 0x2DC, 0x2122, 0x161, 0x203A, 0x153, 0x9D, 0x17E, 0x178,
  ]
  let scalar = if value >= 0x80 && value <= 0x9F {
    c1[value - 0x80]
  } else if value == 0 {
    0xFFFD
  } else {
    value
  }
  Some((scalar.to_char().unwrap_or('\u{FFFD}'), i - start))
}
