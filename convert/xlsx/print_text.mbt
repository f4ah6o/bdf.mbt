///|
priv struct XlsxPrintText {
  object : @core.ObjectBuilder
  face : @sfnt.Font?
  hash : String?
  fonts : Map[String, Int32]
  mut current_font : (Int32, Double)?
  mut color : UInt32?
  mut drawn : Bool
}

///|
fn xlsx_print_text(
  object : @core.ObjectBuilder,
  face : @sfnt.Font?,
  hash : String?,
) -> XlsxPrintText {
  {
    object,
    face,
    hash,
    fonts: Map([]),
    current_font: None,
    color: None,
    drawn: false,
  }
}

///|
fn xlsx_print_east(c : Char) -> Bool {
  let n = c.to_int()
  (n >= 0x2e80 && n <= 0xa4cf) ||
  (n >= 0xac00 && n <= 0xd7ff) ||
  (n >= 0xf900 && n <= 0xfaff) ||
  (n >= 0xff00 && n <= 0xffef) ||
  n >= 0x20000
}

///|
fn xlsx_print_line(
  runs : Array[XlsxPrintHfRun],
  base : XlsxPrintHfStyle,
  face : @sfnt.Font?,
) -> (Array[XlsxPrintHfRun], Double, Double, Double) {
  let trimmed = runs.copy()
  while !trimmed.is_empty() {
    let run = trimmed.last().unwrap()
    let chars = run.text.to_array()
    while !chars.is_empty() &&
          (
            chars.last().unwrap() == ' ' ||
            chars.last().unwrap() == '\u{2009}' ||
            chars.last().unwrap() == '\u{2002}' ||
            chars.last().unwrap() == '\u{2003}' ||
            chars.last().unwrap() == '\u{3000}'
          ) {
      ignore(chars.pop())
    }
    if chars.is_empty() {
      ignore(trimmed.pop())
    } else {
      trimmed[trimmed.length() - 1] = {
        ..run,
        text: String::from_array(chars),
      }
      break
    }
  }
  let mut width = 0.0
  let mut asc = 0.0
  let mut desc = 0.0
  for run in runs {
    asc = Double::max(
      asc,
      run.style.size * face.map(f => f.metrics.ascent).unwrap_or(0.9),
    )
    desc = Double::max(
      desc,
      run.style.size * face.map(f => f.metrics.descent).unwrap_or(0.25),
    )
  }
  if asc == 0 && desc == 0 {
    asc = base.size * face.map(f => f.metrics.ascent).unwrap_or(0.9)
    desc = base.size * face.map(f => f.metrics.descent).unwrap_or(0.25)
  }
  for run in trimmed {
    let size = run.style.size *
      (if run.style.vertical == "" { 1.0 } else { 2.0 / 3.0 })
    for c in run.text {
      width += xlsx_fitted_advance(c, run.style.bold, size, face)
    }
  }
  (trimmed, width, asc, desc)
}

