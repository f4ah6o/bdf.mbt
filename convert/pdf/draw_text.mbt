///|
// Text block and accumulated simple-font run.
priv struct PdfVerticalGlyph {
  draw : String
  offset : Double
  x : Double
  y : Double
  advance : Double
  along : Double
  turn : Bool
}

///|
priv struct PdfLimitedText {
  state : PdfTextState
  mut draw : StringBuilder
  mut actual : StringBuilder
  mut advance : Double
  mut run_start : Double
  mut run_heading : PdfHeading?
  mut open : Bool
  mut open_base : (Double, Double, Double, Double, Double, Double)
  mut open_scale : Double
  mut open_rise : Double
  mut saved_matrix : (Double, Double, Double, Double, Double, Double)
  mut saved_emitted : PdfEmittedState?
  vertical_glyphs : Array[PdfVerticalGlyph]
  mut vertical_text : StringBuilder
  mut vertical_x : Double
  mut vertical_y : Double
  mut vertical_size : Double
  mut has_run : Bool
  mut alt : Bool
}

///|
fn PdfLimitedText::new() -> PdfLimitedText {
  {
    state: PdfTextState::new(),
    draw: StringBuilder(),
    actual: StringBuilder(),
    advance: 0.0,
    run_start: 0.0,
    run_heading: None,
    open: false,
    open_base: (0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
    open_scale: 1.0,
    open_rise: 0.0,
    saved_matrix: (0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
    saved_emitted: None,
    vertical_glyphs: [],
    vertical_text: StringBuilder(),
    vertical_x: 0.0,
    vertical_y: 0.0,
    vertical_size: 0.0,
    has_run: false,
    alt: false,
  }
}

///|
fn pdf_default_simple_font() -> PdfSimpleFont {
  {
    encoding: { base: pdf_standard_encoding, differences: Map([]), },
    to_unicode: None,
    first: 0,
    widths: [],
    missing_width: 0.0,
    family: "sans-serif",
    weight: 400,
    style: 0,
    used_nul: false,
    composite: false,
    composite_map: None,
    cid_widths: Map([]),
    default_width: 1000.0,
    vertical_metrics: Map([]),
    default_vertical: (880.0, -1000.0),
    collection: "",
    embedded: None,
    embedded_hash: None,
    fallback: false,
    permission_warning: None,
    type3: false,
    char_procs: PdfNull,
    font_matrix: (0.001, 0.0, 0.0, 0.001, 0.0, 0.0),
    font_bbox: (0.0, 0.0, 0.0, 0.0),
    font_resources: PdfNull,
  }
}

///|
fn PdfFile::default_simple_font(self : PdfFile) -> PdfSimpleFont {
  match self.default_font {
    Some(font) => font
    None => {
      let font = pdf_default_simple_font()
      self.default_font = Some(font)
      font
    }
  }
}

///|
fn PdfGraphics::simple_font_resource(
  self : PdfGraphics,
  file : PdfFile,
  object : PdfObject,
) -> (PdfSimpleFont, Int32) raise PdfStreamError {
  match object {
    PdfRef(number, generation) =>
      match self.fonts.get((number, generation)) {
        Some(cached) => cached
        None => {
          let font = file.simple_font(object)
          if font.embedded is None { self.warn_font_permission(font) }
          if font.fallback {
            let warning = "PDF font " +
              font.family +
              ": unsupported embedded font program; using a system font"
            if !self.warnings.contains(warning) {
              self.warnings.push(warning)
            }
          }
          let key = self.next_font_key
          self.next_font_key += 1
          self.fonts[(number, generation)] = (font, key)
          (font, key)
        }
      }
    _ => {
      let font = file.simple_font(object)
      if font.embedded is None { self.warn_font_permission(font) }
      let key = self.next_font_key
      self.next_font_key += 1
      (font, key)
    }
  }
}

///|
fn PdfGraphics::select_simple_font(
  self : PdfGraphics,
  name : Bytes,
  size : Double,
) -> Unit raise PdfStreamError {
  let (font, key) = match self.file {
    Some(file) => {
      let resources = file.page_deref(self.resources)
      let fonts = file.page_deref(pdf_dict_get(resources, b"Font"))
      match pdf_dict_get(fonts, name) {
        Some(object) => self.simple_font_resource(file, object)
        None => (self.default_font, 0)
      }
    }
    None => (self.default_font, 0)
  }
  self.state.font = Some(font)
  self.state.font_key = key
  self.state.font_size = size
}

///|
fn PdfGraphics::close_text_block(self : PdfGraphics) -> Unit {
  let text = self.text
  if text.open {
    self.object.restore()
    self.state.matrix = text.saved_matrix
    match text.saved_emitted {
      Some(emitted) => self.emitted = emitted
      None => ()
    }
    text.open = false
    text.saved_emitted = None
  }
}

///|
fn PdfGraphics::open_text_block(self : PdfGraphics) -> Unit {
  let text = self.text
  if text.open &&
    text.open_base == text.state.base &&
    text.open_scale == text.state.horizontal_scale &&
    text.open_rise == text.state.rise {
    return
  }
  self.close_text_block()
  text.saved_matrix = self.state.matrix
  text.saved_emitted = Some(self.emitted.copy())
  self.object.save()
  if text.state.base != (1.0, 0.0, 0.0, 1.0, 0.0, 0.0) {
    self.transform(text.state.base)
  }
  if text.state.horizontal_scale != 1.0 || text.state.rise != 0.0 {
    self.transform(
      (text.state.horizontal_scale, 0.0, 0.0, 1.0, 0.0, text.state.rise),
    )
  }
  self.transform((1.0, 0.0, 0.0, -1.0, 0.0, 0.0))
  text.open = true
  text.open_base = text.state.base
  text.open_scale = text.state.horizontal_scale
  text.open_rise = text.state.rise
}

///|
fn PdfGraphics::flush_text(self : PdfGraphics) -> Unit raise PdfStreamError {
  let text = self.text
  if self.emitted_heading is Some(_) &&
    (!text.vertical_glyphs.is_empty() || text.vertical_text.to_string() != "") {
    self.emit_heading(None)
  }
  self.flush_vertical()
  if !text.has_run {
    return
  }
  let font = match self.state.font {
    Some(font) => font
    None => self.default_font
  }
  self.warn_font_permission(font)
  self.open_text_block()
  let reference = match self.font_refs.get(self.state.font_key) {
    Some(value) => value
    None => {
      let hash = match font.embedded {
        Some(data) => Some(self.store_font(data, hash=font.embedded_hash))
        None => None
      }
      let value = self.object.add_font({
        hash,
        family: font.family,
        weight: font.weight,
        style: font.style,
      })
      self.font_refs[self.state.font_key] = value
      value
    }
  }
  if self.emitted.font_key != self.state.font_key ||
    self.emitted.font_size != self.state.font_size {
    self.object.font(reference, Float::from_double(self.state.font_size)) catch {
      _ => raise InvalidStream("PDF font output failed")
    }
    self.emitted.font_key = self.state.font_key
    self.emitted.font_size = self.state.font_size
  }
  if self.emitted.letter_spacing != text.state.char_spacing {
    self.object.text_style(0, 0, 0, Float::from_double(text.state.char_spacing))
    self.emitted.letter_spacing = text.state.char_spacing
  }
  let list_end_offset = if self.list_scan is Some(_) || self.table_scan is Some(_) {
    self.object.ops.length()
  } else {
    0
  }
  self.emit_heading(text.run_heading)
  if self.list_scan is Some(scan) {
    let mode = text.state.rendering_mode
    let target = scan.run
    let painted = match mode {
      0 | 4 => self.state.fill_alpha > 0.0
      1 | 5 => self.state.stroke_alpha > 0.0
      2 | 6 => self.state.fill_alpha > 0.0 || self.state.stroke_alpha > 0.0
      _ => false
    }
    if self.state.font_size <= 0.0 || !painted { scan.reject(target) }
    scan.output.observe(target, list_end_offset, self.object.ops.length())
  }
  if self.table_scan is Some(table) {
    let mode = text.state.rendering_mode
    let painted = self.state.font_size > 0.0 && (match mode {
      0 | 4 => self.state.fill_alpha > 0.0
      1 | 5 => self.state.stroke_alpha > 0.0
      2 | 6 => self.state.fill_alpha > 0.0 || self.state.stroke_alpha > 0.0
      _ => false
    })
    table.observe(painted, list_end_offset, self.object.ops.length())
  }
  if text.alt {
    self.object.mark(4, text.actual.to_string())
  }
  let mode = if self.state.font_size == 0.0 || text.state.rendering_mode == 7 {
    3
  } else {
    text.state.rendering_mode
  }
  let draw = text.draw.to_string()
  let x = Float::from_double(text.run_start)
  let advance = Float::from_double(text.advance)
  if mode == 0 || mode == 4 || mode == 2 || mode == 6 {
    self.sync_fill()
    self.sync_alpha(false)
    self.object.fill_text(draw, x, 0.0F, advance)
  }
  if mode == 1 || mode == 5 || mode == 2 || mode == 6 {
    self.sync_stroke_color()
    let mut scale = pdf_matrix_scale(text.state.base) *
      text.state.horizontal_scale.abs().sqrt()
    if scale < 0.000000001 {
      scale = 1.0
    }
    self.sync_line_scaled(1.0 / scale)
    self.sync_alpha(true)
    self.object.stroke_text(draw, x, 0.0F, advance)
  }
  if mode != 0 && mode != 1 && mode != 2 && mode != 4 && mode != 5 && mode != 6 {
    if self.emitted.fill != Some(0U) {
      self.object.fill_color(0U)
      self.emitted.fill = Some(0U)
    }
    self.object.fill_text(draw, x, 0.0F, advance)
  }
  text.draw = StringBuilder()
  text.actual = StringBuilder()
  text.advance = 0.0
  text.has_run = false
  text.alt = false
}

///|
fn PdfGraphics::finish_text(self : PdfGraphics) -> Unit raise PdfStreamError {
  self.flush_text()
  self.close_text_block()
  self.text.state.in_text = false
}

///|
fn PdfGraphics::text_operator(
  self : PdfGraphics,
  operator : Bytes,
  args : Array[ContentValue],
) -> Bool raise PdfStreamError {
  let text = self.text
  let n = args.length()
  if operator == b"BT" {
    self.finish_text()
    ignore(text.state.execute(operator, args))
    return true
  }
  if operator == b"ET" {
    self.finish_text()
    return true
  }
  if operator == b"Tj" {
    if !text.state.in_text {
      ignore(text.state.execute(b"BT", []))
    }
    let font = match self.state.font {
      Some(font) => font
      None => {
        let fallback = self.default_font
        self.state.font = Some(fallback)
        fallback
      }
    }
    let heading = if self.form_depth == 0 {
      self.heading_scopes.last().bind(fn(scope) { scope.0 })
    } else {
      None
    }
    if font.type3 {
      if n > 0 {
        let bytes = match args[n - 1] {
          Literal(value) => value
          Hex(value) => pdf_text_hex(value)
          _ => b""
        }
        if self.emitted_heading is Some(_) || (text.run_heading is Some(_) && text.has_run) {
          self.flush_text()
          self.emit_heading(None)
        }
        if !bytes.is_empty() && heading is Some(value) {
          self.rejected_headings[value.id] = true
        }
        if !bytes.is_empty() && self.list_scan is Some(scan) {
          scan.reject(scan.current())
          scan.reject(scan.run)
          scan.reject(scan.output.active)
        }
        if !bytes.is_empty() && self.table_scan is Some(table) {
          let scan = table.boundaries
          scan.reject(scan.current())
          scan.reject(scan.run)
          scan.reject(scan.output.active)
        }
        self.show_type3(font, bytes)
      }
      return true
    }
    let vertical = match font.composite_map {
      Some(map) => map.vertical
      None => false
    }
    if vertical {
      if n > 0 {
        let bytes = match args[n - 1] {
          Literal(value) => value
          Hex(value) => pdf_text_hex(value)
          _ => b""
        }
        if !bytes.is_empty() && heading is Some(value) {
          self.rejected_headings[value.id] = true
        }
        if !bytes.is_empty() && self.list_scan is Some(scan) {
          scan.reject(scan.current())
          scan.reject(scan.run)
          scan.reject(scan.output.active)
        }
        if !bytes.is_empty() && self.table_scan is Some(table) {
          let scan = table.boundaries
          scan.reject(scan.current())
          scan.reject(scan.run)
          scan.reject(scan.output.active)
        }
        self.show_vertical(font, bytes)
      }
      return true
    }
    if n > 0 {
      let bytes = match args[n - 1] {
        Literal(value) => value
        Hex(value) => pdf_text_hex(value)
        _ => b""
      }
      let glyphs = font.decode(bytes)
      if !glyphs.is_empty() && heading is Some(value) {
        self.record_heading_order(value)
      }
      let list_target = if self.form_depth == 0 && self.list_scan is Some(scan) {
        scan.current()
      } else {
        None
      }
      let table_target = if self.form_depth == 0 && self.table_scan is Some(table) {
        table.boundaries.current()
      } else { None }
      for glyph in glyphs {
        let word_space = glyph.size == 1 &&
          glyph.code == 32L &&
          text.state.word_spacing != 0.0
        if word_space {
          self.flush_text()
        }
        if self.list_scan is Some(scan) {
          scan.glyph(list_target, text.has_run)
        }
        if self.table_scan is Some(table) { table.glyph(table_target, text.has_run) }
        if !text.has_run {
          let scale = if text.state.horizontal_scale == 0.0 {
            1.0
          } else {
            text.state.horizontal_scale
          }
          text.run_start = text.state.x / scale
          text.run_heading = heading
        } else if text.run_heading != heading {
          // Retain the glyph batch and omit every heading it intersects.
          if text.run_heading is Some(value) {
            self.rejected_headings[value.id] = true
          }
          if heading is Some(value) {
            self.rejected_headings[value.id] = true
          }
          text.run_heading = None
        }
        let code = glyph.code.to_int()
        let actual = font.glyph_unicode(glyph)
        if actual == "" {
          if !font.composite && (code != 0 || !font.used_nul) {
            pdf_text_char(text.draw, code)
            text.alt = true
          }
          if !font.composite && code == 0 {
            font.used_nul = true
          }
        } else {
          text.draw.write_string(actual)
        }
        let semantic = self.actual_replacement(actual)
        if semantic != actual { text.alt = true }
        text.actual.write_string(semantic)
        let width = font.glyph_width(glyph)
        let advance = if text.state.char_spacing == 0.0 {
          width * self.state.font_size + text.state.char_spacing
        } else {
          pdf_matrix_fma(width, self.state.font_size, text.state.char_spacing)
        }
        let advance = if word_space {
          advance + text.state.word_spacing
        } else {
          advance
        }
        text.advance += advance
        let scale = if text.state.horizontal_scale == 0.0 {
          1.0
        } else {
          text.state.horizontal_scale
        }
        text.state.x = pdf_matrix_fma(advance, scale, text.state.x)
        text.has_run = true
        if word_space {
          self.flush_text()
        }
      }
    }
    return true
  }
  if operator == b"'" {
    if n >= 1 {
      ignore(self.text_operator(b"T*", []))
      ignore(self.text_operator(b"Tj", [args[n - 1]]))
    }
    return true
  }
  if operator == b"\"" {
    if n >= 3 {
      text.state.word_spacing = pdf_draw_number(args, n - 3)
      text.state.char_spacing = pdf_draw_number(args, n - 2)
      ignore(self.text_operator(b"T*", []))
      ignore(self.text_operator(b"Tj", [args[n - 1]]))
    }
    return true
  }
  if operator == b"TJ" {
    if n < 1 {
      return true
    }
    match args[n - 1] {
      ArrayValue(values) =>
        for value in values {
          match value {
            Literal(_) | Hex(_) => ignore(self.text_operator(b"Tj", [value]))
            Integer(_) | Real(_) => {
              let number = pdf_draw_number([value], 0)
              let vertical = match self.state.font {
                Some(font) =>
                  match font.composite_map {
                    Some(map) => map.vertical
                    None => false
                  }
                None => false
              }
              if vertical {
                text.state.y -= number / 1000.0 * self.state.font_size
                continue
              }
              let scale = if text.state.horizontal_scale == 0.0 {
                1.0
              } else {
                text.state.horizontal_scale
              }
              let shift = -number / 1000.0 * self.state.font_size * scale
              if text.has_run && number.abs() <= 150.0 {
                text.advance += shift / scale
              } else {
                self.flush_text()
              }
              text.state.x += shift
            }
            _ => raise InvalidStream("unsupported PDF text array value")
          }
        }
      _ => raise InvalidStream("invalid PDF text array")
    }
    return true
  }
  if operator == b"Td" ||
    operator == b"TD" ||
    operator == b"Tm" ||
    operator == b"T*" {
    if !text.vertical_glyphs.is_empty() || text.vertical_text.to_string() != "" {
      self.flush_vertical()
    }
    if (operator == b"Td" || operator == b"TD") && n < 2 {
      return true
    }
    if operator == b"Tm" && n < 6 {
      return true
    }
    if !text.has_run {
      ignore(text.state.execute(operator, args))
      return true
    }
    let next = PdfTextState::new()
    next.line_matrix = text.state.line_matrix
    next.leading = text.state.leading
    ignore(next.execute(operator, args))
    let (a, b, c, d, e, f) = text.state.base
    let (na, nb, nc, nd, ne, nf) = next.base
    let mut merged = false
    if a == na && b == nb && c == nc && d == nd {
      let dxv = ne - e
      let dyv = nf - f
      let length = pdf_matrix_fma(a, a, b * b)
      if length > 0.0 {
        let dx = pdf_matrix_fma(dxv, a, dyv * b) / length
        let rx = pdf_matrix_fma(-dx, a, dxv)
        let ry = pdf_matrix_fma(-dx, b, dyv)
        let size = if self.state.font_size <= 0.0 {
          1.0
        } else {
          self.state.font_size
        }
        if pdf_matrix_fma(rx, rx, ry * ry) < 0.000001 * size * size &&
          (dx - text.state.x).abs() <= 0.25 * size {
          let scale = if text.state.horizontal_scale == 0.0 {
            1.0
          } else {
            text.state.horizontal_scale
          }
          text.advance += (dx - text.state.x) / scale
          text.state.x = dx
          text.state.matrix = next.base
          text.state.line_matrix = next.base
          text.state.leading = next.leading
          merged = true
        }
      }
    }
    if !merged {
      self.flush_text()
      text.state.leading = next.leading
      text.state.set_line(next.base)
    }
    return true
  }
  if operator == b"Tf" {
    self.flush_text()
    if n >= 2 {
      match args[n - 2] {
        Name(name) =>
          self.select_simple_font(name, pdf_draw_number(args, n - 1))
        _ => self.select_simple_font(b"", pdf_draw_number(args, n - 1))
      }
    }
    return true
  }
  match operator {
    b"Tc" | b"Tw" | b"Tz" | b"TL" | b"Ts" | b"Tr" => {
      if operator != b"TL" {
        self.flush_text()
      }
      ignore(text.state.execute(operator, args))
      true
    }
    _ => false
  }
}

///|
fn pdf_text_hex(value : Bytes) -> Bytes raise PdfStreamError {
  let out : Array[Byte] = []
  let mut high = -1
  for byte in value {
    let digit = content_hex_digit(byte)
    if digit < 0 {
      raise InvalidStream("invalid PDF hexadecimal string")
    }
    if high < 0 {
      high = digit
    } else {
      out.push((high * 16 + digit).to_byte())
      high = -1
    }
  }
  if high >= 0 {
    out.push((high * 16).to_byte())
  }
  Bytes::from_array(out)
}
