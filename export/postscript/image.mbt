///|
struct PsImage {
  width : Int32
  height : Int32
  components : Int32
  data : Bytes
  jpeg : Bool
  transform : Int32?
}

///|
fn ps_image(
  document : @core.Document,
  hash : String,
  gray : Bool,
) -> PsImage raise {
  let data = document.part(hash)
  if data.length() > 16777216 {
    raise Limit("image encoded size")
  }
  if jpeg_prefix(data, 0, data.length(), b"\x89PNG\r\n\x1a\n") {
    let p = match png_pixels(data) {
      Ok(p) => p
      Err(reason) => raise Unsupported("PNG: " + reason)
    }
    if p.alpha is Some(_) {
      raise Unsupported("image alpha requires raster flattening")
    }
    if gray && !p.gray {
      let out = @buffer.Buffer(size_hint=p.width * p.height)
      for i in 0..<(p.width * p.height) {
        let r = p.samples[i * 3].to_double()
        let g = p.samples[i * 3 + 1].to_double()
        let b = p.samples[i * 3 + 2].to_double()
        out.write_byte(
          (0.299 * r + 0.587 * g + 0.114 * b).round().to_int().to_byte(),
        )
      }
      return {
        width: p.width,
        height: p.height,
        components: 1,
        data: out.to_bytes(),
        jpeg: false,
        transform: None,
      }
    }
    {
      width: p.width,
      height: p.height,
      components: if p.gray {
        1
      } else {
        3
      },
      data: p.samples,
      jpeg: false,
      transform: None,
    }
  } else {
    let p = match jpeg_info(data) {
      Ok(p) => p
      Err(reason) => raise Unsupported("JPEG: " + reason)
    }
    if gray && p.components != 1 {
      raise Unsupported("gray RGB JPEG needs pixel decoding")
    }
    {
      width: p.width,
      height: p.height,
      components: p.components,
      data,
      jpeg: true,
      transform: p.color_transform,
    }
  }
}

///|
fn ps_hex(data : Bytes) -> String {
  let out = StringBuilder()
  let digits = "0123456789ABCDEF"
  for i in 0..<data.length() {
    let n = data[i].to_int()
    out.write_char(digits[n >> 4].to_char().unwrap())
    out.write_char(digits[n & 15].to_char().unwrap())
    if i % 32 == 31 {
      out.write_string("\n")
    }
  }
  out.write_string(">\n")
  out.to_string()
}

///|
fn PsImage::draw(
  self : PsImage,
  sx : Double,
  sy : Double,
  sw : Double,
  sh : Double,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  smooth : Bool,
) -> String raise {
  if sw == 0 || sh == 0 || w == 0 || h == 0 {
    return ""
  }
  // Canvas drawImage negative extents grow backwards without mirroring pixels.
  // Normalize source and destination independently before mapping the crop.
  let (sx, sw) = if sw < 0 { (sx + sw, -sw) } else { (sx, sw) }
  let (sy, sh) = if sh < 0 { (sy + sh, -sh) } else { (sy, sh) }
  let (x, w) = if w < 0 { (x + w, -w) } else { (x, w) }
  let (y, h) = if h < 0 { (y + h, -h) } else { (y, h) }
  let iw = self.width.to_double()
  let ih = self.height.to_double()
  let mx = iw * w / sw
  let my = ih * h / sh
  let tx = x - sx * w / sw
  let ty = y - sy * h / sh
  let source = if self.jpeg {
    "bdfsource " +
    (match self.transform {
      Some(t) => "<< /ColorTransform " + t.to_string() + " >> "
      None => ""
    }) +
    "/DCTDecode filter"
  } else {
    "bdfsource"
  }
  "q n " +
  ps_numbers([x, y, w, h]) +
  " re W n\n" +
  ps_numbers([mx, 0, 0, my, tx, ty]) +
  " cm\n" +
  (if self.components == 1 { "/DeviceGray" } else { "/DeviceRGB" }) +
  " setcolorspace\n" +
  "{ /bdfsource currentfile /ASCIIHexDecode filter def << /ImageType 1 /Width " +
  self.width.to_string() +
  " /Height " +
  self.height.to_string() +
  " /BitsPerComponent 8 /ImageMatrix [" +
  ps_numbers([iw, 0, 0, ih, 0, 0]) +
  "] /Decode " +
  (if self.components == 1 { "[0 1]" } else { "[0 1 0 1 0 1]" }) +
  " /Interpolate " +
  smooth.to_string() +
  " /DataSource " +
  source +
  " >> image bdfsource flushfile } exec\n" +
  ps_hex(self.data) +
  "Q\n"
}
