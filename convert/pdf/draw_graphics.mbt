///|
fn pdf_color_component(value : Double) -> UInt32 {
  (Double::min(1.0, Double::max(0.0, value)) * 255.0).round().to_uint()
}

///|
fn pdf_color(red : Double, green : Double, blue : Double) -> UInt32 {
  (pdf_color_component(red) << 24) |
  (pdf_color_component(green) << 16) |
  (pdf_color_component(blue) << 8) |
  255U
}

///|
fn PdfGraphics::end_path(
  self : PdfGraphics,
  fill : Bool,
  rule : Byte,
  stroke : Bool,
) -> Unit raise {
  match self.path.bounds {
    Some((x0, y0, x1, y1)) =>
      if fill || stroke || self.clip >= 0 {
        let entry : @core.Path = {
          verbs: Bytes::from_array(self.path.verbs),
          coordinates: self.path.coordinates.copy(),
        }
        let index = self.object.add_path(@core.Inline(entry))
        if fill {
          match self.state.fill_pattern {
            Some(name) => {
              self.pattern_fill(index, rule, name, (x0, y0, x1, y1))
              self.emitted.fill = None
            }
            None => {
              self.sync_fill()
              self.sync_alpha(false)
              self.object.fill_path(index, rule)
            }
          }
        }
        if stroke {
          match self.state.stroke_pattern {
            Some(_) =>
              raise InvalidStream("PDF stroke patterns are not supported yet")
            None => ()
          }
          self.sync_stroke()
          self.sync_alpha(true)
          self.object.stroke_path(index)
        }
        if self.clip >= 0 {
          self.object.clip_path(index, self.clip.to_byte()) catch {
            _ => raise InvalidStream("PDF clip output failed")
          }
        }
      }
    None => if self.clip >= 0 { self.object.clip_rect(0.0F, 0.0F, 0.0F, 0.0F) }
  }
  let old = self.path
  self.path = PdfDrawPath::new()
  self.path.current_x = old.current_x
  self.path.current_y = old.current_y
  self.path.start_x = old.start_x
  self.path.start_y = old.start_y
  self.clip = -1
}

///|
fn PdfGraphics::store_font(
  self : PdfGraphics,
  data : Bytes,
  hash~ : String? = None,
) -> String raise PdfStreamError {
  let hash = match hash {
    Some(value) => value
    None =>
      self.child_writer.add_part("font", data) catch {
        _ => raise InvalidStream("PDF font output failed")
      }
  }
  if !self.font_hashes.contains(hash) {
    self.font_hashes[hash] = true
    self.font_parts.push((hash, data))
  }
  hash
}

///|
fn PdfGraphics::store_image(
  self : PdfGraphics,
  data : Bytes,
  hash~ : String? = None,
  cache_key~ : Int64? = None,
) -> Int32 raise PdfStreamError {
  let hash = match hash {
    Some(value) => value
    None =>
      self.child_writer.add_part("img", data) catch {
        _ => raise InvalidStream("PDF image output failed")
      }
  }
  if cache_key is Some(num) && self.image_cache is Some(cache) {
    cache[num] = (hash, data)
  }
  if !self.image_hashes.contains(hash) {
    self.image_hashes[hash] = true
    self.images.push((hash, data))
  }
  self.object.add_image(hash)
}

///|
fn pdf_image_dimension(
  file : PdfFile,
  dict : PdfObject,
  key : Bytes,
  label : String,
) -> Int32 raise PdfStreamError {
  match file.page_num(pdf_dict_get(dict, key)) {
    Some(value) if value > 0.0 && value <= 65535.0 => value.to_int()
    _ => raise InvalidStream("PDF image " + label + " is missing")
  }
}

///|
fn pdf_image_flip_matrix() -> (Double, Double, Double, Double, Double, Double) {
  (1.0, 0.0, 0.0, -1.0, 0.0, 1.0)
}

///|
///|
/// The pixel size of a PNG or JPEG image stream. PDF images are passed to the
/// object unchanged when they are already compressed.
fn pdf_image_pixel_size(data : Bytes) -> (Int32, Int32)? {
  let n = data.length()
  if n >= 24 &&
    data[0] == b'\x89' &&
    data[1] == b'P' &&
    data[2] == b'N' &&
    data[3] == b'G' {
    let width = (data[16].to_int() << 24) |
      (data[17].to_int() << 16) |
      (data[18].to_int() << 8) |
      data[19].to_int()
    let height = (data[20].to_int() << 24) |
      (data[21].to_int() << 16) |
      (data[22].to_int() << 8) |
      data[23].to_int()
    return Some((width, height))
  }
  if n >= 4 && data[0] == b'\xff' && data[1] == b'\xd8' {
    let mut i = 2
    while i + 9 < n {
      if data[i] != b'\xff' {
        i += 1
        continue
      }
      let marker = data[i + 1].to_int()
      if marker == 0xd8 || marker == 0xd9 {
        i += 2
        continue
      }
      let length = (data[i + 2].to_int() << 8) | data[i + 3].to_int()
      if marker >= 0xc0 &&
        marker <= 0xcf &&
        marker != 0xc4 &&
        marker != 0xc8 &&
        marker != 0xcc {
        let height = (data[i + 5].to_int() << 8) | data[i + 6].to_int()
        let width = (data[i + 7].to_int() << 8) | data[i + 8].to_int()
        return Some((width, height))
      }
      if length < 2 {
        break
      }
      i += 2 + length
    }
  }
  None
}

