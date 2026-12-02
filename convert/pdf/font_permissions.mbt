///|
// The shared metrics reader requires a complete OS/2 table. PDF font programs
// may carry only its first fields, including a still-binding fsType at byte 8.
fn pdf_font_fstype(data : Bytes) -> Int32? {
  if data.length() < 12 {
    return None
  }
  let magic = data[:4].to_owned()
  if magic != b"\x00\x01\x00\x00" && magic != b"OTTO" && magic != b"true" {
    return None
  }
  let count = pdf_sfnt_u16(data, 4)
  if count > (data.length() - 12) / 16 {
    return None
  }
  for i in 0..<count {
    let p = 12 + i * 16
    if data[p:p + 4].to_owned() == b"OS/2" {
      let offset = pdf_sfnt_u32(data, p + 8)
      let size = pdf_sfnt_u32(data, p + 12)
      if size >= 10L &&
        offset >= 0L &&
        offset <= data.length().to_int64() - size {
        return Some(pdf_sfnt_u16(data, offset.to_int() + 8))
      }
    }
  }
  None
}

///|
fn pdf_font_permission(data : Bytes, name : String) -> (Bool, String?) {
  let flags = pdf_font_fstype(data)
  let metrics = Some(@sfnt.parse(data).metrics) catch { _ => None }
  let restricted = flags is Some(value) && (value & 0x000e) == 0x0002
  let bitmap = flags is Some(value) && (value & 0x0200) != 0
  let allowed = !restricted &&
    !bitmap &&
    (match metrics {
      Some(value) => value.embeddable
      None => true
    })
  let whole = (flags is Some(value) && (value & 0x0100) != 0) ||
    (match metrics {
      Some(value) => !value.subsettable
      None => false
    })
  let warning = match flags {
    Some(value) if !allowed || whole => {
      let digits = "0123456789abcdef"
      let hex = StringBuilder()
      hex.write_string("0x")
      for shift in [12, 8, 4, 0] {
        hex.write_char(Int::unsafe_to_char(digits[(value >> shift) & 15].to_int()))
      }
      let reason = if restricted {
        "is Restricted License; using a system font"
      } else if bitmap || !allowed {
        "allows bitmaps only; using a system font"
      } else {
        "forbids subsetting; embedding every glyph"
      }
      Some(
        "font " +
        name +
        ": its embedding permission (OS/2 fsType " +
        hex.to_string() +
        ") " +
        reason,
      )
    }
    _ => None
  }
  (allowed, warning)
}

///|
fn PdfGraphics::warn_font_permission(self : PdfGraphics, font : PdfSimpleFont) -> Unit {
  if font.permission_warning is Some(warning) && !self.warnings.contains(warning) {
    self.warnings.push(warning)
  }
}
