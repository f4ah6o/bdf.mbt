// Image placement follows shibukawa/bdf a5e4d7a6 vector/pdfbdf/image.go.
// See licenses/Shibukawa-bdf.txt. Unsupported raster formats are not decoded.

///|
priv struct PdfImage {
  name : String
  image_ref : Int32
  width : Double
  height : Double
}

///|
fn PdfResources::image_of(
  self : PdfResources,
  document : @core.Document,
  hash : String,
  smooth : Bool,
  warnings : Array[String],
  svg_box : (Double, Double)?,
) -> PdfImage? {
  if self.leaf_svg_sources.contains(hash) {
    if self.leaf_svg_image_of(hash, svg_box, smooth) is Some(svg) {
      return Some(svg)
    }
    if !self.image_cache.contains(hash) {
      self.image_cache[hash] = None
      warnings.push("image " + hash + " is omitted: only JPEG images are supported")
    }
    return None
  }
  if self.image_cache.get(hash) is Some(cached) {
    return cached
  }
  let data = document.part(hash) catch {
    _ => {
      self.image_cache[hash] = None
      warnings.push("image " + hash + " is missing")
      return None
    }
  }
  if self.leaf_svg_sources.length() < 16 && leaf_svg_input(document, hash, data) {
    self.leaf_svg_sources[hash] = LeafPending(data)
    if self.leaf_svg_image_of(hash, svg_box, smooth) is Some(svg) {
      return Some(svg)
    }
  }
  self.image_cache[hash] = None
  if jpeg_prefix(data, 0, data.length(), b"\x89PNG\r\n\x1a\n") {
    let name = "Im" + self.images.length().to_string()
    let image = match self.png_image(data, name, smooth) {
      Ok(image) => image
      Err(reason) => {
        warnings.push("image " + hash + " is omitted: " + reason)
        return None
      }
    }
    self.images.push(image)
    self.image_cache[hash] = Some(image)
    return Some(image)
  }
  let info = match jpeg_info(data) {
    Ok(info) => info
    Err(reason) => {
      warnings.push("image " + hash + " is omitted: " + reason)
      return None
    }
  }
  let name = "Im" + self.images.length().to_string()
  let cs = if info.components == 1 { "/DeviceGray" } else { "/DeviceRGB" }
  let interpolate = if smooth { " /Interpolate true" } else { "" }
  let decode = match info.color_transform {
    Some(value) =>
      " /DecodeParms << /ColorTransform " + value.to_string() + " >>"
    None => ""
  }
  let image_ref = self.writer.add_stream(
    "/Type /XObject /Subtype /Image /Width " +
    info.width.to_string() +
    " /Height " +
    info.height.to_string() +
    " /ColorSpace " +
    cs +
    " /BitsPerComponent 8 /Filter /DCTDecode" +
    interpolate +
    decode,
    data,
  )
  let image = {
    name,
    image_ref,
    width: info.width.to_double(),
    height: info.height.to_double(),
  }
  self.images.push(image)
  self.image_cache[hash] = Some(image)
  Some(image)
}

///|
fn pdf_finite(values : Array[Double]) -> Bool {
  values.all(v => !v.is_nan() && !v.is_inf())
}

///|
fn pdf_matrix_finite(m : @render.Matrix) -> Bool {
  let (a, b, c, d, e, f) = m
  pdf_finite([a, b, c, d, e, f])
}

///|
fn draw_image(
  state : ContentState,
  hash : String,
  source : (Double, Double, Double, Double)?,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  if !pdf_finite([x, y, w, h, state.gs.alpha]) ||
    !pdf_matrix_finite(state.gs.matrix) {
    state.warnings.push("an image with non-finite geometry or alpha is omitted")
    return
  }
  if w == 0.0 || h == 0.0 {
    return
  }
  if source is Some((sx, sy, sw, sh)) && !pdf_finite([sx, sy, sw, sh]) {
    state.warnings.push("an image with non-finite crop is omitted")
    return
  }
  let image = match
    state.resources.image_of(
      state.document,
      hash,
      state.gs.smooth,
      state.warnings,
      if source is None { leaf_svg_draw_box(state.gs, x, y, w, h) } else { None },
    ) {
    Some(i) => i
    None => return
  }
  let (fw, fh, fx, fy) = match source {
    None => (w, h, x, y)
    Some((sx, sy, sw, sh)) => {
      if sw == 0.0 || sh == 0.0 {
        return
      }
      (
        image.width * w / sw,
        image.height * h / sh,
        x - sx * w / sw,
        y - sy * h / sh,
      )
    }
  }
  if !pdf_finite([fw, fh, fx, fy, fy + fh]) {
    state.warnings.push("an image with overflowing placement is omitted")
    return
  }
  // The PDF image unit square is y-up; BDF image coordinates are y-down.
  // q/Q isolates clipping, alpha and placement without altering tracked state.
  state.op("q")
  if state.gs.alpha < 0.999 {
    state.op("/" + state.resources.alpha_gs(state.gs.alpha) + " gs")
  }
  if source != None {
    state.op(num(x) + " " + num(y) + " " + num(w) + " " + num(h) + " re W n")
  }
  state.op(
    num(fw) + " 0 0 " + num(-fh) + " " + num(fx) + " " + num(fy + fh) + " cm",
  )
  state.op("/" + image.name + " Do")
  state.op("Q")
}
