// ITF patterns and framing adapted from shibukawa/bdf at
// a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22 (MIT).
// See licenses/Shibukawa-bdf.txt for the upstream copyright and license.

///|
fn encode_itf(
  text : String,
  itf14 : Bool,
  quiet : Int32,
) -> Symbol raise BarcodeError {
  let chars = text.trim().to_owned().to_array()
  if chars.is_empty() || chars.any(ch => ch < '0' || ch > '9') {
    raise BarcodeError("barcode: ITF takes digits only")
  }
  if itf14 {
    if chars.length() != 13 && chars.length() != 14 {
      raise BarcodeError("barcode: ITF-14 takes 13 or 14 digits")
    }
    let mut sum = 0
    for offset in 0..<13 {
      let d = chars[12 - offset].to_int() - '0'.to_int()
      sum += d * (if offset % 2 == 0 { 3 } else { 1 })
    }
    let check = ('0'.to_int() + (10 - sum % 10) % 10).unsafe_to_char()
    if chars.length() == 13 {
      chars.push(check)
    } else if chars[13] != check {
      raise BarcodeError("barcode: invalid ITF-14 check digit")
    }
  }
  let digits : Array[Char] = []
  if chars.length() % 2 == 1 {
    digits.push('0')
  }
  for ch in chars {
    digits.push(ch)
  }
  let patterns = [
    "00110", "10001", "01001", "11000", "00101", "10100", "01100", "00011", "10010",
    "01010",
  ]
  let widths : Array[Int32] = [2, 2, 2, 2]
  for pair in 0..<(digits.length() / 2) {
    let bars = patterns[digits[pair * 2].to_int() - '0'.to_int()]
    let spaces = patterns[digits[pair * 2 + 1].to_int() - '0'.to_int()]
    for i in 0..<5 {
      widths.push(if bars[i] == '1' { 5 } else { 2 })
      widths.push(if spaces[i] == '1' { 5 } else { 2 })
    }
  }
  widths.push(5)
  widths.push(2)
  widths.push(2)
  let margin = if quiet < 0 {
    0
  } else if quiet == 0 {
    20
  } else {
    Int32::min(quiet, 64) * 2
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
  { text: String::from_array(digits), modules: Bytes::from_array(modules), }
}
