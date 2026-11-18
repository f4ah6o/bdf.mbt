// Shared APIs extend the formats formerly exposed only by PDFMe.
// UPC-E uses expanded UPC-A check digits and NS-specific L/G parity.

///|
fn shared_upce_expand(body : String, number_system : Int32) -> Array[Int32] {
  let d : Array[Int32] = []
  for c in body {
    d.push(c.to_int() - '0'.to_int())
  }
  if d.length() != 6 {
    return []
  }
  let manufacturer : Array[Int32] = []
  let product : Array[Int32] = []
  match d[5] {
    0 | 1 | 2 => {
      manufacturer.push(d[0])
      manufacturer.push(d[1])
      manufacturer.push(d[5])
      manufacturer.push(0)
      manufacturer.push(0)
      product.push(0)
      product.push(0)
      product.push(d[2])
      product.push(d[3])
      product.push(d[4])
    }
    3 => {
      manufacturer.push(d[0])
      manufacturer.push(d[1])
      manufacturer.push(d[2])
      manufacturer.push(0)
      manufacturer.push(0)
      product.push(0)
      product.push(0)
      product.push(0)
      product.push(d[3])
      product.push(d[4])
    }
    4 => {
      manufacturer.push(d[0])
      manufacturer.push(d[1])
      manufacturer.push(d[2])
      manufacturer.push(d[3])
      manufacturer.push(0)
      product.push(0)
      product.push(0)
      product.push(0)
      product.push(0)
      product.push(d[4])
    }
    _ => {
      for i in 0..<5 {
        manufacturer.push(d[i])
      }
      product.push(0)
      product.push(0)
      product.push(0)
      product.push(0)
      product.push(d[5])
    }
  }
  let all : Array[Int32] = [number_system]
  for digit in manufacturer {
    all.push(digit)
  }
  for digit in product {
    all.push(digit)
  }
  all
}

///|
fn digit_symbol(
  format : String,
  text : String,
  bits : String,
  quiet : Int32,
) -> Symbol {
  let (left, right) = if quiet < 0 {
    (0, 0)
  } else if quiet > 0 {
    let margin = Int32::min(quiet, 64)
    (margin, margin)
  } else if format == "upce" {
    (9, 7)
  } else {
    (10, 10)
  }
  let modules : Array[Byte] = Array::make(left + bits.length() + right, b'\x00')
  for i in 0..<bits.length() {
    if bits[i] == '1' {
      modules[left + i] = b'\x01'
    }
  }
  {
    text,
    modules: Bytes::from_array(modules),
    format,
    quiet,
    no_text: false,
    level: "",
  }
}

///|
fn encode_upce(text : String, quiet : Int32) -> Symbol raise BarcodeError {
  if text.length() < 6 ||
    text.length() > 8 ||
    text.to_array().any(c => c < '0' || c > '9') {
    raise BarcodeError("barcode: UPC-E takes 6, 7 or 8 ASCII digits")
  }
  let ns = if text.length() == 6 { 0 } else { text[0].to_int() - 48 }
  if ns != 0 && ns != 1 {
    raise BarcodeError("barcode: UPC-E number system must be 0 or 1")
  }
  let body = if text.length() == 6 { text } else { text[1:7].to_owned() }
  let expanded = shared_upce_expand(body, ns)
  let mut sum = 0
  for i, digit in expanded {
    sum += digit * (if i % 2 == 0 { 3 } else { 1 })
  }
  let check = (10 - sum % 10) % 10
  if text.length() == 8 && text[7].to_int() - 48 != check {
    raise BarcodeError("barcode: invalid UPC-E check digit")
  }
  let normalized = ns.to_string() + body + check.to_string()
  let parity = [
      "GGGLLL", "GGLGLL", "GGLLGL", "GGLLLG", "GLGGLL", "GLLGGL", "GLLLGG", "GLGLGL",
      "GLGLLG", "GLLGLG",
    ][check]
  let patterns = [
    "0001101", "0011001", "0010011", "0111101", "0100011", "0110001", "0101111",
    "0111011", "0110111", "0001011",
  ]
  let bits = StringBuilder()
  bits.write_string("101")
  for i in 0..<6 {
    let pattern = patterns[body[i].to_int() - 48]
    let g = (parity[i] == 'G') != (ns == 1)
    for j in 0..<7 {
      bits.write_char(
        if g {
          if pattern[6 - j] == '1' {
            '0'
          } else {
            '1'
          }
        } else if pattern[j] == '1' {
          '1'
        } else {
          '0'
        },
      )
    }
  }
  bits.write_string("010101")
  digit_symbol("upce", normalized, bits.to_string(), quiet)
}

///|
fn encode_msi(text : String, quiet : Int32) -> Symbol raise BarcodeError {
  if text == "" || text.to_array().any(c => c < '0' || c > '9') {
    raise BarcodeError("barcode: MSI takes nonempty ASCII digits")
  }
  let bits = StringBuilder()
  bits.write_string("110")
  for c in text {
    let value = c.to_int() - 48
    for shift in [3, 2, 1, 0] {
      bits.write_string(if ((value >> shift) & 1) == 1 { "110" } else { "100" })
    }
  }
  bits.write_string("1001")
  digit_symbol("msi", text, bits.to_string(), quiet)
}