///|
fn XlsxPrintText::run(
  self : XlsxPrintText,
  text : String,
  style : XlsxPrintHfStyle,
  family : String,
  x : Double,
  baseline : Double,
) -> Double raise {
  let size = style.size * (if style.vertical == "" { 1.0 } else { 2.0 / 3.0 })
  let y = baseline -
    (if style.vertical == "superscript" {
      style.size * 0.33
    } else if style.vertical == "subscript" {
      -style.size * 0.15
    } else {
      0.0
    })
  let mut width = 0.0
  for c in text {
    width += xlsx_fitted_advance(c, style.bold, size, self.face)
  }
  let family = if self.hash is Some(_) {
    "sans-serif"
  } else {
    xlsx_go_quote(family, '"') + ", sans-serif"
  }
  let key = family +
    "/" +
    style.bold.to_string() +
    "/" +
    style.italic.to_string()
  let index = match self.fonts.get(key) {
    Some(i) => i
    None => {
      let i = self.object.add_font({
        hash: self.hash,
        family,
        weight: if style.bold &&
          (self.face is None || self.face.unwrap().info.weight < 600) {
          700
        } else {
          400
        },
        style: if style.italic {
          1
        } else {
          0
        },
      })
      self.fonts[key] = i
      i
    }
  }
  if self.current_font != Some((index, size)) {
    self.object.font(index, Float::from_double(size))
    self.current_font = Some((index, size))
  }
  if self.color != Some(style.color) {
    self.object.fill_color(style.color)
    self.color = Some(style.color)
  }
  self.object.fill_text(
    text,
    Float::from_double(x),
    Float::from_double(y),
    Float::from_double(width),
  )
  let th = Double::max(
    self.face.map(f => f.metrics.underline_thickness).unwrap_or(0.05) * size,
    0.75,
  )
  if style.underline != "" {
    let uy = y -
      self.face.map(f => f.metrics.underline_position).unwrap_or(-0.1) * size
    self.object.fill_rect(
      Float::from_double(x),
      Float::from_double(uy),
      Float::from_double(width),
      Float::from_double(th),
    )
    if style.underline.has_prefix("double") {
      self.object.fill_rect(
        Float::from_double(x),
        Float::from_double(uy + 2 * th),
        Float::from_double(width),
        Float::from_double(th),
      )
    }
  }
  if style.strike {
    self.object.fill_rect(
      Float::from_double(x),
      Float::from_double(y - 0.3 * size),
      Float::from_double(width),
      Float::from_double(th),
    )
  }
  self.drawn = true
  width
}

///|
fn XlsxPrintText::line(
  self : XlsxPrintText,
  runs : Array[XlsxPrintHfRun],
  x : Double,
  y : Double,
) -> Unit raise {
  let mut x = x
  for run in runs {
    let buffer = StringBuilder()
    let mut family = ""
    for c in run.text {
      let next = if xlsx_print_east(c) && run.style.east_asian != "" {
        run.style.east_asian
      } else {
        run.style.family
      }
      if family != "" && family != next {
        x += self.run(buffer.to_string(), run.style, family, x, y)
        buffer.reset()
      }
      family = next
      buffer.write_char(c)
    }
    if buffer.to_string() != "" {
      x += self.run(buffer.to_string(), run.style, family, x, y)
    }
  }
}

///|
fn xlsx_print_hf_layer(
  plan : XlsxPrintPlan,
  hf : XlsxPrintHeaderFooter,
  code : String,
  header : Bool,
  page : Int32,
  last_page : Int32,
  base : XlsxPrintHfStyle,
  sheet_name : String,
  file_name : String,
  face : @sfnt.Font?,
  hash : String?,
) -> Bytes? raise {
  if code == "" {
    return None
  }
  let scale = if hf.scale_with_document { plan.scale } else { 1.0 }
  let (sections, _) = xlsx_print_hf_sections(
    code, base, scale, page, last_page, sheet_name, file_name, "", "",
  )
  let cv = xlsx_print_text(@core.ObjectBuilder::new(), face, hash)
  let left = if hf.align_with_margins { plan.margins[0] } else { 50.4 }
  let right = plan.paper_width -
    (if hf.align_with_margins { plan.margins[1] } else { 50.4 })
  for section, lines in sections {
    let measured = lines.map(runs => xlsx_print_line(runs, base, face))
    if !measured.any(l => !l.0.is_empty()) {
      continue
    }
    let mut height = 0.0
    for (_, _, a, d) in measured {
      height += a + d
    }
    let mut y = if header {
      plan.margins[4]
    } else {
      plan.paper_height - plan.margins[5] - height
    }
    cv.object.mark(0, "")
    for i, (runs, width, asc, desc) in measured {
      if i > 0 {
        cv.object.mark(1, "")
      }
      let x = if section == 0 {
        left
      } else if section == 1 {
        (left + right) / 2 - width / 2
      } else {
        right - width
      }
      cv.line(runs, x, y + asc)
      y += asc + desc
    }
  }
  if cv.drawn {
    Some(cv.object.encode())
  } else {
    None
  }
}

