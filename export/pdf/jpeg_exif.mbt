// Metadata-only TIFF orientation inspection. No offsets are followed outside APP1.

///|
fn jpeg_u16(data : Bytes, at : Int32) -> Int32 {
  (data[at].to_int() << 8) | data[at + 1].to_int()
}

///|
fn exif_u16(data : Bytes, at : Int32, little : Bool) -> Int32 {
  if little {
    data[at].to_int() | (data[at + 1].to_int() << 8)
  } else {
    jpeg_u16(data, at)
  }
}

///|
fn exif_u32(data : Bytes, at : Int32, little : Bool) -> UInt32 {
  let a = data[at].to_uint()
  let b = data[at + 1].to_uint()
  let c = data[at + 2].to_uint()
  let d = data[at + 3].to_uint()
  if little {
    a | (b << 8) | (c << 16) | (d << 24)
  } else {
    (a << 24) | (b << 16) | (c << 8) | d
  }
}

///|
fn jpeg_prefix(data : Bytes, at : Int32, end : Int32, prefix : Bytes) -> Bool {
  if end - at < prefix.length() {
    return false
  }
  for i in 0..<prefix.length() {
    if data[at + i] != prefix[i] {
      return false
    }
  }
  true
}

///|
fn jpeg_exif_orientation(data : Bytes, start : Int32, end : Int32) -> String? {
  if !jpeg_prefix(data, start, end, b"Exif\x00\x00") {
    return None
  }
  let base = start + 6
  if end - base < 8 {
    return Some("malformed EXIF metadata")
  }
  let little = if data[base] == b'I' && data[base + 1] == b'I' {
    true
  } else if data[base] == b'M' && data[base + 1] == b'M' {
    false
  } else {
    return Some("malformed EXIF byte order")
  }
  if exif_u16(data, base + 2, little) != 42 {
    return Some("malformed EXIF TIFF header")
  }
  let offset = exif_u32(data, base + 4, little)
  if offset < 8U || offset > (end - base - 2).reinterpret_as_uint() {
    return Some("out-of-bounds EXIF directory")
  }
  let at = base + offset.reinterpret_as_int()
  let count = exif_u16(data, at, little)
  if end - at < 6 || count > (end - at - 6) / 12 {
    return Some("truncated EXIF directory")
  }
  let mut seen = false
  for i in 0..<count {
    let entry = at + 2 + i * 12
    if exif_u16(data, entry, little) == 0x112 {
      if seen ||
        exif_u16(data, entry + 2, little) != 3 ||
        exif_u32(data, entry + 4, little) != 1U {
        return Some("malformed EXIF orientation")
      }
      seen = true
      if exif_u16(data, entry + 8, little) != 1 {
        return Some("EXIF-oriented JPEG requires decoding")
      }
    }
  }
  None
}