///|
fn PdfGraphics::emit_image(
  self : PdfGraphics,
  data : Bytes,
  hash~ : String? = None,
  cache_key~ : Int64? = None,
) -> Unit raise PdfStreamError {
  let index = self.store_image(data, hash~, cache_key~)
  // The page transform flips Y for page space. PDF image samples start at the
  // top row, so flip the unit image square locally to keep row 0 at the top.
  let unsaved = self.unsaved
  self.save()
  defer self.restore()
  // save() is suppressed at the 1024-state limit, so restore() cannot pop the
  // local flip. Re-apply the self-inverse flip to keep the caller's CTM.
  let suppressed = self.unsaved > unsaved
  let flip = pdf_image_flip_matrix()
  self.transform(flip)
  // Disable smoothing only when a small image is scaled up more than twice
  // and does not ask for interpolation, as upstream does.
  match pdf_image_pixel_size(data) {
    Some((width, height)) =>
      if width > 0 && height > 0 {
        let (a, b, c, d, _, _) = self.state.matrix
        let device_width = Double::abs(a) + Double::abs(c)
        let device_height = Double::abs(b) + Double::abs(d)
        if device_width > width.to_double() * 2.0 ||
          device_height > height.to_double() * 2.0 {
          self.object.smoothing(false, 0)
        }
      }
    None => ()
  }
  self.object.image(index, 0.0F, 0.0F, 1.0F, 1.0F) catch {
    _ => {
      if suppressed {
        self.transform(flip)
      }
      raise InvalidStream("PDF image placement failed")
    }
  }
  if suppressed {
    self.transform(flip)
  }
}

///|
fn pdf_image_decode_samples(
  data : Bytes,
  space : PdfDeviceColorSpace,
  decode : Array[Double],
) -> Bytes {
  let components = pdf_color_components(space)
  if components <= 0 || decode.length() < components * 2 {
    return data
  }
  let out = @buffer.Buffer(size_hint=data.length())
  for i, byte in data {
    let component = i % components
    let low = decode[component * 2]
    let high = decode[component * 2 + 1]
    let value = low + byte.to_double() / 255.0 * (high - low)
    let mapped = Double::min(
      255.0,
      Double::max(0.0, value * 255.0),
    ).round().to_int().to_byte()
    out.write_byte(mapped)
  }
  out.to_bytes()
}

///|
// Image data keeps JPEG bytes as they are, decodes CCITT fax data, encodes
// 8-bit samples as PNG and turns 1-bit stencil masks into RGBA PNGs. Other
// codecs and sample formats need decoders that are not ported yet.
fn PdfGraphics::draw_image_data(
  self : PdfGraphics,
  width : Int32,
  height : Int32,
  bpc : Int32,
  space : PdfDeviceColorSpace?,
  is_mask : Bool,
  invert : Bool,
  data : Bytes,
  codec : Bytes?,
  ccitt : PdfCcittParams?,
  jbig2_globals : Bytes,
  cache_key~ : Int64? = None,
) -> Unit raise PdfStreamError {
  match codec {
    Some(b"DCTDecode") => {
      if is_mask {
        raise InvalidStream("PDF image masks cannot use JPEG data")
      }
      if data.length() < 2 || data[0] != b'\xff' || data[1] != b'\xd8' {
        raise InvalidStream("invalid PDF JPEG image")
      }
      self.emit_image(data, cache_key~)
    }
    Some(b"CCITTFaxDecode") => {
      if bpc != 1 {
        raise InvalidStream("PDF CCITT images must have one bit per component")
      }
      let params = match ccitt {
        Some(value) => value
        None => pdf_ccitt_default_params()
      }
      let bits = pdf_decode_ccitt(params, width, height, data)
      if is_mask {
        let rgba = pdf_ccitt_mask_rgba(
          width,
          height,
          bits,
          params.black_is1,
          invert,
          self.state.fill,
        )
        self.emit_image(pdf_png_encode_rgba(width, height, rgba))
      } else {
        match space {
          Some(PdfGray) => ()
          Some(_) =>
            raise InvalidStream("PDF CCITT images require a gray colour space")
          None => raise InvalidStream("PDF image color space is missing")
        }
        let rgb = pdf_ccitt_rgb(
          width,
          height,
          bits,
          params.black_is1,
          invert,
        )
        self.emit_image(pdf_png_encode_rgb(width, height, rgb), cache_key~)
      }
    }
    Some(b"JPXDecode") => {
      if is_mask {
        raise InvalidStream("PDF image masks cannot use JPEG 2000 data")
      }
      self.emit_image(pdf_jpx_png(data, space, invert), cache_key~)
    }
    Some(b"JBIG2Decode") => {
      if is_mask {
        let (jbig2_width, jbig2_height, jbig2_bits) = pdf_jbig2_decode_with_globals(
          data,
          jbig2_globals,
        )
        let rgba = pdf_image_mask_rgba(
          jbig2_width,
          jbig2_height,
          !invert,
          self.state.fill,
          jbig2_bits,
        )
        self.emit_image(
          pdf_png_encode_rgba(jbig2_width, jbig2_height, rgba),
        )
      } else {
        let (jbig2_width, jbig2_height, jbig2_rgb) = pdf_jbig2_rgb_with_globals(
          data,
          invert,
          jbig2_globals,
        )
        self.emit_image(
          pdf_png_encode_rgb(jbig2_width, jbig2_height, jbig2_rgb),
          cache_key~,
        )
      }
    }
    Some(_) => raise InvalidStream("unsupported PDF image filter")
    None =>
      if is_mask {
        if bpc != 1 {
          raise InvalidStream("PDF image masks must have one bit per pixel")
        }
        let rgba = pdf_image_mask_rgba(
          width,
          height,
          invert,
          self.state.fill,
          data,
        )
        self.emit_image(pdf_png_encode_rgba(width, height, rgba))
      } else {
        if bpc != 8 {
          raise InvalidStream(
            "PDF image bit depths other than 8 are not supported yet",
          )
        }
        let space = match space {
          Some(value) => value
          None => raise InvalidStream("PDF image color space is missing")
        }
        let rgb = pdf_image_rgb_samples(width, height, space, data)
        self.emit_image(pdf_png_encode_rgb(width, height, rgb), cache_key~)
      }
  }
}