///|
fn xlsx_print_headings(
  canvas : XlsxPrintCanvas,
  plan : XlsxPrintPlan,
  page : Int32,
  x : Double,
  y : Double,
  base : XlsxPrintHfStyle,
  face : @sfnt.Font?,
  hash : String?,
) -> Unit raise {
  if !plan.setup.headings || plan.pages.is_empty() {
    return
  }
  let (a, i, j) = plan.pages[page]
  let area = plan.areas[a]
  let object = canvas.object
  object.save()
  xlsx_print_transform(object, plan.scale, x, y)
  if canvas.language != "" {
    object.mark(12, "")
    canvas.language = ""
  }
  let cv = xlsx_print_text(object, face, hash)
  let base = { ..base, color: 0x000000ffU, }
  let verbs : Array[Byte] = []
  let coords : Array[Double] = []
  let label = fn(
    text : String,
    x : Double,
    y : Double,
    w : Double,
    h : Double,
  ) -> Unit raise {
    let (runs, width, asc, desc) = xlsx_print_line(
      [{ text, style: base, }],
      base,
      face,
    )
    object.mark(0, "")
    cv.line(runs, x + (w - width) / 2, y + (h + asc - desc) / 2)
    verbs.append([0, 1, 1, 1, 4])
    coords.append([x, y, x + w, y, x + w, y + h, x, y + h])
  }
  let mut px = plan.header_width
  let columns = fn(first : Int32, last : Int32) -> Unit raise {
    for col in first..<last {
      let w = plan.columns.at(col)
      if w > 0 {
        label(xlsx_col_name(col), px, 0, w, plan.header_height)
        px += w
      }
    }
  }
  if plan.names.title_columns is Some((first, last)) && area.columns[j].0 > last {
    columns(first, last + 1)
  }
  columns(area.columns[j].0, area.columns[j].1)
  let mut py = plan.header_height
  let rows = fn(first : Int32, last : Int32) -> Unit raise {
    for row in first..<last {
      let h = plan.rows.at(row)
      if h > 0 {
        label((row + 1).to_string(), 0, py, plan.header_width, h)
        py += h
      }
    }
  }
  if plan.row_titles(area.rows[i].0) &&
    plan.names.title_rows is Some((first, last)) {
    rows(first, last + 1)
  }
  rows(area.rows[i].0, area.rows[i].1)
  object.line(0.375F, 0, 0, 10.0F)
  object.stroke_color(0x000000ffU)
  let path : @core.Path = {
    verbs: Bytes::from_array(verbs),
    coordinates: coords,
  }
  object.stroke_path(object.add_path(@core.Inline(path)))
  object.restore()
}

///|
fn xlsx_print_base_style(
  styles : XlsxStyles,
  theme : @ooxml.OoxmlThemeFonts,
  script : String,
  colors : Map[Int32, XlsxRgb],
) -> XlsxPrintHfStyle {
  let font = styles.fonts[0]
  let prefix = if font.scheme == "minor" {
    "+mn"
  } else if font.scheme == "major" {
    "+mj"
  } else {
    ""
  }
  let latin = if prefix == "" {
    ""
  } else {
    theme.resolve(prefix + "-lt", script)
  }
  let ea = if prefix == "" { "" } else { theme.resolve(prefix + "-ea", script) }
  {
    family: if latin != "" {
      latin
    } else if font.name != "" {
      font.name
    } else {
      "Calibri"
    },
    east_asian: ea,
    size: if font.size > 0 {
      font.size
    } else {
      11.0
    },
    bold: font.bold,
    italic: font.italic,
    underline: font.underline,
    strike: font.strike,
    vertical: font.vertical,
    color: styles
    .resolve_color(font.color, { red: 0.0, green: 0.0, blue: 0.0, }, colors)
    .rgba(),
  }
}
