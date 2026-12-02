///|
fn pdf_png_write_u32(out : @buffer.Buffer, value : UInt32) -> Unit {
  out.write_byte(((value >> 24) & 0xffU).reinterpret_as_int().to_byte())
  out.write_byte(((value >> 16) & 0xffU).reinterpret_as_int().to_byte())
  out.write_byte(((value >> 8) & 0xffU).reinterpret_as_int().to_byte())
  out.write_byte((value & 0xffU).reinterpret_as_int().to_byte())
}

///|
let pdf_png_crc32_table : FixedArray[UInt32] = FixedArray::makei(256, i => {
  let mut crc = i.reinterpret_as_uint()
  for _ in 0..<8 {
    crc = if (crc & 1U) != 0U { (crc >> 1) ^ 0xedb88320U } else { crc >> 1 }
  }
  crc
})

///|
fn pdf_png_crc32_update(crc : UInt32, data : Bytes) -> UInt32 {
  let table = pdf_png_crc32_table
  let mut c = crc
  let len = data.length()
  for i in 0..<len {
    c = (c >> 8) ^
      table.unsafe_get(((c ^ data.unsafe_get(i).to_uint()) & 0xffU).reinterpret_as_int())
  }
  c
}

///|
fn pdf_png_chunk(out : @buffer.Buffer, kind : Bytes, data : Bytes) -> Unit {
  pdf_png_write_u32(out, data.length().reinterpret_as_uint())
  out.write_bytesview(kind[:])
  out.write_bytesview(data[:])
  let crc = pdf_png_crc32_update(
      pdf_png_crc32_update(0xffffffffU, kind),
      data,
    ) ^
    0xffffffffU
  pdf_png_write_u32(out, crc)
}

///|
// Encode RGB samples as a non-interlaced 8-bit PNG. PDF sample images are
// converted to RGB before they reach this encoder.
fn pdf_png_encode_rgb(
  width : Int32,
  height : Int32,
  rgb : Bytes,
) -> Bytes raise PdfStreamError {
  if width <= 0 || height <= 0 {
    raise InvalidStream("invalid PDF image size")
  }
  let row_size = width * 3
  if rgb.length() != row_size * height {
    raise InvalidStream("invalid PDF image samples")
  }
  let scanlines = @buffer.Buffer(capacity=(row_size + 1) * height)
  for y in 0..<height {
    scanlines.write_byte(0)
    scanlines.write_bytesview(rgb[y * row_size:y * row_size + row_size])
  }
  let header = @buffer.Buffer(capacity=13)
  pdf_png_write_u32(header, width.reinterpret_as_uint())
  pdf_png_write_u32(header, height.reinterpret_as_uint())
  header.write_byte(8)
  header.write_byte(2)
  header.write_byte(0)
  header.write_byte(0)
  header.write_byte(0)
  let out = @buffer.Buffer()
  out.write_bytesview(b"\x89PNG\r\n\x1a\n"[:])
  pdf_png_chunk(out, b"IHDR", header.to_bytes())
  pdf_png_chunk(out, b"IDAT", @zlib.compress(scanlines.to_bytes()[:]))
  pdf_png_chunk(out, b"IEND", b"")
  out.to_bytes()
}

