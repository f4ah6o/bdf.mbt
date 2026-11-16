///|
fn is_bilevel(kind : PixelKind) -> Bool {
  kind == Bilevel || kind == BilevelIndexed
}

///|
fn valid_indices(rows : Bytes) -> Bool {
  for value in rows {
    if value.to_int() > 1 {
      return false
    }
  }
  true
}

///|
// Both writers accept premultiplied RGBA and 8-bit grayscale. PNG stores
// straight alpha; TIFF retains premultiplied samples.
fn pack_row(
  kind : PixelKind,
  width : Int32,
  rows : Bytes,
  offset : Int32,
  png : Bool,
) -> Bytes {
  let packed : Array[Byte] = []
  if is_bilevel(kind) {
    let mut value = 0
    for x in 0..<width {
      if rows[offset + x].to_int() >=
        (if kind == BilevelIndexed { 1 } else { 128 }) {
        value = value | (1 << (7 - x % 8))
      }
      if x % 8 == 7 {
        packed.push(value.to_byte())
        value = 0
      }
    }
    if width % 8 != 0 {
      packed.push(value.to_byte())
    }
  } else if kind == RGBA && png {
    for x in 0..<width {
      let base = offset + x * 4
      let alpha = rows[base + 3].to_int()
      for c in 0..<3 {
        let v = rows[base + c].to_int()
        let out = if alpha == 0 {
          0
        } else if alpha == 255 {
          v
        } else {
          (v * 65535 / alpha) >> 8
        }
        packed.push(out.to_byte())
      }
      packed.push(alpha.to_byte())
    }
  } else {
    let count = width * (if kind == RGBA { 4 } else { 1 })
    for i in 0..<count {
      packed.push(rows[offset + i])
    }
  }
  Bytes::from_array(packed)
}
