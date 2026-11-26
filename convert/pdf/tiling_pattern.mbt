///|
fn pdf_tiling_pattern_stream(
  file : PdfFile,
  object : PdfObject,
) -> (PdfObject, Bytes) raise PdfStreamError {
  match object {
    PdfRef(number, _) => {
      let loaded = file.load(number, 0)
      match loaded.stream {
        Some(raw) => (loaded.value, raw)
        None => raise InvalidStream("PDF tiling pattern is not a stream")
      }
    }
    _ => raise InvalidStream("PDF tiling pattern is not a stream")
  }
}

///|
// Recognize a cell consisting of one transformed, opaque raster image.
fn pdf_raster_tile(
  file : PdfFile,
  resources : PdfObject,
  content : Bytes,
) -> (Array[Double], String, Bytes)? raise PdfStreamError {
  if content.length() > 1024 {
    return None
  }
  let lexer : ContentLexer = { data: content, pos: 0, }
  guard lexer.next(0) is Operator(b"q") else { return None }
  let matrix : Array[Double] = []
  for _ in 0..<6 {
    match lexer.next(0) {
      Operand(Integer(value)) => matrix.push(value.to_double())
      Operand(Real(value)) => matrix.push(value)
      _ => return None
    }
  }
  guard matrix.all(value => value.abs() <= 1000000.0) &&
    lexer.next(0) is Operator(b"cm") &&
    lexer.next(0) is Operand(Name(name)) &&
    lexer.next(0) is Operator(b"Do") &&
    lexer.next(0) is Operator(b"Q") &&
    lexer.next(0) is End else {
    return None
  }
  let images = file.page_deref(pdf_dict_get(resources, b"XObject"))
  guard pdf_dict_get(images, name) is Some(PdfRef(number, _)) else {
    return None
  }
  let image = file.load(number, 0)
  let dict = image.value
  guard file.page_deref(pdf_dict_get(dict, b"Subtype")) is PdfName(b"Image") &&
    file.page_num(pdf_dict_get(dict, b"BitsPerComponent")) == Some(8.0) &&
    [b"Decode", b"DecodeParms", b"SMask", b"Mask", b"ImageMask", b"OC"].all(key => {
      pdf_dict_get(dict, key) is None
    }) &&
    image.stream is Some(raw) &&
    raw.length() <= 65536 else {
    return None
  }
  let width = pdf_image_dimension(file, dict, b"Width", "width")
  let height = pdf_image_dimension(file, dict, b"Height", "height")
  if width > 64 || height > 64 {
    return None
  }
  let space = match file.page_deref(pdf_dict_get(dict, b"ColorSpace")) {
    PdfName(b"DeviceGray") => PdfGray
    PdfName(b"DeviceRGB") => PdfRGB
    _ => return None
  }
  match file.page_deref(pdf_dict_get(dict, b"Filter")) {
    PdfName(b"DCTDecode") if raw.length() >= 4 &&
      raw[0] == b'\xff' &&
      raw[1] == b'\xd8' &&
      pdf_image_pixel_size(raw) == Some((width, height)) =>
      Some((matrix, "image/jpeg", raw))
    PdfName(b"FlateDecode") | PdfNull => {
      let limit = (width * height * pdf_color_components(space)).to_int64()
      let (samples, codec) = pdf_decode_stream(
        raw,
        file.resolved_stream_filters(dict),
        limit,
        false,
        limit,
      )
      guard codec is None && samples.length().to_int64() == limit else {
        return None
      }
      let rgb = pdf_image_rgb_samples(width, height, space, samples)
      Some((matrix, "image/png", pdf_png_encode_rgb(width, height, rgb)))
    }
    _ => None
  }
}

///|
fn PdfGraphics::repeat_raster_tile(
  self : PdfGraphics,
  path_index : Int32,
  rule : Byte,
  matrix : (Double, Double, Double, Double, Double, Double),
  bbox : Array[Double],
  x_step : Double,
  y_step : Double,
  image_matrix : Array[Double],
  mime : String,
  data : Bytes,
) -> Unit raise PdfStreamError {
  let inverse = match pdf_matrix_inverse(self.emitted.matrix) {
    Some(value) => value
    None => raise InvalidStream("PDF pattern transform is singular")
  }
  let relative = pdf_matrix_mul(
    pdf_matrix_mul(matrix, self.initial_matrix),
    inverse,
  )
  let (a, b, c, d, e, f) = pdf_matrix_mul(
    (x_step / 32.0, 0.0, 0.0, y_step / 32.0, bbox[0], bbox[1]),
    relative,
  )
  // An SVG image viewport clips the image to the cell, including fractional
  // source pixels when the PDF draws the image larger than the cell.
  let encoded = @base64.encode(data[:])
  let (ia, ib, ic, id, ix, iy) = pdf_matrix_mul(
    pdf_image_flip_matrix(),
    (
      image_matrix[0],
      image_matrix[1],
      image_matrix[2],
      image_matrix[3],
      image_matrix[4],
      image_matrix[5],
    ),
  )
  let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"32\" height=\"32\" " +
    "viewBox=\"\{bbox[0]} \{bbox[1]} \{x_step} \{y_step}\" preserveAspectRatio=\"none\" overflow=\"hidden\">" +
    "<image width=\"1\" height=\"1\" preserveAspectRatio=\"none\" " +
    "transform=\"matrix(\{ia} \{ib} \{ic} \{id} \{ix} \{iy})\" href=\"data:\{mime};base64,\{encoded}\"/></svg>"
  let image = self.store_image(@utf8.encode(svg))
  let paint = self.object.add_paint(@core.Pattern(image, 0, [a, b, c, d, e, f]))
  self.sync_alpha(false)
  try {
    self.object.fill_paint(paint)
    self.object.fill_path(path_index, rule)
  } catch {
    _ => raise InvalidStream("PDF tiling pattern output failed")
  }
}

