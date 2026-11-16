// EAN/UPC patterns and framing adapted from shibukawa/bdf at
// a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22 (MIT).
// See licenses/Shibukawa-bdf.txt for the upstream copyright and license.

///|
fn validate_gtin(
  chars : Array[Char],
  length : Int32,
) -> Unit raise BarcodeError {
  if chars.length() != length - 1 && chars.length() != length {
    raise BarcodeError("barcode: invalid GTIN length")
  }
  let mut sum = 0
  for offset in 0..<(length - 1) {
    let digit = chars[length - 2 - offset].to_int() - '0'.to_int()
    sum += digit * (if offset % 2 == 0 { 3 } else { 1 })
  }
  let check = ('0'.to_int() + (10 - sum % 10) % 10).unsafe_to_char()
  if chars.length() == length - 1 {
    chars.push(check)
  } else if chars[length - 1] != check {
    raise BarcodeError("barcode: invalid GTIN check digit")
  }
}

///|
fn encode_ean(
  text : String,
  format : String,
  quiet : Int32,
) -> Symbol raise BarcodeError {
  let code = text.trim().to_owned().to_array()
  if code.is_empty() || code.any(ch => ch < '0' || ch > '9') {
    raise BarcodeError("barcode: EAN and UPC take digits only")
  }
  let length = if format == "ean8" {
    8
  } else if format == "upca" {
    12
  } else {
    13
  }
  validate_gtin(code, length)
  let digit_widths : Array[Array[Int32]] = [
    [3, 2, 1, 1],
    [2, 2, 2, 1],
    [2, 1, 2, 2],
    [1, 4, 1, 1],
    [1, 1, 3, 2],
    [1, 2, 3, 1],
    [1, 1, 1, 4],
    [1, 3, 1, 2],
    [1, 2, 1, 3],
    [3, 1, 1, 2],
  ]
  let parity_table = [
    "LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG", "LGGLLG", "LGGGLL", "LGLGLG",
    "LGLGGL", "LGGLGL",
  ]
  let parity = if format == "ean13" {
    parity_table[code[0].to_int() - '0'.to_int()]
  } else if format == "upca" {
    "LLLLLL"
  } else {
    "LLLL"
  }
  let first = if format == "ean13" { 1 } else { 0 }
  let half = (code.length() - first) / 2
  let widths : Array[Int32] = [1, 1, 1]
  for i in 0..<half {
    let pattern = digit_widths[code[first + i].to_int() - '0'.to_int()]
    for j in 0..<4 {
      widths.push(if parity[i] == 'G' { pattern[3 - j] } else { pattern[j] })
    }
  }
  for _ in 0..<5 {
    widths.push(1)
  }
  for i in half..<(half * 2) {
    let pattern = digit_widths[code[first + i].to_int() - '0'.to_int()]
    for width in pattern {
      widths.push(width)
    }
  }
  for _ in 0..<3 {
    widths.push(1)
  }
  let (left, right) = if quiet < 0 {
    (0, 0)
  } else if quiet > 0 {
    let zone = Int32::min(quiet, 64)
    (zone, zone)
  } else if format == "ean8" {
    (7, 7)
  } else if format == "upca" {
    (9, 9)
  } else {
    (11, 7)
  }
  let mut total = left + right
  for width in widths {
    total += width
  }
  let modules : Array[Byte] = Array::make(total, b'\x00')
  let mut cursor = left
  for i, width in widths {
    if i % 2 == 0 {
      for j in 0..<width {
        modules[cursor + j] = b'\x01'
      }
    }
    cursor += width
  }
  {
    text: String::from_array(code),
    modules: Bytes::from_array(modules),
    format,
    quiet,
    no_text: false,
    level: "",
  }
}