///|
// Attach an encoded image and its mask through BDF group and mask commands,
// so JPEG data stays compressed instead of being decoded for compositing.
fn PdfGraphics::draw_encoded_masked_image(
  self : PdfGraphics,
  file : PdfFile,
  width : Int32,
  height : Int32,
  bpc : Int32,
  space : PdfDeviceColorSpace?,
  invert : Bool,
  data : Bytes,
  codec : Bytes?,
  soft_mask : PdfObject?,
  stencil_mask : PdfObject?,
  jbig2_globals : Bytes,
) -> Unit raise PdfStreamError {
  match codec {
    Some(b"DCTDecode") | Some(b"JPXDecode") | Some(b"JBIG2Decode") => ()
    Some(_) =>
      raise InvalidStream(
        "PDF image masks with encoded image data are not supported yet",
      )
    None => raise InvalidStream("PDF image masks with encoded image data are not supported yet")
  }
  // JPX and JBIG2 are decoded before compositing, so a colour-key /Mask can
  // become the image alpha without a second canvas pass.
  match stencil_mask {
    Some(PdfArray(values)) => {
      let colour_space = match space {
        Some(value) => value
        _ => raise InvalidStream("PDF colour-key mask needs a colour space")
      }
      let (mask_width, mask_height, rgb) = match codec {
        Some(b"JPXDecode") => pdf_jpx_rgb(data, space, invert)
        Some(b"JBIG2Decode") =>
          pdf_jbig2_rgb_with_globals(data, invert, jbig2_globals)
        _ =>
          raise InvalidStream(
            "PDF encoded images with colour-key masks are not supported for this codec",
          )
      }
      let key : Array[Double] = []
      for value in values {
        match file.page_num(Some(value)) {
          Some(number) => key.push(number)
          None => raise InvalidStream("invalid PDF colour key mask")
        }
      }
      let alpha = pdf_color_key_alpha_rgb(
        mask_width, mask_height, colour_space, rgb, key,
      )
      let rgba = pdf_rgb_to_rgba(rgb)
      let masked = pdf_apply_image_alpha(rgba, alpha)
      self.emit_image(pdf_png_encode_rgba(mask_width, mask_height, masked))
      return
    }
    _ => ()
  }
  self.object.group_begin(1.0F, 0, 0.0F, 0.0F, 1.0F, 1.0F)
  self.draw_image_data(
    width,
    height,
    bpc,
    space,
    false,
    invert,
    data,
    codec,
    None,
    jbig2_globals,
  )
  match soft_mask {
    Some(value) => {
      let mask = pdf_load_soft_mask(file, value)
      self.object.mask_begin(1, 0x000000ffU, b"")
      self.emit_image(
        pdf_png_encode_rgb(
          mask.width,
          mask.height,
          pdf_soft_mask_rgb(mask),
        ),
      )
      self.object.mask_end()
    }
    None =>
      match stencil_mask {
        Some(PdfArray(_)) =>
          raise InvalidStream(
            "PDF encoded images with colour-key masks are not supported yet",
          )
        Some(value) => {
          let mask = pdf_load_stencil_mask(file, value)
          self.object.mask_begin(0, 0U, b"")
          self.emit_image(
            pdf_png_encode_rgba(
              mask.width,
              mask.height,
              pdf_stencil_mask_rgba(mask),
            ),
          )
          self.object.mask_end()
        }
        None => raise InvalidStream("PDF image mask is missing")
      }
  }
  self.object.group_end()
}