///|
// Paint a PatternType 1 cell at every tile position intersecting the filled
// path. Each tile is a clipped copy of the cell content, which keeps the
// converter independent of any rasterizer.
fn PdfGraphics::tiling_pattern_fill(
  self : PdfGraphics,
  path_index : Int32,
  rule : Byte,
  object : PdfObject,
  bounds : (Double, Double, Double, Double),
) -> Unit raise PdfStreamError {
  let file = match self.file {
    Some(value) => value
    None => raise InvalidStream("PDF tiling pattern resource missing")
  }
  if self.form_depth >= 16 {
    raise InvalidStream("PDF tiling pattern nesting limit")
  }
  let (dict, raw) = pdf_tiling_pattern_stream(file, object)
  let bbox = match pdf_form_numbers(file, dict, b"BBox", 4) {
    Some(values) => values
    None => raise InvalidStream("PDF tiling pattern BBox is missing")
  }
  let bbox_x0 = bbox[0]
  let bbox_y0 = bbox[1]
  let bbox_x1 = bbox[2]
  let bbox_y1 = bbox[3]
  if bbox_x1 <= bbox_x0 || bbox_y1 <= bbox_y0 {
    raise InvalidStream("PDF tiling pattern BBox is invalid")
  }
  let x_step = match file.page_num(pdf_dict_get(dict, b"XStep")) {
    Some(value) if value != 0.0 => value.abs()
    _ => raise InvalidStream("PDF tiling pattern XStep is invalid")
  }
  let y_step = match file.page_num(pdf_dict_get(dict, b"YStep")) {
    Some(value) if value != 0.0 => value.abs()
    _ => raise InvalidStream("PDF tiling pattern YStep is invalid")
  }
  let matrix = match pdf_form_numbers(file, dict, b"Matrix", 6) {
    Some(values) =>
      (values[0], values[1], values[2], values[3], values[4], values[5])
    None => (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
  }
  let paint_type = match file.page_num(pdf_dict_get(dict, b"PaintType")) {
    Some(value) => value.to_int()
    None => 1
  }
  let resources_object = file.page_deref(pdf_dict_get(dict, b"Resources"))
  let pattern_resources : PdfObject? = match resources_object {
    PdfDict(_) => Some(resources_object)
    _ => None
  }
  let (content, codec) = pdf_decode_stream(
    raw,
    file.resolved_stream_filters(dict),
    268435456L,
    false,
    268435456L,
  )
  if codec is Some(_) {
    raise InvalidStream("PDF tiling pattern content is encoded as an image")
  }
  let inverse = match pdf_matrix_inverse(matrix) {
    Some(value) => value
    None => raise InvalidStream("PDF tiling pattern matrix is singular")
  }
  let pattern_rect = pdf_transform_rect(inverse, bounds)
  let tx = (Double::floor((pattern_rect.0 - bbox_x1) / x_step) + 1.0) *
    x_step
  let mut ty = (Double::floor((pattern_rect.1 - bbox_y1) / y_step) + 1.0) *
    y_step
  let columns = ((pattern_rect.2 - bbox_x0 - tx) / x_step).ceil().max(0.0)
  let rows = ((pattern_rect.3 - bbox_y0 - ty) / y_step).ceil().max(0.0)
  if columns == 0.0 || rows == 0.0 {
    return
  }
  if columns * rows > 10000.0 {
    if paint_type == 1 &&
      x_step == bbox_x1 - bbox_x0 &&
      y_step == bbox_y1 - bbox_y0 &&
      pattern_resources is Some(resources) &&
      pdf_raster_tile(file, resources, content)
      is Some((image_matrix, mime, data)) {
      self.repeat_raster_tile(
        path_index, rule, matrix, bbox, x_step, y_step, image_matrix, mime, data,
      )
      return
    }
    raise InvalidStream("PDF tiling pattern has too many tiles")
  }
  let mut count = 0
  self.form_depth += 1
  let depth = self.stack.length()
  self.save()
  self.object.clip_path(path_index, rule) catch {
    _ => raise InvalidStream("PDF tiling pattern clip output failed")
  }
  while ty + bbox_y0 < pattern_rect.3 {
    let mut x = tx
    while x + bbox_x0 < pattern_rect.2 {
      count += 1
      if count > 10000 {
        raise InvalidStream("PDF tiling pattern has too many tiles")
      }
      let tile_depth = self.stack.length()
      self.save()
      self.transform(matrix)
      self.transform((1.0, 0.0, 0.0, 1.0, x, ty))
      self.object.clip_rect(
        Float::from_double(bbox_x0),
        Float::from_double(bbox_y0),
        Float::from_double(bbox_x1 - bbox_x0),
        Float::from_double(bbox_y1 - bbox_y0),
      )
      self.state.fill_pattern = None
      self.state.stroke_pattern = None
      if paint_type == 2 {
        self.state.fill_space = PdfRGB
        self.emitted.fill = None
      }
      let old_resources = self.resources
      match pattern_resources {
        Some(value) => self.resources = Some(value)
        None => ()
      }
      self.run_ops(content)
      self.finish_text()
      if self.mask_group_active && self.mask_group_level > tile_depth {
        self.close_mask_group()
      }
      self.resources = old_resources
      while self.stack.length() > tile_depth + 1 {
        self.restore()
      }
      self.restore()
      x += x_step
    }
    ty += y_step
  }
  while self.stack.length() > depth + 1 {
    self.restore()
  }
  self.restore()
  self.form_depth -= 1
}
