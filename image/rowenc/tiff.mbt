// TIFF streaming and row packing adapted from shibukawa/bdf at
// a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22 (MIT).

///|
/// Pixel input for a row: premultiplied RGBA, 8-bit gray, or 8-bit gray
/// thresholded at 128 into black/white pixels.
pub(all) enum PixelKind {
  RGBA
  Gray
  Bilevel
} derive(Eq)

///|
pub extend PixelKind with Eq::{equal, not_equal}

///|
pub suberror RowError {
  RowError(String)
}

///|
/// An uncompressed, single-strip TIFF writer. The sink receives the header
/// and then each packed row in order, without buffering the entire image.
pub struct TiffWriter {
  width : Int32
  height : Int32
  kind : PixelKind
  sink : (Bytes) -> Unit raise
  mut written : Int32
  mut closed : Bool
  mut failed : Bool
}

///|
priv struct TiffEntry {
  tag : Int32
  typ : Int32
  count : UInt32
  value : Bytes
}

///|
fn short_value(value : Int32) -> Bytes {
  let out = @buffer.Buffer()
  out.write_uint16_le(value.to_uint16())
  out.to_bytes()
}

///|
fn long_value(value : UInt32) -> Bytes {
  let out = @buffer.Buffer()
  out.write_uint_le(value)
  out.to_bytes()
}

///|
fn tiff_header(
  width : Int32,
  height : Int32,
  kind : PixelKind,
  dpi : Double,
) -> Bytes {
  let samples = if kind == RGBA { 4 } else { 1 }
  let bits = if kind == Bilevel { 1 } else { 8 }
  let row_bytes = if kind == RGBA {
    width.to_int64() * 4
  } else if kind == Gray {
    width.to_int64()
  } else {
    (width.to_int64() + 7) / 8
  }
  let strip = (row_bytes * height.to_int64()).reinterpret_as_uint64().to_uint()
  let sample_bits = if kind == RGBA {
    b"\x08\x00\x08\x00\x08\x00\x08\x00"
  } else {
    short_value(bits)
  }
  let resolution = @buffer.Buffer()
  resolution.write_uint_le((dpi * 1000.0).round().to_uint())
  resolution.write_uint_le(1000U)
  let rational = resolution.to_bytes()
  let entries : Array[TiffEntry] = [
    {
      tag: 256,
      typ: 4,
      count: 1U,
      value: long_value(width.reinterpret_as_uint()),
    },
    {
      tag: 257,
      typ: 4,
      count: 1U,
      value: long_value(height.reinterpret_as_uint()),
    },
    {
      tag: 258,
      typ: 3,
      count: samples.reinterpret_as_uint(),
      value: sample_bits,
    },
    { tag: 259, typ: 3, count: 1U, value: short_value(1), },
    {
      tag: 262,
      typ: 3,
      count: 1U,
      value: short_value(if kind == RGBA { 2 } else { 1 }),
    },
    { tag: 273, typ: 4, count: 1U, value: b"", },
    { tag: 277, typ: 3, count: 1U, value: short_value(samples), },
    {
      tag: 278,
      typ: 4,
      count: 1U,
      value: long_value(height.reinterpret_as_uint()),
    },
    { tag: 279, typ: 4, count: 1U, value: long_value(strip), },
    { tag: 282, typ: 5, count: 1U, value: rational, },
    { tag: 283, typ: 5, count: 1U, value: rational, },
    { tag: 284, typ: 3, count: 1U, value: short_value(1), },
    { tag: 296, typ: 3, count: 1U, value: short_value(2), },
  ]
  if kind == RGBA {
    entries.push({ tag: 338, typ: 3, count: 1U, value: short_value(1), })
  }
  let after = 8 + 2 + 12 * entries.length() + 4
  let mut pixel_offset = after
  for entry in entries {
    if entry.value.length() > 4 {
      pixel_offset += entry.value.length()
    }
  }
  let out = @buffer.Buffer()
  let tail = @buffer.Buffer()
  out.write_bytes(b"II\x2a\x00")
  out.write_uint_le(8U)
  out.write_uint16_le(entries.length().to_uint16())
  for entry in entries {
    out.write_uint16_le(entry.tag.to_uint16())
    out.write_uint16_le(entry.typ.to_uint16())
    out.write_uint_le(entry.count)
    if entry.tag == 273 {
      out.write_uint_le(pixel_offset.reinterpret_as_uint())
    } else if entry.value.length() > 4 {
      out.write_uint_le((after + tail.length()).reinterpret_as_uint())
      tail.write_bytes(entry.value)
    } else {
      out.write_bytes(entry.value)
      for _ in entry.value.length()..<4 {
        out.write_byte(0)
      }
    }
  }
  out.write_uint_le(0U)
  out.write_bytes(tail.to_bytes())
  out.to_bytes()
}

///|
/// Start a TIFF. The sink is called synchronously and errors propagate.
/// `dpi <= 0` selects 72 dpi. Each input row has `width * 4` bytes for RGBA
/// and `width` bytes for Gray/Bilevel. Bilevel input is unpacked gray.
pub fn new_tiff(
  width : Int32,
  height : Int32,
  kind : PixelKind,
  sink : (Bytes) -> Unit raise,
  dpi~ : Double = 72.0,
) -> TiffWriter raise {
  if width <= 0 || height <= 0 || width > 1 << 30 || height > 1 << 30 {
    raise RowError("rowenc: invalid dimensions")
  }
  if dpi.is_nan() || dpi.is_inf() || dpi > 4294967.295 {
    raise RowError("rowenc: invalid resolution")
  }
  let resolution = if dpi <= 0.0 { 72.0 } else { dpi }
  let input_width = width.to_int64() * (if kind == RGBA { 4 } else { 1 })
  let row_bytes = if kind == Bilevel {
    (width.to_int64() + 7) / 8
  } else {
    input_width
  }
  if input_width > 2147483647L || row_bytes * height.to_int64() > 4294966271L {
    raise RowError("rowenc: image is too large for TIFF")
  }
  sink(tiff_header(width, height, kind, resolution))
  { width, height, kind, sink, written: 0, closed: false, failed: false, }
}

///|
/// Write contiguous full-width rows in top-to-bottom order. An input or sink
/// error makes the writer unusable; no additional rows will be accepted.
pub fn TiffWriter::write_rows(
  self : TiffWriter,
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
  for row in 0..<count {
    let offset = row * stride.to_int()
    let packed : Array[Byte] = []
    if self.kind == Bilevel {
      let mut value = 0
      for x in 0..<self.width {
        if rows[offset + x].to_int() >= 128 {
          value = value | (1 << (7 - x % 8))
        }
        if x % 8 == 7 {
          packed.push(value.to_byte())
          value = 0
        }
      }
      if self.width % 8 != 0 {
        packed.push(value.to_byte())
      }
    } else {
      for i in 0..<stride.to_int() {
        packed.push(rows[offset + i])
      }
    }
    {
      errdefer {
        self.failed = true
      }
      (self.sink)(Bytes::from_array(packed))
    }
    self.written += 1
  }
}

///|
/// Finish the image, rejecting an incomplete or already closed writer.
pub fn TiffWriter::close(self : TiffWriter) -> Unit raise RowError {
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
}
