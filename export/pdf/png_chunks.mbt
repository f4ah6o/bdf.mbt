// Bounded PNG metadata parser; pixel reconstruction is in png_pixels.mbt.

///|
priv struct PngData {
  width : Int32
  height : Int32
  color : Int32
  channels : Int32
  palette : Bytes
  transparency : Bytes
  compressed : Bytes
}

///|
fn png_u32(data : Bytes, at : Int32) -> UInt32 {
  (data[at].to_uint() << 24) |
  (data[at + 1].to_uint() << 16) |
  (data[at + 2].to_uint() << 8) |
  data[at + 3].to_uint()
}

///|
let png_crc_table : FixedArray[UInt32] = FixedArray::makei(256, i => {
  let mut value = i.reinterpret_as_uint()
  for _ in 0..<8 {
    value = if (value & 1U) != 0U { (value >> 1) ^ 0xedb88320U } else { value >> 1 }
  }
  value
})

///|
fn png_crc(data : Bytes, start : Int32, end : Int32) -> UInt32 {
  let mut crc = 0xffffffffU
  for i in start..<end {
    crc = (crc >> 8) ^ png_crc_table[((crc ^ data[i].to_uint()) & 255U).reinterpret_as_int()]
  }
  crc ^ 0xffffffffU
}

///|
fn png_chunks(data : Bytes) -> Result[PngData, String] {
  if data.length() > 64 * 1024 * 1024 {
    return Err("PNG input exceeds 64 MiB")
  }
  if !jpeg_prefix(data, 0, data.length(), b"\x89PNG\r\n\x1a\n") {
    return Err("invalid PNG signature")
  }
  let mut pos = 8
  let mut width = 0
  let mut height = 0
  let mut color = -1
  let mut channels = 0
  let mut palette : Bytes = b""
  let mut transparency : Bytes = b""
  let seen : Map[String, Bool] = Map([])
  let compressed = @buffer.Buffer()
  let mut idat = false
  let mut ended = false
  while pos < data.length() {
    if data.length() - pos < 12 {
      return Err("truncated PNG chunk")
    }
    let size = png_u32(data, pos)
    if size > (data.length() - pos - 12).reinterpret_as_uint() {
      return Err("out-of-bounds PNG chunk")
    }
    let start = pos + 8
    let end = start + size.reinterpret_as_int()
    for i in (pos + 4)..<start {
      let c = data[i].to_int()
      if !((c >= 65 && c <= 90) || (c >= 97 && c <= 122)) {
        return Err("invalid PNG chunk name")
      }
    }
    if (data[pos + 6].to_int() & 32) != 0 {
      return Err("invalid PNG reserved chunk bit")
    }
    let kind = @utf8.decode_lossy(data[pos + 4:start].to_owned())
    if png_crc(data, pos + 4, end) != png_u32(data, end) {
      return Err("PNG CRC mismatch")
    }
    if width == 0 && kind != "IHDR" {
      return Err("PNG IHDR must be first")
    }
    if idat && kind != "IDAT" {
      ended = true
    }
    if kind != "IDAT" &&
      (
        kind == "IHDR" ||
        kind == "PLTE" ||
        kind == "tRNS" ||
        kind == "sRGB" ||
        kind == "gAMA" ||
        kind == "eXIf"
      ) {
      if seen.get(kind).unwrap_or(false) {
        return Err("duplicate PNG metadata chunk")
      }
      seen[kind] = true
    }
    match kind {
      "IHDR" => {
        if size != 13U {
          return Err("invalid PNG IHDR length")
        }
        let w = png_u32(data, start)
        let h = png_u32(data, start + 4)
        if w == 0U || h == 0U || w > 16777216U || h > 16777216U / w {
          return Err("PNG dimensions exceed 16 Mi pixels")
        }
        width = w.reinterpret_as_int()
        height = h.reinterpret_as_int()
        color = data[start + 9].to_int()
        channels = match color {
          0 | 3 => 1
          2 => 3
          4 => 2
          6 => 4
          _ => return Err("unsupported PNG color type")
        }
        if data[start + 8] != b'\x08' ||
          data[start + 10] != b'\x00' ||
          data[start + 11] != b'\x00' ||
          data[start + 12] != b'\x00' {
          return Err("only noninterlaced 8-bit PNG is supported")
        }
        if height > 64 * 1024 * 1024 / (width * channels + 1) {
          return Err("PNG scanlines exceed 64 MiB")
        }
      }
      "PLTE" => {
        if idat ||
          seen.get("tRNS").unwrap_or(false) ||
          color == 0 ||
          color == 4 ||
          size == 0U ||
          size > 768U ||
          size % 3U != 0U {
          return Err("invalid PNG palette")
        }
        palette = data[start:end].to_owned()
      }
      "tRNS" => {
        if idat {
          return Err("PNG transparency follows image data")
        }
        if (color == 0 && size != 2U) ||
          (color == 2 && size != 6U) ||
          (
            color == 3 &&
            (size == 0U || size > (palette.length() / 3).reinterpret_as_uint())
          ) ||
          color == 4 ||
          color == 6 {
          return Err("invalid PNG transparency")
        }
        if color == 0 || color == 2 {
          for i = start; i < end; i = i + 2 {
            if data[i] != b'\x00' {
              return Err("PNG transparency sample exceeds 8 bits")
            }
          }
        }
        transparency = data[start:end].to_owned()
      }
      "IDAT" => {
        if ended || (color == 3 && palette.length() == 0) {
          return Err("invalid PNG IDAT order")
        }
        idat = true
        compressed.write_bytesview(data[start:end])
      }
      "IEND" => {
        if size != 0U || !idat || end + 4 != data.length() {
          return Err("invalid PNG IEND or trailing data")
        }
        return Ok({
          width,
          height,
          color,
          channels,
          palette,
          transparency,
          compressed: compressed.to_bytes(),
        })
      }
      "sRGB" =>
        if idat ||
          palette.length() != 0 ||
          size != 1U ||
          data[start].to_int() > 3 {
          return Err("invalid PNG sRGB metadata")
        }
      "gAMA" =>
        if idat ||
          palette.length() != 0 ||
          size != 4U ||
          png_u32(data, start) != 45455U {
          return Err("unsupported PNG gamma metadata")
        }
      "eXIf" => {
        if idat {
          return Err("PNG EXIF must precede image data")
        }
        let exif = @buffer.Buffer()
        exif.write_bytesview(b"Exif\x00\x00"[:])
        exif.write_bytesview(data[start:end])
        let bytes = exif.to_bytes()
        if jpeg_exif_orientation(bytes, 0, bytes.length()) is Some(error) {
          return Err("PNG " + error)
        }
      }
      "iCCP" | "cHRM" | "cICP" | "mDCV" | "cLLI" =>
        return Err("PNG color-management metadata is unsupported")
      "acTL" | "fcTL" | "fdAT" => return Err("animated PNG is unsupported")
      _ =>
        if (data[pos + 4].to_int() & 32) == 0 {
          return Err("unknown critical PNG chunk")
        }
    }
    pos = end + 4
  }
  Err("PNG has no IEND")
}
