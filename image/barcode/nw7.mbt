// NW-7 patterns and framing adapted from shibukawa/bdf at
// a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22 (MIT).
// See licenses/Shibukawa-bdf.txt for the upstream copyright and license.

///|
fn nw7_pattern(ch : Char) -> String? {
  if ch >= '0' && ch <= '9' {
    return Some(
      [
        "0000011", "0000110", "0001001", "1100000", "0010010", "1000010", "0100001",
        "0100100", "0110000", "1001000",
      ][ch.to_int() - '0'.to_int()],
    )
  }
  match ch {
    '-' => Some("0001100")
    '$' => Some("0011000")
    ':' => Some("1000101")
    '/' => Some("1010001")
    '.' => Some("1010100")
    '+' => Some("0010101")
    'A' => Some("0011010")
    'B' => Some("0101001")
    'C' => Some("0001011")
    'D' => Some("0001110")
    _ => None
  }
}

///|
fn nw7_guard(ch : Char) -> Bool {
  ch >= 'A' && ch <= 'D'
}

///|
fn encode_nw7(text : String, quiet : Int32) -> Symbol raise BarcodeError {
  if text == "" {
    raise BarcodeError("barcode: empty NW-7 input")
  }
  let source = text.trim().to_owned().to_array()
  for i in 0..<source.length() {
    let value = source[i].to_int()
    if value >= 'a'.to_int() && value <= 'z'.to_int() {
      source[i] = (value - 32).unsafe_to_char()
    }
  }
  let chars : Array[Char] = []
  if source.length() < 2 ||
    !nw7_guard(source[0]) ||
    !nw7_guard(source[source.length() - 1]) {
    chars.push('A')
    for ch in source {
      chars.push(ch)
    }
    chars.push('A')
  } else {
    for ch in source {
      chars.push(ch)
    }
  }
  let widths : Array[Int32] = []
  for i, ch in chars {
    let pattern = match nw7_pattern(ch) {
      Some(pattern) => pattern
      None => raise BarcodeError("barcode: invalid NW-7 character")
    }
    if nw7_guard(ch) != (i == 0 || i == chars.length() - 1) {
      raise BarcodeError("barcode: invalid NW-7 guard")
    }
    if i > 0 {
      widths.push(1)
    }
    for element in pattern {
      widths.push(if element == '1' { 3 } else { 1 })
    }
  }
  let margin = if quiet < 0 {
    0
  } else if quiet == 0 {
    10
  } else {
    Int32::min(quiet, 64)
  }
  let mut total = margin * 2
  for width in widths {
    total += width
  }
  let modules : Array[Byte] = Array::make(total, b'\x00')
  let mut cursor = margin
  for i, width in widths {
    if i % 2 == 0 {
      for j in 0..<width {
        modules[cursor + j] = b'\x01'
      }
    }
    cursor += width
  }
  {
    text: String::from_array(chars),
    modules: Bytes::from_array(modules),
    format: "nw7",
    quiet,
    no_text: false,
    level: "",
  }
}