///|
fn PdfGraphics::draw_image_xobject(
  self : PdfGraphics,
  file : PdfFile,
  dict : PdfObject,
  raw : Bytes,
  cache_key~ : Int64? = None,
) -> Unit raise PdfStreamError {
  let is_mask = match file.page_deref(pdf_dict_get(dict, b"ImageMask")) {
    PdfBool(value) => value
    _ => false
  }
  let effective_cache_key = if is_mask { None } else { cache_key }
  if effective_cache_key is Some(num) &&
    self.image_cache is Some(cache) &&
    cache.get(num) is Some((cached_hash, cached_data)) {
    self.emit_image(cached_data, hash=Some(cached_hash))
    return
  }
  let soft_mask = match pdf_dict_get(dict, b"SMask") {
    Some(PdfNull) | Some(PdfName(b"None")) | None => None
    Some(value) => Some(value)
  }
  let stencil_mask = match pdf_dict_get(dict, b"Mask") {
    Some(PdfNull) | Some(PdfName(b"None")) | None => None
    Some(value) => Some(value)
  }
  let decode : Array[Double] = match
    file.page_deref(pdf_dict_get(dict, b"Decode")) {
    PdfArray(values) =>
      values.map(fn(value) {
        match value {
          PdfInt(number) => number.to_double()
          PdfReal(number) => number
          _ => 0.0
        }
      })
    _ => []
  }
  let width = pdf_image_dimension(file, dict, b"Width", "width")
  let height = pdf_image_dimension(file, dict, b"Height", "height")
  let filters = file.resolved_stream_filters(dict)
  let ccitt_filter = pdf_ccitt_filter_index(filters) >= 0
  let bpc = match file.page_num(pdf_dict_get(dict, b"BitsPerComponent")) {
    Some(value) => value.to_int()
    None => if is_mask || ccitt_filter { 1 } else { 8 }
  }
  let space = if is_mask {
    None
  } else {
    match pdf_dict_get(dict, b"ColorSpace") {
      Some(value) => Some(file.resolve_device_color(value, 0))
      None => None
    }
  }
  let mut invert = !decode.is_empty() && decode[0] == 1.0
  let (decoded_data, codec) = pdf_decode_stream(
    raw,
    filters,
    1073741824L,
    false,
    1073741824L,
  )
  let mut data = decoded_data
  let ccitt = match codec {
    Some(b"CCITTFaxDecode") => Some(pdf_ccitt_params(file, dict))
    _ => None
  }
  let jbig2_globals = match codec {
    Some(b"JBIG2Decode") => pdf_jbig2_globals(file, dict)
    _ => b""
  }
  if !is_mask && !decode.is_empty() && bpc == 8 {
    match codec {
      None =>
        match space {
          Some(value) => {
            data = pdf_image_decode_samples(data, value, decode)
            invert = false
          }
          None => ()
        }
      _ => ()
    }
  }
  let has_attachment = match (soft_mask, stencil_mask) {
    (Some(_), _) | (_, Some(_)) => true
    _ => false
  }
  if !is_mask && has_attachment {
    let encoded = match codec {
      Some(_) => true
      None => false
    }
    if encoded {
      self.draw_encoded_masked_image(
        file,
        width,
        height,
        bpc,
        space,
        invert,
        data,
        codec,
        soft_mask,
        stencil_mask,
        jbig2_globals,
      )
      return
    }
    if bpc != 8 {
      raise InvalidStream(
        "PDF image masks with this bit depth are not supported yet",
      )
    }
    let space = match space {
      Some(value) => value
      None => raise InvalidStream("PDF image color space is missing")
    }
    let rgb = pdf_image_rgb_samples(width, height, space, data)
    let rgba = pdf_image_rgba_from_rgb(width, height, rgb)
    let masked = match soft_mask {
      Some(value) =>
        pdf_apply_image_mask(
          rgba,
          width,
          height,
          pdf_load_soft_mask(file, value),
        )
      None =>
        match stencil_mask {
          Some(PdfArray(values)) => {
            let key : Array[Double] = []
            for value in values {
              match file.page_num(Some(value)) {
                Some(number) => key.push(number)
                None => raise InvalidStream("invalid PDF colour key mask")
              }
            }
            pdf_apply_image_alpha(
              rgba,
              pdf_color_key_alpha(width, height, space, data, key),
            )
          }
          Some(value) =>
            pdf_apply_image_mask(
              rgba,
              width,
              height,
              pdf_load_stencil_mask(file, value),
            )
          None => raise InvalidStream("PDF image mask is missing")
        }
    }
    self.emit_image(
      pdf_png_encode_rgba(width, height, masked),
      cache_key=effective_cache_key,
    )
  } else {
    self.draw_image_data(
      width,
      height,
      bpc,
      space,
      is_mask,
      invert,
      data,
      codec,
      ccitt,
      jbig2_globals,
      cache_key=effective_cache_key,
    )
  }
}

///|
fn pdf_form_numbers(
  file : PdfFile,
  dict : PdfObject,
  key : Bytes,
  count : Int32,
) -> Array[Double]? raise PdfStreamError {
  match file.page_deref(pdf_dict_get(dict, key)) {
    PdfNull => None
    PdfArray(values) if values.length() == count => {
      let out : Array[Double] = []
      for value in values {
        match file.page_num(Some(value)) {
          Some(number) => out.push(number)
          None => raise InvalidStream("invalid PDF form array")
        }
      }
      Some(out)
    }
    _ => raise InvalidStream("invalid PDF form array")
  }
}

