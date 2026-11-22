// The colored cell and its origin follow shibukawa/bdf a5e4d7a6
// vector/pdfbdf/paint.go. See licenses/Shibukawa-bdf.txt.

///|
priv struct PdfTile {
  pixels : PngPixels
  mut reference : Int32?
}

///|
priv struct PdfTilePattern {
  hash : String
  matrix : @render.Matrix
  name : String
  reference : Int32
}

///|
fn tile_operand(v : Double) -> Bool {
  if v.is_nan() ||
    v.is_inf() ||
    v.abs() > 1000000.0 ||
    (v != 0.0 && v.abs() < 0.000001) {
    return false
  }
  let text = num(v)
  !text.contains("e") && !text.contains("E")
}

///|
fn tile_rect_ok(r : (Double, Double, Double, Double)) -> Bool {
  let (x, y, w, h) = r
  w > 0.0 && h > 0.0 && [x, y, w, h, x + w, y + h].all(tile_operand)
}

///|
fn tile_rect_path(path : @core.Path) -> (Double, Double, Double, Double)? {
  let a = path.coordinates
  if path.verbs == b"\x05" && a.length() == 4 {
    let rect = (a[0], a[1], a[2], a[3])
    return if tile_rect_ok(rect) { Some(rect) } else { None }
  }
  if path.verbs != b"\x00\x01\x01\x01\x04" ||
    a.length() != 8 ||
    !a.all(tile_operand) {
    return None
  }
  let horizontal_first = a[1] == a[3] &&
    a[5] == a[7] &&
    a[0] == a[6] &&
    a[2] == a[4] &&
    a[0] != a[2] &&
    a[1] != a[5]
  let vertical_first = a[0] == a[2] &&
    a[4] == a[6] &&
    a[1] == a[7] &&
    a[3] == a[5] &&
    a[0] != a[4] &&
    a[1] != a[3]
  if !horizontal_first && !vertical_first {
    return None
  }
  let rect = (
    a[0].min(a[4]),
    a[1].min(a[5]),
    (a[0] - a[4]).abs(),
    (a[1] - a[5]).abs(),
  )
  if tile_rect_ok(rect) {
    Some(rect)
  } else {
    None
  }
}

///|
fn tile_axes(matrix : @render.Matrix) -> Bool {
  let (a, b, c, d, e, f) = matrix
  [a, b, c, d, e, f].all(tile_operand) &&
  (
    (b == 0.0 && c == 0.0 && a != 0.0 && d != 0.0) ||
    (a == 0.0 && d == 0.0 && b != 0.0 && c != 0.0)
  )
}

///|
fn tile_grid_safe(
  shape : @render.Matrix,
  cell : @render.Matrix,
  rect : (Double, Double, Double, Double),
  w : Int32,
  h : Int32,
) -> Bool {
  let (x, y, rw, rh) = rect
  let (left, top) = pdf_point(shape, x, y)
  let (right, bottom) = pdf_point(shape, x + rw, y + rh)
  let (a, b, c, d, ox, oy) = cell
  // At most one nonzero component per original axis. Account for page
  // rotation/reflection, not just the dimensions in local shape space.
  let step_x = a.abs() * w.to_double() + c.abs() * h.to_double()
  let step_y = b.abs() * w.to_double() + d.abs() * h.to_double()
  if ![left, right, top, bottom, ox, oy, step_x, step_y].all(tile_operand) ||
    step_x < 2.0 ||
    step_y < 2.0 {
    return false
  }
  // A conservative phase-independent coverage bound includes edge cells.
  let across = ((right - left).abs() / step_x).ceil() + 2.0
  let down = ((bottom - top).abs() / step_y).ceil() + 2.0
  across * down <= 2048.0
}

