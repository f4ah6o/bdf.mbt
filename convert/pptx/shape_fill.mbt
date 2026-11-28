// Limited direct shape fills, using existing BDF pattern and clipped image ops.
// pct5 bitmap/default adapted from upstream DrawingML fill.go (MIT notice in
// licenses/Shibukawa-bdf.txt); this does not implement every preset or image mode.

///|
fn pptx_direct_special_fill(shape : PptxXmlNode) -> PptxXmlNode? {
  let fill = pptx_fill_element(pptx_child(Some(shape), "spPr"))
  match fill {
    Some(value) =>
      if value.element.name.local_name == "pattFill" ||
        value.element.name.local_name == "blipFill" {
        Some(value)
      } else {
        None
      }
    None => None
  }
}

///|
fn pptx_pct5_pixels(fg : UInt32, bg : UInt32) -> Bytes {
  let pixels : Array[Byte] = []
  for y in 0..<8 {
    for x in 0..<8 {
      let color = if (x == 0 && y == 0) || (x == 4 && y == 4) { fg } else { bg }
      pixels.push((color >> 24).to_int().to_byte())
      pixels.push((color >> 16).to_int().to_byte())
      pixels.push((color >> 8).to_int().to_byte())
      pixels.push(color.to_int().to_byte())
    }
  }
  Bytes::from_array(pixels)
}

///|
fn pptx_pattern_color(
  node : PptxXmlNode?,
  theme : Map[String, UInt32],
  fallback : UInt32,
) -> UInt32 {
  let color = pptx_solid_color(node, theme).unwrap_or(fallback)
  let alpha = pptx_solid_alpha(node).unwrap_or(1.0)
  let alpha = Double::max(0.0, Double::min(1.0, alpha))
  (color & 0xffffff00U) | (alpha * 255.0).to_int().to_uint()
}