///|
fn PdfGraphics::draw_form_xobject(
  self : PdfGraphics,
  file : PdfFile,
  dict : PdfObject,
  raw : Bytes,
) -> Unit raise PdfStreamError {
  if self.form_depth >= 16 {
    raise InvalidStream("PDF form XObject nesting limit")
  }
  // Text drawn in a form cannot be assigned to the page's heading.
  if self.form_depth == 0 && self.heading_scopes.last() is Some((Some(value), _)) {
    self.rejected_headings[value.id] = true
  }
  if self.form_depth == 0 && self.list_scan is Some(scan) {
    scan.reject(scan.current())
  }
  if self.form_depth == 0 && self.table_scan is Some(table) {
    if table.decorating() { table.boundaries.invalid = true }
    table.boundaries.reject(table.boundaries.current())
    table.boundaries.reject(table.boundaries.output.active)
  }
  let group = match file.page_deref(pdf_dict_get(dict, b"Group")) {
    PdfNull => None
    PdfDict(_) => Some(file.page_deref(pdf_dict_get(dict, b"Group")))
    _ => raise InvalidStream("invalid PDF form group")
  }
  let group_style = match group {
    Some(value) => {
      match file.page_deref(pdf_dict_get(value, b"S")) {
        PdfName(b"Transparency") => ()
        _ => raise InvalidStream("unsupported PDF form group")
      }
      let alpha = match file.page_num(pdf_dict_get(value, b"ca")) {
        Some(number) => Double::min(1.0, Double::max(0.0, number))
        None => 1.0
      }
      let blend = match file.page_deref(pdf_dict_get(value, b"BM")) {
        PdfName(name) => pdf_blend_mode(name)
        PdfArray(values) if !values.is_empty() =>
          match file.page_deref(Some(values[0])) {
            PdfName(name) => pdf_blend_mode(name)
            _ => 0
          }
        _ => 0
      }
      Some((alpha, blend))
    }
    None => None
  }
  let matrix = pdf_form_numbers(file, dict, b"Matrix", 6)
  let bbox = pdf_form_numbers(file, dict, b"BBox", 4)
  let identity = (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
  let placed_matrix = match matrix {
    Some(values) =>
      (values[0], values[1], values[2], values[3], values[4], values[5])
    None => identity
  }
  let group_bounds = match group_style {
    Some(_) =>
      match bbox {
        Some(values) =>
          Some(
            pdf_transform_rect(
              placed_matrix,
              (values[0], values[1], values[2], values[3]),
            ),
          )
        None => None
      }
    None => None
  }
  let (content, codec) = pdf_decode_stream(
    raw,
    file.resolved_stream_filters(dict),
    1073741824L,
    false,
    1073741824L,
  )
  match codec {
    Some(_) => raise InvalidStream("unsupported PDF form stream filter")
    None => ()
  }
  // Forms have their own marked-content context in the pinned interpreter.
  // This renderer re-enters the same instance, so isolate only that context.
  self.flush_text()
  let old_actual = self.actual_text
  let old_marked = self.marked_content
  let old_hidden = self.hidden
  let old_initial_matrix = self.initial_matrix
  self.actual_text = None
  self.marked_content = []
  self.hidden = 0
  let old_resources = self.resources
  match pdf_dict_get(dict, b"Resources") {
    Some(value) => self.resources = Some(file.page_deref(Some(value)))
    None => ()
  }
  defer {
    self.form_depth -= 1
    self.resources = old_resources
    self.actual_text = old_actual
    self.marked_content = old_marked
    self.hidden = old_hidden
    self.initial_matrix = old_initial_matrix
  }
  self.form_depth += 1
  let depth = self.stack.length()
  self.save()
  let mut grouped = false
  match (group_style, group_bounds) {
    (Some((alpha, blend)), Some((x, y, width, height))) => {
      self.object.group_begin(
        Float::from_double(alpha),
        blend,
        Float::from_double(x),
        Float::from_double(y),
        Float::from_double(width),
        Float::from_double(height),
      )
      grouped = true
    }
    _ => ()
  }
  match matrix {
    Some(values) =>
      self.transform(
        (values[0], values[1], values[2], values[3], values[4], values[5]),
      )
    None => ()
  }
  self.initial_matrix = self.emitted.matrix
  match bbox {
    Some(values) => {
      let width = values[2] - values[0]
      let height = values[3] - values[1]
      if width > 0.0 && height > 0.0 {
        self.object.clip_rect(
          Float::from_double(values[0]),
          Float::from_double(values[1]),
          Float::from_double(width),
          Float::from_double(height),
        )
      }
    }
    None => ()
  }
  self.run_ops(content)
  self.finish_text()
  if self.mask_group_active && self.mask_group_level > depth {
    self.close_mask_group()
  }
  while self.stack.length() > depth + 1 {
    self.restore()
  }
  if grouped {
    self.object.group_end()
  }
  self.restore()
}

///|
fn PdfGraphics::draw_xobject(
  self : PdfGraphics,
  name : Bytes,
) -> Unit raise PdfStreamError {
  let file = match self.file {
    Some(value) => value
    None => raise InvalidStream("PDF XObject resource missing")
  }
  let resources = match self.resources {
    Some(value) => value
    None => raise InvalidStream("PDF XObject resource missing")
  }
  let xobjects = file.page_deref(pdf_dict_get(resources, b"XObject"))
  let reference = match pdf_dict_get(xobjects, name) {
    Some(value) => value
    None => raise InvalidStream("PDF XObject is missing")
  }
  let cache_key : Int64? = match reference {
    PdfRef(number, _) => Some(number)
    _ => None
  }
  let loaded = match reference {
    PdfRef(number, _) => file.load(number, 0)
    _ => { value: reference, stream: None, }
  }
  let subtype = file.page_deref(pdf_dict_get(loaded.value, b"Subtype"))
  if (subtype is PdfName(b"Image") || subtype is PdfName(b"Form")) &&
    pdf_dict_get(loaded.value, b"OC") is Some(oc) &&
    !pdf_oc_visible(file, self.optional_content, oc) {
    return
  }
  match subtype {
    PdfName(b"Image") => {
      let raw = match loaded.stream {
        Some(value) => value
        None => raise InvalidStream("PDF image stream is missing")
      }
      self.draw_image_xobject(file, loaded.value, raw, cache_key~) catch {
        InvalidStream(message) => self.warnings.push("image: " + message)
        _ => self.warnings.push("image: the image could not be decoded")
      }
    }
    PdfName(b"Form") => {
      let raw = match loaded.stream {
        Some(value) => value
        None => raise InvalidStream("PDF form stream is missing")
      }
      self.draw_form_xobject(file, loaded.value, raw)
    }
    _ => raise InvalidStream("unsupported PDF XObject")
  }
}

///|
fn PdfGraphics::execute(
  self : PdfGraphics,
  operator : Bytes,
  args : Array[ContentValue],
) -> Unit raise PdfStreamError {
  match operator {
    b"BX" => {
      self.compatibility += 1
      return
    }
    b"EX" => {
      if self.compatibility > 0 {
        self.compatibility -= 1
      }
      return
    }
    b"BDC" => {
      let count = args.length()
      if count >= 2 {
        let property = Some(args[count - 1])
        let inherited_actual = self.actual_text is Some(_)
        self.begin_marked_content(property)
        let tag = args[count - 2]
        self.begin_heading_scope(tag, property)
        if self.form_depth == 0 && self.table_scan is Some(table) {
          if count != 2 || !(tag is Name(_)) { table.boundaries.invalid = true }
          table.begin(tag, property, self.hidden > 0, inherited_actual, self.actual_text is Some(_))
        }
        if self.form_depth == 0 && self.list_scan is Some(scan) {
          if count != 2 || !(tag is Name(_)) { scan.invalid = true }
          scan.begin(tag, property, self.hidden > 0, inherited_actual)
        }
      }
      return
    }
    b"BMC" => {
      if args.length() >= 1 {
        self.begin_marked_content(None)
        let tag = args[args.length() - 1]
        self.begin_heading_scope(tag, None)
        if self.form_depth == 0 && self.table_scan is Some(table) {
          if args.length() != 1 || !(tag is Name(_)) { table.boundaries.invalid = true }
          table.begin(tag, None, self.hidden > 0, false, self.actual_text is Some(_))
        }
        if self.form_depth == 0 && self.list_scan is Some(scan) {
          if args.length() != 1 || !(tag is Name(_)) { scan.invalid = true }
          scan.begin(tag, None, self.hidden > 0, false)
        }
      }
      return
    }
    b"EMC" => {
      if self.form_depth == 0 && self.table_scan is Some(table) { table.end() }
      if self.form_depth == 0 && self.list_scan is Some(scan) {
        if scan.scopes.pop() is None { scan.invalid = true }
      }
      if self.marked_content.pop() is Some(frame) {
        if frame.hidden { self.hidden -= 1 }
        self.actual_text = frame.outer
        if self.form_depth == 0 && !self.headings.is_empty() {
          ignore(self.heading_scopes.pop())
        }
      }
      return
    }
    b"MP" | b"DP" => return
    b"d0" | b"d1" => return
    _ => ()
  }
  if self.hidden > 0 {
    return
  }
  if operator != b"Q" && operator != b"gs" && operator != b"q" {
    self.ensure_mask_group()
  }
  if self.text_operator(operator, args) {
    return
  }
  if self.text.state.in_text {
    match operator {
      b"gs"
      | b"Do"
      | b"sh"
      | b"SC"
      | b"SCN"
      | b"sc"
      | b"scn"
      | b"g"
      | b"G"
      | b"rg"
      | b"RG"
      | b"k"
      | b"K" => self.flush_text()
      b"CS" | b"cs" | b"w" | b"J" | b"j" | b"M" | b"d" | b"ri" | b"i" => ()
      b"q" | b"Q" | b"cm" => ()
      _ =>
        if self.compatibility == 0 {
          raise InvalidStream(
            "unsupported operator in PDF text object: " +
            @utf8.decode_lossy(operator[:]),
          )
        }
    }
  }
  if self.path.execute(operator, args) {
    return
  }
  let n = args.length()
  match operator {
    b"gs" =>
      if n >= 1 {
        match args[n - 1] {
          Name(name) => {
            self.close_mask_group()
            self.apply_ext_state(name)
          }
          _ => ()
        }
      }
    b"Do" =>
      if n >= 1 {
        match args[n - 1] {
          Name(name) => {
            let saved_in_text = self.text.state.in_text
            self.text.state.in_text = false
            self.draw_xobject(name)
            self.text.state.in_text = saved_in_text
          }
          _ => ()
        }
      }
    b"sh" =>
      if n >= 1 {
        match args[n - 1] {
          Name(name) => {
            let saved_in_text = self.text.state.in_text
            self.text.state.in_text = false
            self.paint_shading(name)
            self.text.state.in_text = saved_in_text
          }
          _ => ()
        }
      }
    b"q" => self.save()
    b"Q" => {
      if self.mask_group_active && self.stack.length() == self.mask_group_level {
        self.close_mask_group()
      }
      self.restore()
    }
    b"cm" =>
      if n >= 6 {
        self.transform(
          (
            pdf_draw_number(args, n - 6),
            pdf_draw_number(args, n - 5),
            pdf_draw_number(args, n - 4),
            pdf_draw_number(args, n - 3),
            pdf_draw_number(args, n - 2),
            pdf_draw_number(args, n - 1),
          ),
        )
      }
    b"w" => self.state.width = pdf_draw_number(args, n - 1)
    b"J" =>
      self.state.cap = Double::min(
          2.0,
          Double::max(0.0, pdf_draw_number(args, n - 1)),
        )
        .to_int()
        .to_byte()
    b"j" =>
      self.state.join = Double::min(
          2.0,
          Double::max(0.0, pdf_draw_number(args, n - 1)),
        )
        .to_int()
        .to_byte()
    b"M" => self.state.miter = pdf_draw_number(args, n - 1)
    b"d" =>
      if n >= 2 {
        self.state.dash = match args[n - 2] {
          ArrayValue(values) =>
            values.map(fn(value) { pdf_draw_number([value], 0) })
          _ => []
        }
        self.state.phase = pdf_draw_number(args, n - 1)
      }
    b"g" | b"G" => {
      let value = pdf_draw_number(args, n - 1)
      let color = pdf_color(value, value, value)
      if operator == b"G" {
        self.state.stroke = color
        self.state.stroke_space = PdfGray
        self.state.stroke_pattern = None
      } else {
        self.state.fill = color
        self.state.fill_space = PdfGray
        self.state.fill_pattern = None
      }
    }
    b"rg" | b"RG" =>
      if n >= 3 {
        let color = pdf_color(
          pdf_draw_number(args, n - 3),
          pdf_draw_number(args, n - 2),
          pdf_draw_number(args, n - 1),
        )
        if operator == b"RG" {
          self.state.stroke = color
          self.state.stroke_space = PdfRGB
          self.state.stroke_pattern = None
        } else {
          self.state.fill = color
          self.state.fill_space = PdfRGB
          self.state.fill_pattern = None
        }
      }
    b"k" | b"K" =>
      if n >= 4 {
        let c = Double::min(1.0, Double::max(0.0, pdf_draw_number(args, n - 4)))
        let m = Double::min(1.0, Double::max(0.0, pdf_draw_number(args, n - 3)))
        let y = Double::min(1.0, Double::max(0.0, pdf_draw_number(args, n - 2)))
        let k = Double::min(1.0, Double::max(0.0, pdf_draw_number(args, n - 1)))
        let color = pdf_color(
          (1.0 - c) * (1.0 - k),
          (1.0 - m) * (1.0 - k),
          (1.0 - y) * (1.0 - k),
        )
        if operator == b"K" {
          self.state.stroke = color
          self.state.stroke_space = PdfCMYK
          self.state.stroke_pattern = None
        } else {
          self.state.fill = color
          self.state.fill_space = PdfCMYK
          self.state.fill_pattern = None
        }
      }
    b"CS" | b"cs" =>
      if n >= 1 {
        let space = self.resolve_color_space(args[n - 1])
        if operator == b"CS" {
          self.state.stroke_space = space
          self.state.stroke = 0x000000ffU
          self.state.stroke_pattern = None
        } else {
          self.state.fill_space = space
          self.state.fill = 0x000000ffU
          self.state.fill_pattern = None
        }
      }
    b"SC" | b"SCN" | b"sc" | b"scn" => {
      let stroke = operator == b"SC" || operator == b"SCN"
      let space = if stroke {
        self.state.stroke_space
      } else {
        self.state.fill_space
      }
      let values : Array[Double] = []
      let mut pattern : Bytes? = None
      for arg in args {
        match arg {
          Integer(value) => values.push(value.to_double())
          Real(value) => values.push(value)
          Name(name) => pattern = Some(name)
          _ => ()
        }
      }
      match pattern {
        Some(name) => {
          match space {
            PdfPattern => ()
            _ =>
              raise InvalidStream(
                "PDF pattern used outside a Pattern colour space",
              )
          }
          if stroke {
            self.state.stroke_pattern = Some(name)
          } else {
            self.state.fill_pattern = Some(name)
          }
        }
        None => {
          match space {
            PdfPattern =>
              raise InvalidStream(
                "PDF Pattern colour space requires a pattern name",
              )
            _ => ()
          }
          let color = pdf_device_color(space, values)
          if stroke {
            self.state.stroke = color
            self.state.stroke_pattern = None
          } else {
            self.state.fill = color
            self.state.fill_pattern = None
          }
        }
      }
    }
    b"W" => self.clip = 0
    b"W*" => self.clip = 1
    b"S" =>
      self.end_path(false, 0, true) catch {
        InvalidStream(message) => raise InvalidStream(message)
        _ => raise InvalidStream("PDF path output failed")
      }
    b"s" => {
      self.path.close()
      self.end_path(false, 0, true) catch {
        InvalidStream(message) => raise InvalidStream(message)
        _ => raise InvalidStream("PDF path output failed")
      }
    }
    b"f" | b"F" =>
      self.end_path(true, 0, false) catch {
        InvalidStream(message) => raise InvalidStream(message)
        _ => raise InvalidStream("PDF path output failed")
      }
    b"f*" =>
      self.end_path(true, 1, false) catch {
        InvalidStream(message) => raise InvalidStream(message)
        _ => raise InvalidStream("PDF path output failed")
      }
    b"B" =>
      self.end_path(true, 0, true) catch {
        InvalidStream(message) => raise InvalidStream(message)
        _ => raise InvalidStream("PDF path output failed")
      }
    b"B*" =>
      self.end_path(true, 1, true) catch {
        InvalidStream(message) => raise InvalidStream(message)
        _ => raise InvalidStream("PDF path output failed")
      }
    b"b" => {
      self.path.close()
      self.end_path(true, 0, true) catch {
        InvalidStream(message) => raise InvalidStream(message)
        _ => raise InvalidStream("PDF path output failed")
      }
    }
    b"b*" => {
      self.path.close()
      self.end_path(true, 1, true) catch {
        InvalidStream(message) => raise InvalidStream(message)
        _ => raise InvalidStream("PDF path output failed")
      }
    }
    b"n" =>
      self.end_path(false, 0, false) catch {
        InvalidStream(message) => raise InvalidStream(message)
        _ => raise InvalidStream("PDF path output failed")
      }
    b"ri" | b"i" => ()
    _ =>
      if self.compatibility == 0 {
        raise InvalidStream(
          "unsupported PDF graphics operator: " +
          @utf8.decode_lossy(operator[:]),
        )
      }
  }
}

///|
fn PdfGraphics::run_ops(
  self : PdfGraphics,
  content : Bytes,
) -> Unit raise PdfStreamError {
  let lexer : ContentLexer = { data: content, pos: 0, }
  let args : Array[ContentValue] = []
  while true {
    match lexer.next(0) {
      End => break
      Operand(value) => {
        args.push(value)
        if args.length() > 64 {
          ignore(args.remove(0))
        }
      }
      Operator(op) => {
        if self.form_depth == 0 && self.table_scan is Some(table) {
          table.step(op)
          if op == b"BI" {
            table.boundaries.reject(table.boundaries.current())
            table.boundaries.reject(table.boundaries.output.active)
          }
        }
        if op == b"BI" {
          if self.form_depth == 0 && self.list_scan is Some(scan) {
            scan.invalid = true
          }
          self.inline_image(lexer)
        } else {
          self.execute(op, args)
        }
        args.clear()
      }
    }
  }
}

///|
fn PdfGraphics::run(
  self : PdfGraphics,
  content : Bytes,
) -> Unit raise PdfStreamError {
  self.run_ops(content)
  self.finish_text()
  self.close_mask_group()
  while !self.stack.is_empty() {
    self.restore()
  }
}

///|
// Render supported page graphics and text, including child objects.
// Unsupported operators still fail rather than producing incomplete output.
fn PdfFile::graphics_page_parts(
  self : PdfFile,
  page : PdfPageLeaf,
  which : String,
  link_targets~ : PdfLinkTargets? = None,
  headings~ : Map[Int64, PdfHeading] = {},
  lists~ : Map[Int64, PdfListTarget] = {},
  table~ : PdfTablePlan? = None,
  image_cache~ : Map[Int64, (String, Bytes)]? = None,
) -> (
  PdfPageGeometry,
  Bytes,
  Array[Bytes],
  Array[String],
  Array[(String, Bytes)],
  Array[(String, Bytes)],
  Array[String],
  Array[PdfListMark],
  Array[PdfTableMark],
) raise PdfStreamError {
  match page.error {
    Some(message) => raise InvalidStream(message)
    None => ()
  }
  let geometry = self.page_geometry(page, which)
  let content = self.page_content(page.dict)
  let optional_content = pdf_optional_content(self)
  fn run_page(
    admitted : Map[Int64, PdfHeading],
  ) -> PdfGraphics raise PdfStreamError {
    let graphics = PdfGraphics::new(
      geometry.width,
      geometry.height,
      geometry.matrix,
      file=Some(self),
      resources=page.attrs.resources,
      optional_content~,
      image_cache~,
    )
    graphics.headings = admitted
    if !lists.is_empty() && content.length() <= 8388608 {
      let scan = PdfListScan::new(lists)
      for mcid, target in lists {
        if headings.contains(mcid) { scan.reject(Some(target)) }
      }
      graphics.list_scan = Some(scan)
    }
    if table is Some(plan) && content.length() <= 2097152 {
      let scan = PdfTableScan::new(plan)
      for mcid, target in plan.targets {
        if headings.contains(mcid) || lists.contains(mcid) { scan.boundaries.reject(Some(target)) }
      }
      graphics.table_scan = Some(scan)
    }
    graphics.run(content)
    graphics
  }

  let admitted = pdf_heading_preflight(content, headings)
  let mut graphics = run_page(admitted)
  if !graphics.rejected_headings.is_empty() {
    // Use the same plain-output fallback for interrupted, mixed or
    // out-of-order headings, before any of their MARKs are written.
    let remaining : Map[Int64, PdfHeading] = {}
    for mcid, heading in admitted {
      if !graphics.rejected_headings.contains(heading.id) {
        remaining[mcid] = heading
      }
    }
    graphics = run_page(remaining)
    if !graphics.rejected_headings.is_empty() {
      // If removing tags changes run boundaries, keep a bounded fallback.
      graphics = run_page({})
    }
  }
  let list_marks = match graphics.list_scan {
    Some(scan) => scan.finish(graphics.object.ops.length())
    None => []
  }
  let table_marks = match graphics.table_scan {
    Some(scan) => scan.finish(graphics.object.ops.length())
    None => []
  }
  graphics.draw_annotations(page.dict, geometry.matrix, link_targets~)
  let encoded = graphics.object.encode() catch {
    _ => raise InvalidStream("PDF graphics output failed")
  }
  let identities : Array[String] = Array::make(graphics.font_refs.length(), "")
  for key, index in graphics.font_refs {
    if index < 0 || index >= identities.length() {
      raise InvalidStream("invalid PDF font identity table")
    }
    let mut identity = if key == 0 { "default" } else { "local:\{key}" }
    for reference, cached in graphics.fonts {
      let (number, generation) = reference
      let (_, local_key) = cached
      if local_key == key {
        identity = "ref:\{number}:\{generation}"
      }
    }
    identities[index] = identity
  }
  (
    geometry,
    encoded,
    graphics.children,
    identities,
    graphics.images,
    graphics.font_parts,
    graphics.warnings,
    list_marks,
    table_marks,
  )
}

///|
fn PdfFile::graphics_page(
  self : PdfFile,
  page : PdfPageLeaf,
  which : String,
) -> (PdfPageGeometry, Bytes) raise PdfStreamError {
  let (geometry, encoded, children, _, images, fonts, _, _, _) = self.graphics_page_parts(
    page, which,
  )
  if !children.is_empty() || !images.is_empty() || !fonts.is_empty() {
    raise InvalidStream(
      "PDF page contains child objects and requires document context",
    )
  }
  (geometry, encoded)
}
