///|
/// HTML names have a maximum length of 32, including a trailing semicolon.
/// Keeping this scan bounded avoids rescanning arbitrarily long unknown names.
fn html_named_reference(
  chars : Bytes,
  start : Int32,
  attribute : Bool,
) -> (String, Int32)? {
  let name = StringBuilder()
  let mut best : (String, Int32)? = None
  let mut i = start + 1
  while i < chars.length() && i - start <= 32 {
    let ch = chars[i].to_int().unsafe_to_char()
    if !ch.is_ascii_alphabetic() && !ch.is_ascii_digit() && ch != ';' {
      break
    }
    name.write_char(ch)
    i += 1
    if html_named_entities.get(name.to_string()) is Some(value) {
      let ambiguous = attribute &&
        ch != ';' &&
        i < chars.length() &&
        (
          chars[i].to_int().unsafe_to_char().is_ascii_alphabetic() ||
          chars[i].to_int().unsafe_to_char().is_ascii_digit() ||
          chars[i] == b'='
        )
      if !ambiguous {
        best = Some((value, i - start))
      }
    }
    if ch == ';' {
      break
    }
  }
  best
}