///|
fn pptx_emit_special_shape_fill(
  ctx : PptxShapeContext,
  part : String,
  object : @core.ObjectBuilder,
  fill : PptxXmlNode,
  geometry : String,
  preset : PptxXmlNode?,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  rotation : Double,
  cx : Double,
  cy : Double,
) -> Unit raise {
  if geometry != "rect" && geometry != "roundRect" && geometry != "ellipse" {
    ctx.warn_once(
      "shape-fill-geometry", "PPTX pattern/image fills are omitted for unsupported shape geometry",
    )
    return
  }
  let path = match geometry {
    "roundRect" =>
      pptx_round_rect_path(
        x,
        y,
        width,
        height,
        pptx_round_rect_radius(preset, width, height),
      )
    "ellipse" => pptx_ellipse_path(x, y, width, height)
    _ => pptx_rotated_rect_path_at(x, y, width, height, 0.0, cx, cy)
  }
  let is_pattern = fill.element.name.local_name == "pattFill"
  let image_hash = if is_pattern {
    let preset = pptx_attribute(fill.element, "prst", "pct5")
    if preset != "pct5" {
      ctx.warn_once(
        "shape-pattern-" + preset,
        "PPTX pattern fill omitted: unsupported preset " + preset,
      )
      return
    }
    for key in ["fgClr", "bgClr"] {
      let node = pptx_child(Some(fill), key)
      if node is Some(_) &&
        (pptx_solid_color(node, ctx.theme) is None || !pptx_pattern_srgb_valid(node)) {
        ctx.warn_once("shape-pattern-color", "PPTX pattern fill omitted: unsupported explicit color")
        return
      }
    }
    let fg = pptx_pattern_color(
      pptx_child(Some(fill), "fgClr"),
      ctx.theme,
      0x000000ffU,
    )
    let bg = pptx_pattern_color(
      pptx_child(Some(fill), "bgClr"),
      ctx.theme,
      0xffffffffU,
    )
    ctx.writer.add_part("img", @raster.encode_png(8, 8, pptx_pct5_pixels(fg, bg)))
  } else {
    let rotate = pptx_attribute(fill.element, "rotWithShape", "1")
    if rotate == "0" || rotate == "false" {
      ctx.warn_once("shape-image-rotation", "PPTX image fill omitted: non-rotating image fills are unsupported")
      return
    }
    let stretch = pptx_child(Some(fill), "stretch")
    let rect = pptx_child(stretch, "fillRect")
    let src = pptx_child(Some(fill), "srcRect")
    let mut clipped = false
    for n in [rect, src] {
      match n {
        Some(value) =>
          for key in ["l", "t", "r", "b"] {
            if !pptx_zero_crop(pptx_attribute(value.element, key, "0")) {
              clipped = true
            }
          }
        None => ()
      }
    }
    let blip = pptx_child(Some(fill), "blip")
    if stretch is None ||
      pptx_child(Some(fill), "tile") is Some(_) ||
      clipped ||
      !pptx_children(blip).is_empty() {
      ctx.warn_once(
        "shape-image-mode", "PPTX image fill omitted: only unmodified stretch fills are supported",
      )
      return
    }
    let embed = match blip {
      Some(value) => pptx_attribute_any(value.element, "embed", "")
      None => ""
    }
    let target = match ctx.pptx_package.target(part, embed) {
      Some(rel) if !rel.external => rel.target
      _ => ""
    }
    if target == "" {
      ctx.warn_once(
        "shape-image-reference", "PPTX image fill omitted: missing or external image relationship",
      )
      return
    }
    if ctx.image_cache.get(target) is Some(cached) &&
      !cached.is_metafile &&
      (cached.bytes.has_prefix(b"\x89PNG\r\n\x1a\n") ||
        cached.bytes.has_prefix(b"\xff\xd8\xff")) &&
      pptx_shape_fill_media_framed(cached.bytes) {
      cached.hash
    } else {
      let bytes = ctx.pptx_package.read(target) catch { _ => b"" }
      if !bytes.has_prefix(b"\x89PNG\r\n\x1a\n") &&
        !bytes.has_prefix(b"\xff\xd8\xff") {
        ctx.warn_once(
          "shape-image-format", "PPTX image fill omitted: expected an embedded PNG or JPEG",
        )
        return
      }
      if !pptx_shape_fill_media_framed(bytes) {
        ctx.warn_once("shape-image-damaged", "PPTX image fill omitted: malformed or oversized embedded image framing")
        return
      }
      let hash = ctx.writer.add_part("img", bytes)
      ctx.image_cache[target] = {
        bytes,
        hash,
        png_size: pptx_png_size(bytes),
        is_metafile: false,
      }
      hash
    }
  }
  let image = object.add_image(image_hash)
  object.save()
  if rotation != 0.0 {
    let radians = rotation * 3.141592653589793 / 180.0
    let c = @math.cos(radians)
    let s = @math.sin(radians)
    object.transform(
      Float::from_double(c),
      Float::from_double(s),
      Float::from_double(-s),
      Float::from_double(c),
      Float::from_double(cx - c * cx + s * cy),
      Float::from_double(cy - s * cx - c * cy),
    )
  }
  let path_index = object.add_path(@core.Inline(path))
  if is_pattern {
    object.fill_paint(
      object.add_paint(@core.Pattern(image, 0, [0.75, 0.0, 0.0, 0.75, x, y])),
    )
    object.fill_path(path_index, 0)
  } else {
    object.clip_path(path_index, 0)
    object.image(
      image,
      Float::from_double(x),
      Float::from_double(y),
      Float::from_double(width),
      Float::from_double(height),
    )
  }
  object.restore()
}

///|
// DrawingML percentage is an integer, or a decimal with a percent suffix.
// Check lexical zero rather than floating-point conversion (no exponent/underflow).
fn pptx_zero_crop(raw : String) -> Bool {
  let text = raw.trim().to_owned()
  let percent = text.has_suffix("%")
  let end = text.length() - (if percent { 1 } else { 0 })
  let start = if text.has_prefix("+") || text.has_prefix("-") { 1 } else { 0 }
  let mut digits = 0
  let mut point = false
  for i in start..<end {
    if text[i] == '0' {
      digits += 1
    } else if text[i] == '.' && percent && !point {
      point = true
    } else {
      return false
    }
  }
  digits > 0
}

///|
fn pptx_pattern_srgb_valid(node : PptxXmlNode?) -> Bool {
  match pptx_child(node, "srgbClr") {
    None => true
    Some(color) => {
      let hex = pptx_attribute(color.element, "val", "")
      hex.length() == 6 && hex.to_array().all(c =>
        (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F'))
    }
  }
}