///|
fn read_pdf_tile(document : @core.Document, hash : String) -> PdfTile? {
  // A tile source is small PNG already compressed internally. Reject
  // compressed container parts before asking Document::part to inflate one.
  if document.manifest.parts.length() > 8192 || hash.length() != 32 {
    return None
  }
  let mut entry : @core.Part? = None
  for part in document.manifest.parts {
    if part.hash == hash {
      if entry is Some(_) {
        return None
      }
      entry = Some(part)
    }
  }
  guard entry is Some(part) else { return None }
  if part.kind != "img" ||
    part.encoding != "identity" ||
    part.length < 33 ||
    part.length > 256 * 1024 ||
    part.length != part.size {
    return None
  }
  let data = document.part(hash) catch { _ => return None }
  if data.length() != part.length ||
    !jpeg_prefix(data, 0, data.length(), b"\x89PNG\r\n\x1a\n") ||
    @core.sha256_hex(data).unsafe_substring(start=0, end=32) != hash ||
    png_u32(data, 8) != 13U ||
    data[12:16] != b"IHDR"[:] ||
    png_u32(data, 16) > 256U ||
    png_u32(data, 20) > 256U {
    return None
  }
  guard png_chunks(data) is Ok(png) else { return None }
  if (png.color != 0 && png.color != 2 && png.color != 6) ||
    png.transparency.length() != 0 {
    return None
  }
  guard png_pixels_from_chunks(png) is Ok(pixels) && pixels.alpha is None else {
    return None
  }
  Some({ pixels, reference: None, })
}

///|
fn PdfResources::get_tile(
  self : PdfResources,
  document : @core.Document,
  hash : String,
) -> PdfTile? {
  if self.tile_sources.get(hash) is Some(found) {
    return found
  }
  if self.tile_sources.length() >= 32 {
    return None
  }
  let tile = read_pdf_tile(document, hash)
  self.tile_sources[hash] = tile
  tile
}

///|
fn PdfResources::tile_pattern(
  self : PdfResources,
  hash : String,
  matrix : @render.Matrix,
  tile : PdfTile,
) -> String {
  for entry in self.tile_patterns {
    if entry.hash == hash && entry.matrix == matrix {
      return entry.name
    }
  }
  if self.tile_patterns.length() >= 128 {
    return ""
  }
  let pixels = tile.pixels
  let w = pixels.width.to_string()
  let h = pixels.height.to_string()
  let image_ref = match tile.reference {
    Some(reference) => reference
    None => {
      // The cell alone references this XObject. Never change IMAGE's global
      // XObject names, lookup, interpolation, warnings, or Flate stream bytes.
      let reference = self.writer.add_stream(
        "/Type /XObject /Subtype /Image /Width " +
        w +
        " /Height " +
        h +
        " /BitsPerComponent 8 /ColorSpace " +
        (if pixels.gray { "/DeviceGray" } else { "/DeviceRGB" }) +
        " /Filter /FlateDecode /Interpolate true",
        @png_zlib.compress(pixels.samples[:]),
      )
      tile.reference = Some(reference)
      reference
    }
  }
  let (a, b, c, d, e, f) = matrix
  let matrix_text = [a, b, c, d, e, f].map(pdf_decimal_operand).join(" ")
  let name = "Tile" + self.tile_patterns.length().to_string()
  let reference = self.writer.add_stream(
    "/Type /Pattern /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 " +
    w +
    " " +
    h +
    "] /XStep " +
    w +
    " /YStep " +
    h +
    " /Matrix [" +
    matrix_text +
    "] /Resources << /XObject << /Cell " +
    image_ref.to_string() +
    " 0 R >> >>",
    @utf8.encode("q\n" + w + " 0 0 -" + h + " 0 " + h + " cm\n/Cell Do\nQ\n"),
  )
  self.tile_patterns.push({ hash, matrix, name, reference, })
  name
}

///|
fn tile_fill_name(
  state : ContentState,
  resources : @core.ObjectResources,
  brush : @core.Paint,
  rect : (Double, Double, Double, Double)?,
) -> String {
  guard rect is Some(rect) &&
    brush is @core.Pattern(index, 0, values) &&
    state.gs.alpha == 1.0 &&
    state.gs.conic_transform_exact &&
    tile_axes(state.gs.matrix) &&
    tile_rect_ok(rect) &&
    values.length() == 6 &&
    values.all(tile_operand) &&
    values[0] > 0.0 &&
    values[1] == 0.0 &&
    values[2] == 0.0 &&
    values[3] > 0.0 &&
    index >= 0 &&
    index < resources.object.images.length() else {
    return ""
  }
  let matrix = pdf_mul(
    state.gs.matrix,
    (values[0], 0.0, 0.0, values[3], values[4], values[5]),
  )
  if !tile_axes(matrix) {
    return ""
  }
  let hash = resources.object.images[index]
  guard state.resources.get_tile(state.document, hash) is Some(tile) else {
    return ""
  }
  if !tile_grid_safe(
      state.gs.matrix,
      matrix,
      rect,
      tile.pixels.width,
      tile.pixels.height,
    ) {
    return ""
  }
  state.resources.tile_pattern(hash, matrix, tile)
}