///|
// Convert unencoded 8-bit PDF samples to RGB.
fn pdf_image_rgb_samples(
  width : Int32,
  height : Int32,
  space : PdfDeviceColorSpace,
  data : Bytes,
) -> Bytes raise PdfStreamError {
  let components = pdf_color_components(space)
  if components <= 0 {
    raise InvalidStream("PDF image with a pattern colour space")
  }
  let needed = width * height * components
  if data.length() < needed {
    raise InvalidStream("PDF image samples are truncated")
  }
  let rgb = @buffer.Buffer(capacity=width * height * 3)
  let mut i = 0
  while i < needed {
    match space {
      PdfGray => {
        let value = data[i]
        rgb.write_byte(value)
        rgb.write_byte(value)
        rgb.write_byte(value)
      }
      PdfRGB => {
        rgb.write_byte(data[i])
        rgb.write_byte(data[i + 1])
        rgb.write_byte(data[i + 2])
      }
      PdfCMYK => {
        let c = data[i].to_int()
        let m = data[i + 1].to_int()
        let y = data[i + 2].to_int()
        let k = data[i + 3].to_int()
        rgb.write_byte(((255 - c) * (255 - k) / 255).to_byte())
        rgb.write_byte(((255 - m) * (255 - k) / 255).to_byte())
        rgb.write_byte(((255 - y) * (255 - k) / 255).to_byte())
      }
      PdfIndexed(_, _, _) => {
        let color = pdf_device_color(space, [data[i].to_double()])
        rgb.write_byte(((color >> 24) & 0xffU).reinterpret_as_int().to_byte())
        rgb.write_byte(((color >> 16) & 0xffU).reinterpret_as_int().to_byte())
        rgb.write_byte(((color >> 8) & 0xffU).reinterpret_as_int().to_byte())
      }
      PdfSeparation(_, _) => {
        let color = pdf_device_color(
          space,
          [data[i].to_double() / 255.0],
        )
        rgb.write_byte(((color >> 24) & 0xffU).reinterpret_as_int().to_byte())
        rgb.write_byte(((color >> 16) & 0xffU).reinterpret_as_int().to_byte())
        rgb.write_byte(((color >> 8) & 0xffU).reinterpret_as_int().to_byte())
      }
      PdfDeviceN(_, _, _) => {
        let values : Array[Double] = []
        for c in 0..<components {
          values.push(data[i + c].to_double() / 255.0)
        }
        let color = pdf_device_color(space, values)
        rgb.write_byte(((color >> 24) & 0xffU).reinterpret_as_int().to_byte())
        rgb.write_byte(((color >> 16) & 0xffU).reinterpret_as_int().to_byte())
        rgb.write_byte(((color >> 8) & 0xffU).reinterpret_as_int().to_byte())
      }
      PdfLab => {
        let l = data[i].to_double() * 100.0 / 255.0
        let a = -100.0 + data[i + 1].to_double() * 200.0 / 255.0
        let b = -100.0 + data[i + 2].to_double() * 200.0 / 255.0
        let color = pdf_device_color(space, [l, a, b])
        rgb.write_byte(((color >> 24) & 0xffU).reinterpret_as_int().to_byte())
        rgb.write_byte(((color >> 16) & 0xffU).reinterpret_as_int().to_byte())
        rgb.write_byte(((color >> 8) & 0xffU).reinterpret_as_int().to_byte())
      }
      PdfPattern => raise InvalidStream("PDF image with a pattern colour space")
    }
    i += components
  }
  rgb.to_bytes()
}

///|
// Encode RGBA samples as a non-interlaced 8-bit PNG. Stencil masks use this
// encoder so their transparent pixels survive.
fn pdf_png_encode_rgba(
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> Bytes raise PdfStreamError {
  if width <= 0 || height <= 0 {
    raise InvalidStream("invalid PDF image size")
  }
  let row_size = width * 4
  if rgba.length() != row_size * height {
    raise InvalidStream("invalid PDF image samples")
  }
  let scanlines = @buffer.Buffer(capacity=(row_size + 1) * height)
  for y in 0..<height {
    scanlines.write_byte(0)
    scanlines.write_bytesview(rgba[y * row_size:y * row_size + row_size])
  }
  let header = @buffer.Buffer(capacity=13)
  pdf_png_write_u32(header, width.reinterpret_as_uint())
  pdf_png_write_u32(header, height.reinterpret_as_uint())
  header.write_byte(8)
  header.write_byte(6)
  header.write_byte(0)
  header.write_byte(0)
  header.write_byte(0)
  let out = @buffer.Buffer()
  out.write_bytesview(b"\x89PNG\r\n\x1a\n"[:])
  pdf_png_chunk(out, b"IHDR", header.to_bytes())
  pdf_png_chunk(out, b"IDAT", @zlib.compress(scanlines.to_bytes()[:]))
  pdf_png_chunk(out, b"IEND", b"")
  out.to_bytes()
}

///|
// Convert a 1-bit stencil mask to RGBA using the current fill colour. By PDF
// default a zero bit paints; a leading Decode value of 1 inverts that.
fn pdf_image_mask_rgba(
  width : Int32,
  height : Int32,
  invert : Bool,
  fill : UInt32,
  data : Bytes,
) -> Bytes raise PdfStreamError {
  if width <= 0 || height <= 0 {
    raise InvalidStream("invalid PDF image size")
  }
  let row_bytes = (width + 7) / 8
  if data.length() < row_bytes * height {
    raise InvalidStream("PDF image mask samples are truncated")
  }
  let red = ((fill >> 24) & 0xffU).reinterpret_as_int().to_byte()
  let green = ((fill >> 16) & 0xffU).reinterpret_as_int().to_byte()
  let blue = ((fill >> 8) & 0xffU).reinterpret_as_int().to_byte()
  let rgba = @buffer.Buffer(capacity=width * height * 4)
  for y in 0..<height {
    for x in 0..<width {
      let bit = (data[y * row_bytes + x / 8].to_int() >> (7 - x % 8)) & 1
      if (bit == 0) == !invert {
        rgba.write_byte(red)
        rgba.write_byte(green)
        rgba.write_byte(blue)
        rgba.write_byte(0xff)
      } else {
        rgba.write_byte(0)
        rgba.write_byte(0)
        rgba.write_byte(0)
        rgba.write_byte(0)
      }
    }
  }
  rgba.to_bytes()
}
