// PNG framing and pixel conversion adapted from shibukawa/bdf at
// a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22 (MIT).

///|
/// A streaming PNG writer. The sink receives PNG chunks while rows are
/// compressed; only row-sized buffers and bounded compressor state are held.
pub struct PngWriter {
  width : Int32
  height : Int32
  kind : PixelKind
  sink : (Bytes) -> Unit raise
  compressor : @zlib.Encoder
  mut written : Int32
  mut closed : Bool
  mut failed : Bool
}

///|
fn png_crc(kind : Bytes, data : Bytes) -> UInt32 {
  let mut crc = 0xffffffffU
  for part in [kind, data] {
    for byte in part {
      crc = crc ^ byte.to_uint()
      for _ in 0..<8 {
        crc = if (crc & 1U) != 0U { (crc >> 1) ^ 0xedb88320U } else { crc >> 1 }
      }
    }
  }
  crc ^ 0xffffffffU
}

///|
fn png_chunk(kind : Bytes, data : Bytes) -> Bytes {
  let out = @buffer.Buffer()
  out.write_uint_be(data.length().reinterpret_as_uint())
  out.write_bytes(kind)
  out.write_bytes(data)
  out.write_uint_be(png_crc(kind, data))
  out.to_bytes()
}

///|
/// Start a PNG. Input is contiguous premultiplied RGBA or 8-bit grayscale;
/// Bilevel thresholds gray at 128; BilevelIndexed accepts only 0/1.
/// A positive DPI adds a pHYs chunk.
/// Level 0 selects 6; levels 1–9 control compression.
pub fn new_png(
  width : Int32,
  height : Int32,
  kind : PixelKind,
  sink : (Bytes) -> Unit raise,
  level~ : Int32 = 0,
  dpi~ : Double = 0.0,
) -> PngWriter raise {
  if width <= 0 || height <= 0 || width > 1 << 30 || height > 1 << 30 {
    raise RowError("rowenc: invalid dimensions")
  }
  if dpi.is_nan() ||
    dpi.is_inf() ||
    (dpi > 0.0 && (dpi / 0.0254).round() > 4294967295.0) {
    raise RowError("rowenc: invalid resolution")
  }
  if level < 0 || level > 9 {
    raise RowError("rowenc: PNG level must be 1 to 9, or 0 for default")
  }
  let stride = width.to_int64() * (if kind == RGBA { 4 } else { 1 })
  if stride >= 2147483647L {
    raise RowError("rowenc: PNG row is too large")
  }
  let ihdr = @buffer.Buffer()
  ihdr.write_uint_be(width.reinterpret_as_uint())
  ihdr.write_uint_be(height.reinterpret_as_uint())
  ihdr.write_byte(if is_bilevel(kind) { 1 } else { 8 })
  ihdr.write_byte(if kind == RGBA { 6 } else if kind == Gray { 0 } else { 3 })
  ihdr.write_bytes(b"\x00\x00\x00")
  sink(b"\x89PNG\r\n\x1a\n")
  sink(png_chunk(b"IHDR", ihdr.to_bytes()))
  if dpi > 0.0 {
    let pixels = (dpi / 0.0254).round().to_uint()
    let phys = @buffer.Buffer()
    phys.write_uint_be(pixels)
    phys.write_uint_be(pixels)
    phys.write_byte(1)
    sink(png_chunk(b"pHYs", phys.to_bytes()))
  }
  if is_bilevel(kind) {
    sink(png_chunk(b"PLTE", b"\x00\x00\x00\xff\xff\xff"))
  }
  {
    width,
    height,
    kind,
    sink,
    compressor: @zlib.Encoder(level=if level == 0 { 6 } else { level }),
    written: 0,
    closed: false,
    failed: false,
  }
}

///|
fn PngWriter::compress_row(self : PngWriter, input : Bytes) -> Unit raise {
  let out = FixedArray::make(32768, b'\x00')
  let mut position = 0
  for ;; {
    let status = self.compressor.step_into(
      input[position:],
      out,
      action=Continue,
    )
    let consumed = self.compressor.last_consumed()
    let produced = self.compressor.last_produced()
    position += consumed
    if produced > 0 {
      (self.sink)(png_chunk(b"IDAT", Bytes::from_array(out[:produced])))
    }
    match status {
      NeedMoreInput if position == input.length() => return
      NeedMoreOutput => ()
      _ => raise RowError("rowenc: PNG compression stopped unexpectedly")
    }
    if consumed == 0 && produced == 0 {
      raise RowError("rowenc: PNG compression made no progress")
    }
  }
}

///|
/// Write contiguous full-width rows. Any input or sink error makes the writer
/// unusable. PNG RGBA samples are unpremultiplied on output.
pub fn PngWriter::write_rows(
  self : PngWriter,
  rows : Bytes,
  count : Int32,
) -> Unit raise {
  if self.closed {
    raise RowError("rowenc: writer is closed")
  }
  if self.failed {
    raise RowError("rowenc: writer failed")
  }
  if count < 0 || count > self.height - self.written {
    self.failed = true
    raise RowError("rowenc: too many rows")
  }
  let stride = self.width.to_int64() * (if self.kind == RGBA { 4 } else { 1 })
  if stride * count.to_int64() != rows.length().to_int64() {
    self.failed = true
    raise RowError("rowenc: row byte count mismatch")
  }
  if self.kind == BilevelIndexed && !valid_indices(rows) {
    self.failed = true
    raise RowError("rowenc: indexed pixels must be 0 or 1")
  }
  for row in 0..<count {
    let packed = pack_row(
      self.kind,
      self.width,
      rows,
      row * stride.to_int(),
      true,
    )
    let filtered = @buffer.Buffer()
    filtered.write_byte(0)
    filtered.write_bytes(packed)
    {
      errdefer {
        self.failed = true
      }
      self.compress_row(filtered.to_bytes())
    }
    self.written += 1
  }
}

///|
/// Finish compression and write IEND, rejecting incomplete images.
pub fn PngWriter::close(self : PngWriter) -> Unit raise {
  if self.closed {
    raise RowError("rowenc: writer is closed")
  }
  self.closed = true
  if self.failed {
    raise RowError("rowenc: writer failed")
  }
  if self.written != self.height {
    raise RowError("rowenc: missing rows")
  }
  let out = FixedArray::make(32768, b'\x00')
  for ;; {
    let status = self.compressor.step_into(b"", out, action=Finish)
    let produced = self.compressor.last_produced()
    if produced > 0 {
      (self.sink)(png_chunk(b"IDAT", Bytes::from_array(out[:produced])))
    }
    match status {
      Done => break
      NeedMoreOutput if produced > 0 => ()
      _ => raise RowError("rowenc: PNG compression did not finish")
    }
  }
  (self.sink)(png_chunk(b"IEND", b""))
}
