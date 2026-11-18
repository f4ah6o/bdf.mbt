// Bounded framing checks only, not a PNG/JPEG pixel/entropy decoder.
// Keep browser-supported depths/interlace/progressive modes intact.
///|
fn pptx_shape_fill_media_framed(data : Bytes) -> Bool {
  if data.length() > 64 * 1024 * 1024 { return false }
  match @raster.image_size(data) {
    Some((w, h)) => if w <= 0 || h <= 0 { return false }
    None => return false
  }
  if data.has_prefix(b"\x89PNG\r\n\x1a\n") {
    let mut pos = 8
    let mut header = false
    let mut payload = false
    while pos < data.length() {
      if data.length() - pos < 12 { return false }
      let length = pptx_u32_be(data, pos)
      if length < 0 || length > data.length() - pos - 12 { return false }
      let kind = data[pos + 4:pos + 8]
      if !header {
        if kind != b"IHDR"[:] || length != 13 { return false }
        header = true
      } else if kind == b"IHDR"[:] { return false }
      if kind == b"IDAT"[:] && length > 0 { payload = true }
      if kind == b"IEND"[:] {
        return header && payload && length == 0 && pos + 12 == data.length()
      }
      pos += 12 + length
    }
    false
  } else if data.has_prefix(b"\xff\xd8\xff") {
    let mut pos = 2
    let mut scan = false
    let mut saw_scan = false
    let mut payload = false
    while pos < data.length() {
      if scan && data[pos] != 0xff {
        payload = true
        pos += 1
        continue
      }
      if data[pos] != 0xff { return false }
      while pos < data.length() && data[pos] == 0xff { pos += 1 }
      if pos == data.length() { return false }
      let marker = data[pos].to_int()
      pos += 1
      if scan && marker == 0 {
        payload = true
        continue
      }
      if scan && marker >= 0xd0 && marker <= 0xd7 { continue }
      if marker == 0xd9 { return saw_scan && payload }
      if marker == 0 || marker == 0xd8 { return false }
      if marker == 1 { continue }
      scan = false
      if data.length() - pos < 2 { return false }
      let length = (data[pos].to_int() << 8) | data[pos + 1].to_int()
      if length < 2 || length > data.length() - pos { return false }
      pos += length
      if marker == 0xda {
        saw_scan = true
        scan = true
      }
    }
    false
  } else { false }
}
