///|
priv struct PngPixels {
  width : Int32
  height : Int32
  gray : Bool
  samples : Bytes
  alpha : Bytes?
}

///|
fn png_paeth(a : Int32, b : Int32, c : Int32) -> Int32 {
  let p = a + b - c
  let pa = (p - a).abs()
  let pb = (p - b).abs()
  let pc = (p - c).abs()
  if pa <= pb && pa <= pc {
    a
  } else if pb <= pc {
    b
  } else {
    c
  }
}

///|
fn png_pixels(data : Bytes) -> Result[PngPixels, String] {
  let png = match png_chunks(data) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  png_pixels_from_chunks(png)
}

///|
fn png_pixels_from_chunks(png : PngData) -> Result[PngPixels, String] {
  let row = png.width * png.channels
  let expected = (row + 1) * png.height
  let decoded = @png_zlib.decompress(png.compressed[:], max_output_bytes=expected) catch {
    _ => return Err("invalid or oversized PNG zlib stream")
  }
  if decoded.length() != expected {
    return Err("PNG scanline size mismatch")
  }
  let previous : FixedArray[Byte] = FixedArray::make(row, 0)
  let current : FixedArray[Byte] = FixedArray::make(row, 0)
  let samples = @buffer.Buffer(
    capacity=png.width *
      png.height *
      (if png.color == 0 || png.color == 4 { 1 } else { 3 }),
  )
  let alpha = @buffer.Buffer(capacity=png.width * png.height)
  let mut all_opaque = true
  for y in 0..<png.height {
    let base = y * (row + 1)
    let filter = decoded[base].to_int()
    if filter > 4 {
      return Err("invalid PNG row filter")
    }
    for x in 0..<row {
      let left = if x >= png.channels {
        current[x - png.channels].to_int()
      } else {
        0
      }
      let up = previous[x].to_int()
      let corner = if x >= png.channels {
        previous[x - png.channels].to_int()
      } else {
        0
      }
      let predictor = match filter {
        0 => 0
        1 => left
        2 => up
        3 => (left + up) / 2
        _ => png_paeth(left, up, corner)
      }
      current[x] = ((decoded[base + 1 + x].to_int() + predictor) & 255).to_byte()
    }
    for x in 0..<png.width {
      let at = x * png.channels
      let mut a = 255
      match png.color {
        0 | 4 => {
          let gray = current[at].to_int()
          samples.write_byte(gray.to_byte())
          if png.color == 4 {
            a = current[at + 1].to_int()
          } else if png.transparency.length() != 0 &&
            gray == png.transparency[1].to_int() {
            a = 0
          }
        }
        2 | 6 => {
          for c in 0..<3 {
            samples.write_byte(current[at + c])
          }
          if png.color == 6 {
            a = current[at + 3].to_int()
          } else if png.transparency.length() != 0 &&
            current[at].to_int() == png.transparency[1].to_int() &&
            current[at + 1].to_int() == png.transparency[3].to_int() &&
            current[at + 2].to_int() == png.transparency[5].to_int() {
            a = 0
          }
        }
        _ => {
          let index = current[at].to_int()
          if index >= png.palette.length() / 3 {
            return Err("PNG palette index is out of range")
          }
          for c in 0..<3 {
            samples.write_byte(png.palette[index * 3 + c])
          }
          if index < png.transparency.length() {
            a = png.transparency[index].to_int()
          }
        }
      }
      alpha.write_byte(a.to_byte())
      if a != 255 {
        all_opaque = false
      }
    }
    for x in 0..<row {
      previous[x] = current[x]
    }
  }
  Ok({
    width: png.width,
    height: png.height,
    gray: png.color == 0 || png.color == 4,
    samples: samples.to_bytes(),
    alpha: if all_opaque {
      None
    } else {
      Some(alpha.to_bytes())
    },
  })
}

///|
fn PdfResources::png_image(
  self : PdfResources,
  data : Bytes,
  name : String,
  smooth : Bool,
) -> Result[PdfImage, String] {
  let pixels = match png_pixels(data) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  Ok(self.pixels_image(pixels, name, smooth))
}

///|
fn PdfResources::pixels_image(
  self : PdfResources,
  pixels : PngPixels,
  name : String,
  smooth : Bool,
) -> PdfImage {
  let dimensions = " /Width " +
    pixels.width.to_string() +
    " /Height " +
    pixels.height.to_string()
  let interpolate = if smooth { " /Interpolate true" } else { "" }
  let mask = match pixels.alpha {
    None => ""
    Some(alpha) => {
      let reference = self.writer.add_stream(
        "/Type /XObject /Subtype /Image" +
        dimensions +
        " /BitsPerComponent 8 /ColorSpace /DeviceGray /Filter /FlateDecode" +
        interpolate,
        @png_zlib.compress(alpha[:]),
      )
      " /SMask " + reference.to_string() + " 0 R"
    }
  }
  let reference = self.writer.add_stream(
    "/Type /XObject /Subtype /Image" +
    dimensions +
    " /BitsPerComponent 8 /ColorSpace " +
    (if pixels.gray { "/DeviceGray" } else { "/DeviceRGB" }) +
    " /Filter /FlateDecode" +
    interpolate +
    mask,
    @png_zlib.compress(pixels.samples[:]),
  )
  {
    name,
    image_ref: reference,
    width: pixels.width.to_double(),
    height: pixels.height.to_double(),
  }
}
