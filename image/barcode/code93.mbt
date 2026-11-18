// Basic Code 93 alphabet and pattern table shared with the existing PDFMe
// implementation. C uses weights 1..20; K includes C and uses weights 1..15.

///|
fn code93_index(c : Char) -> Int32? {
  let code = c.to_int()
  if code >= '0'.to_int() && code <= '9'.to_int() {
    Some(code - '0'.to_int())
  } else if code >= 'A'.to_int() && code <= 'Z'.to_int() {
    Some(code - 'A'.to_int() + 10)
  } else {
    match c {
      '-' => Some(36)
      '.' => Some(37)
      ' ' => Some(38)
      '$' => Some(39)
      '/' => Some(40)
      '+' => Some(41)
      '%' => Some(42)
      _ => None
    }
  }
}

///|
fn code93_patterns() -> Array[String] {
  [
    "100010100", "101001000", "101000100", "101000010", "100101000", "100100100",
    "100100010", "101010000", "100010010", "100001010", "110101000", "110100100",
    "110100010", "110010100", "110010010", "110001010", "101101000", "101100100",
    "101100010", "100110100", "100011010", "101011000", "101001100", "101000110",
    "100101100", "100010110", "110110100", "110110010", "110101100", "110100110",
    "110010110", "110011010", "101101100", "101100110", "100110110", "100111010",
    "100101110", "111010100", "111010010", "111001010", "101101110", "101110110",
    "110101110", "100100110", "111011010", "111010110", "100110010", "101011110",
  ]
}

///|
fn code93_checksum(values : Array[Int32], max_weight : Int32) -> Int32 {
  let mut sum = 0
  for i in 0..<values.length() {
    sum += values[values.length() - 1 - i] * (i % max_weight + 1)
  }
  sum % 47
}

///|
// Shift values 43..46 correspond to ($), (%), (/), and (+).
fn code93_append_ascii(
  values : Array[Int32],
  ch : Char,
) -> Unit raise BarcodeError {
  let c = ch.to_int()
  match code93_index(ch) {
    Some(index) => {
      values.push(index)
      return
    }
    None => ()
  }
  let (shift, index) = if c == 0 {
    (44, 30) // (%)U
  } else if c <= 26 {
    (43, c + 9)
  } else if c <= 31 {
    (44, c - 17)
  } else if c >= 33 && c <= 44 {
    (45, c - 23)
  } else if c == 58 {
    (45, 35)
  } else if c >= 59 && c <= 63 {
    (44, c - 44)
  } else if c == 64 {
    (44, 31)
  } else if c >= 91 && c <= 95 {
    (44, c - 71)
  } else if c == 96 {
    (44, 32)
  } else if c >= 97 && c <= 122 {
    (46, c - 87)
  } else if c >= 123 && c <= 127 {
    (44, c - 98)
  } else {
    raise BarcodeError("barcode: Code 93 full ASCII requires ASCII input")
  }
  values.push(shift)
  values.push(index)
}

///|
fn encode_code93(
  text : String,
  quiet : Int32,
  format : String,
) -> Symbol raise BarcodeError {
  if text == "" {
    raise BarcodeError("barcode: empty Code 93 payload")
  }
  let values : Array[Int32] = []
  for ch in text {
    if format == "code93-full-ascii" {
      code93_append_ascii(values, ch)
      continue
    }
    match code93_index(ch) {
      Some(value) => values.push(value)
      None =>
        raise BarcodeError(
          "barcode: Code 93 takes digits, A-Z and - . space $ / + %",
        )
    }
  }
  values.push(code93_checksum(values, 20))
  values.push(code93_checksum(values, 15))
  let margin = if quiet < 0 {
    0
  } else if quiet == 0 {
    10
  } else {
    Int32::min(quiet, 64)
  }
  let patterns = code93_patterns()
  let symbols : Array[Int32] = [47]
  for value in values {
    symbols.push(value)
  }
  symbols.push(47)
  let modules : Array[Byte] = Array::make(
    symbols.length() * 9 + 1 + margin * 2,
    b'\x00',
  )
  let mut cursor = margin
  for value in symbols {
    for bit in patterns[value] {
      if bit == '1' {
        modules[cursor] = b'\x01'
      }
      cursor += 1
    }
  }
  modules[cursor] = b'\x01'
  {
    text,
    modules: Bytes::from_array(modules),
    format,
    quiet,
    no_text: false,
    level: "",
  }
}
