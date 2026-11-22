// The original Go export uses imagebdf.SVGImage; this much smaller, fixed
// supersampling path is only for ordinary leaf SVG images. No generic XML
// handling or lookups are delegated from the SVG drawing path.

///|
priv enum LeafSvgShape {
  LeafRect(Double, Double, Double, Double, UInt32)
  LeafCircle(Double, Double, Double, UInt32)
}

///|
priv struct LeafSvg {
  width : Double
  height : Double
  box : (Double, Double, Double, Double)
  shapes : Array[LeafSvgShape]
}

///|
priv enum LeafSvgEntry {
  LeafPending(Bytes)
  LeafParsed(LeafSvg)
  LeafReady(PdfImage)
  LeafRejected
}

///|
fn leaf_svg_space(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

///|
fn leaf_svg_number(value : String) -> Double? {
  for c in value {
    if !(c >= '0' && c <= '9') &&
      c != '+' &&
      c != '-' &&
      c != '.' &&
      !leaf_svg_space(c) {
      return None
    }
  }
  let s = value.trim().to_owned()
  if s.length() == 0 || s.length() > 24 {
    return None
  }
  for c in s {
    if !(c >= '0' && c <= '9') && c != '+' && c != '-' && c != '.' {
      return None
    }
  }
  let n = @string.parse_double(s[:]) catch { _ => return None }
  if n.abs() <= 4096.0 {
    Some(n)
  } else {
    None
  }
}

///|
fn leaf_svg_words(text : String) -> Array[String] {
  let words : Array[String] = []
  let word = StringBuilder()
  for c in text {
    if leaf_svg_space(c) {
      let current = word.to_string()
      if current != "" {
        words.push(current)
        word.reset()
      }
    } else {
      word.write_char(c)
    }
  }
  let last = word.to_string()
  if last != "" {
    words.push(last)
  }
  words
}

///|
fn leaf_svg_box(
  s : String,
  w : Double,
  h : Double,
) -> (Double, Double, Double, Double)? {
  let words = leaf_svg_words(s)
  guard words.length() == 4 else { return None }
  guard leaf_svg_number(words[0]) is Some(x) &&
    leaf_svg_number(words[1]) is Some(y) &&
    leaf_svg_number(words[2]) is Some(bw) &&
    leaf_svg_number(words[3]) is Some(bh) else {
    return None
  }
  if bw < 1.0 || bh < 1.0 || (w / h - bw / bh).abs() > 0.000000001 {
    return None
  }
  Some((x, y, bw, bh))
}

///|
fn leaf_svg_hex(s : String) -> UInt32? {
  guard s.length() == 7 && s[0] == '#' else { return None }
  let mut value = 0U
  for i in 1..<7 {
    let c = s[i].to_int()
    let digit = if c >= 48 && c <= 57 {
      c - 48
    } else if c >= 65 && c <= 70 {
      c - 55
    } else if c >= 97 && c <= 102 {
      c - 87
    } else {
      return None
    }
    value = value * 16U + digit.reinterpret_as_uint()
  }
  Some(value)
}

///|
fn leaf_svg_attributes(
  element : @xml.XmlElement,
  keys : Array[String],
) -> Map[String, String]? {
  let result = Map([])
  for attr in element.attributes {
    if !keys.contains(attr.name) || result.contains(attr.name) {
      return None
    }
    result[attr.name] = attr.value
  }
  Some(result)
}

///|
fn leaf_svg_attr_number(
  attrs : Map[String, String],
  key : String,
  fallback : String,
) -> Double? {
  leaf_svg_number(attrs.get(key).unwrap_or(fallback))
}

///|
fn leaf_svg_shape(element : @xml.XmlElement) -> LeafSvgShape? {
  match element.name {
    "rect" => {
      guard leaf_svg_attributes(element, ["x", "y", "width", "height", "fill"])
        is Some(attrs) &&
        leaf_svg_attr_number(attrs, "x", "0") is Some(x) &&
        leaf_svg_attr_number(attrs, "y", "0") is Some(y) &&
        leaf_svg_attr_number(attrs, "width", "") is Some(w) &&
        leaf_svg_attr_number(attrs, "height", "") is Some(h) &&
        leaf_svg_hex(attrs.get("fill").unwrap_or("")) is Some(rgb) &&
        w > 0.0 &&
        h > 0.0 else {
        return None
      }
      Some(LeafRect(x, y, x + w, y + h, rgb))
    }
    "circle" => {
      guard leaf_svg_attributes(element, ["cx", "cy", "r", "fill"])
        is Some(attrs) &&
        leaf_svg_attr_number(attrs, "cx", "0") is Some(cx) &&
        leaf_svg_attr_number(attrs, "cy", "0") is Some(cy) &&
        leaf_svg_attr_number(attrs, "r", "") is Some(r) &&
        leaf_svg_hex(attrs.get("fill").unwrap_or("")) is Some(rgb) &&
        r > 0.0 else {
        return None
      }
      Some(LeafCircle(cx, cy, r * r, rgb))
    }
    _ => None
  }
}

///|
fn parse_leaf_svg(data : Bytes) -> LeafSvg? {
  let text = @utf8.decode(data[:], ignore_bom=true) catch { _ => return None }
  // No declaration, DTD, or reference grammar is sent to the reader except
  // a regular XML version declaration. This lexical limit is deliberately
  // stricter than SVG, including for comments and quoted attribute values.
  if text.contains("<!") || text.contains("&") {
    return None
  }
  let mut tokens = 0
  for c in text {
    if c == '<' || c == '=' {
      tokens += 1
      if tokens > 256 {
        return None
      }
    }
  }
  let reader = @xml.Reader::from_string(text)
  let mut root : (Double, Double, (Double, Double, Double, Double))? = None
  let mut opening = true
  let mut active_shape : String? = None
  let mut closed = false
  let shapes : Array[LeafSvgShape] = []
  while true {
    let event = reader.read_event() catch { _ => return None }
    match event.kind {
      Decl(version~, encoding~, standalone~) =>
        if !opening ||
          version != "1.0" ||
          (
            encoding != None &&
            encoding != Some("UTF-8") &&
            encoding != Some("utf-8")
          ) ||
          standalone != None {
          return None
        } else {
          opening = false
        }
      Text(t) =>
        for c in t {
          if !leaf_svg_space(c) {
            return None
          }
        }
      Start(element) | Empty(element) => {
        opening = false
        let empty = event.kind is Empty(_)
        if root is None {
          guard element.name == "svg" &&
            leaf_svg_attributes(element, ["xmlns", "width", "height", "viewBox"])
            is Some(attrs) &&
            attrs.get("xmlns") == Some("http://www.w3.org/2000/svg") &&
            leaf_svg_attr_number(attrs, "width", "") is Some(w) &&
            leaf_svg_attr_number(attrs, "height", "") is Some(h) &&
            w >= 1.0 &&
            w <= 128.0 &&
            h >= 1.0 &&
            h <= 128.0 else {
            return None
          }
          let box = match attrs.get("viewBox") {
            None => (0.0, 0.0, w, h)
            Some(s) =>
              match leaf_svg_box(s, w, h) {
                Some(b) => b
                None => return None
              }
          }
          root = Some((w, h, box))
          closed = empty
        } else {
          guard !closed &&
            active_shape is None &&
            shapes.length() < 32 &&
            leaf_svg_shape(element) is Some(shape) else {
            return None
          }
          shapes.push(shape)
          if !empty {
            active_shape = Some(element.name)
          }
        }
      }
      End(name) =>
        if active_shape is Some(active) {
          if active != name {
            return None
          }
          active_shape = None
        } else if name == "svg" && root is Some(_) && !closed {
          closed = true
        } else {
          return None
        }
      Eof => break
      _ => return None
    }
  }
  guard active_shape is None &&
    closed &&
    !shapes.is_empty() &&
    root is Some((width, height, box)) else {
    return None
  }
  Some({ width, height, box, shapes, })
}

///|
fn leaf_svg_cover(shape : LeafSvgShape, x : Double, y : Double) -> UInt32? {
  match shape {
    LeafRect(x0, y0, x1, y1, rgb) =>
      if x >= x0 && x < x1 && y >= y0 && y < y1 {
        Some(rgb)
      } else {
        None
      }
    LeafCircle(cx, cy, r2, rgb) => {
      let dx = x - cx
      let dy = y - cy
      if dx * dx + dy * dy <= r2 {
        Some(rgb)
      } else {
        None
      }
    }
  }
}

///|
fn leaf_svg_pixels(source : LeafSvg, w : Int32, h : Int32) -> PngPixels {
  let samples = @buffer.Buffer(capacity=w * h * 3)
  let alpha = @buffer.Buffer(capacity=w * h)
  let (x0, y0, bw, bh) = source.box
  let dx = bw / w.to_double()
  let dy = bh / h.to_double()
  let mut all_opaque = true
  for py in 0..<h {
    for px in 0..<w {
      let mut n = 0U
      let mut r = 0U
      let mut g = 0U
      let mut b = 0U
      for iy in 0..<2 {
        for ix in 0..<2 {
          let x = x0 + (px.to_double() + ix.to_double() * 0.5 + 0.25) * dx
          let y = y0 + (py.to_double() + iy.to_double() * 0.5 + 0.25) * dy
          for j = source.shapes.length() - 1; j >= 0; j = j - 1 {
            if leaf_svg_cover(source.shapes[j], x, y) is Some(rgb) {
              n += 1U
              r += (rgb >> 16) & 255U
              g += (rgb >> 8) & 255U
              b += rgb & 255U
              break
            }
          }
        }
      }
      let d = n.max(1U)
      samples.write_byte(((r + n / 2U) / d).to_byte())
      samples.write_byte(((g + n / 2U) / d).to_byte())
      samples.write_byte(((b + n / 2U) / d).to_byte())
      alpha.write_byte(((n * 255U + 2U) / 4U).to_byte())
      all_opaque = all_opaque && n == 4U
    }
  }
  {
    width: w,
    height: h,
    gray: false,
    samples: samples.to_bytes(),
    alpha: if all_opaque {
      None
    } else {
      Some(alpha.to_bytes())
    },
  }
}

///|
fn leaf_svg_input(
  document : @core.Document,
  hash : String,
  data : Bytes,
) -> Bool {
  if data.length() == 0 ||
    data.length() > 32 * 1024 ||
    document.manifest.parts.length() > 8192 ||
    hash.length() != 32 {
    return false
  }
  let bom = data.length() >= 3 && data[:3] == b"\xef\xbb\xbf"[:]
  let mut i = if bom { 3 } else { 0 }
  while i < data.length() &&
        (
          data[i] == b' ' ||
          data[i] == b'\n' ||
          data[i] == b'\r' ||
          data[i] == b'\t'
        ) {
    i += 1
  }
  if i >= data.length() || data[i] != b'<' {
    return false
  }
  let mut entry : @core.Part? = None
  for part in document.manifest.parts {
    if part.hash == hash {
      if entry is Some(_) {
        return false
      }
      entry = Some(part)
    }
  }
  guard entry is Some(part) else { return false }
  part.kind == "img" &&
  part.encoding == "identity" &&
  part.length == data.length() &&
  part.size == part.length &&
  @core.sha256_hex(data).unsafe_substring(start=0, end=32) == hash
}

///|
fn leaf_svg_size_ok(box : (Double, Double), w : Double, h : Double) -> Bool {
  let sx = box.0 / w
  let sy = box.1 / h
  sx >= 0.125 && sx <= 8.0 && sy >= 0.125 && sy <= 8.0
}

///|
fn PdfResources::leaf_svg_image_of(
  self : PdfResources,
  hash : String,
  box : (Double, Double)?,
  smooth : Bool,
) -> PdfImage? {
  guard box is Some(size) && self.leaf_svg_sources.get(hash) is Some(entry) else {
    return None
  }
  let source = match entry {
    LeafRejected => return None
    LeafReady(image) =>
      return if leaf_svg_size_ok(size, image.width, image.height) {
        Some(image)
      } else {
        None
      }
    LeafParsed(leaf) => leaf
    LeafPending(data) => {
      guard parse_leaf_svg(data) is Some(leaf) else {
        self.leaf_svg_sources[hash] = LeafRejected
        return None
      }
      self.leaf_svg_sources[hash] = LeafParsed(leaf)
      leaf
    }
  }
  if !leaf_svg_size_ok(size, source.width, source.height) {
    return None
  }
  let w = (source.width * 4.0).ceil().to_int()
  let h = (source.height * 4.0).ceil().to_int()
  let pixels = w * h
  // Parser bounds ensure the product is below 34 million, and no output or
  // raster allocation happens until both aggregate budgets are checked.
  let work = pixels * source.shapes.length() * 4
  if w > 512 ||
    h > 512 ||
    pixels > 262144 ||
    self.leaf_svg_pixels + pixels > 1048576 ||
    self.leaf_svg_work + work > 8388608 {
    self.leaf_svg_sources[hash] = LeafRejected
    return None
  }
  self.leaf_svg_work += work
  self.leaf_svg_pixels += pixels
  let planes = leaf_svg_pixels(source, w, h)
  let name = "Svg" + self.leaf_svg_images.length().to_string()
  let image = self.pixels_image(planes, name, smooth)
  let image = { ..image, width: source.width, height: source.height, }
  self.leaf_svg_images.push(image)
  self.leaf_svg_sources[hash] = LeafReady(image)
  Some(image)
}

///|
fn leaf_svg_draw_box(
  gs : PdfGState,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> (Double, Double)? {
  let (a, b, c, d, e, f) = gs.matrix
  if !gs.conic_transform_exact ||
    b != 0.0 ||
    c != 0.0 ||
    a <= 0.0 ||
    d >= 0.0 ||
    w <= 0.0 ||
    h <= 0.0 {
    return None
  }
  if ![a, d, e, f, x, y, w, h, y + h].all(v => v.abs() <= 16384.0) {
    return None
  }
  let (left, top) = pdf_point(gs.matrix, x, y)
  let (right, bottom) = pdf_point(gs.matrix, x + w, y + h)
  if ![left, top, right, bottom].all(v => v.abs() <= 16384.0) {
    return None
  }
  // The tracked CTM includes the original top-left to PDF page y-up flip.
  Some((w * a, h * -d))
}
