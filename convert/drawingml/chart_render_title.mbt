// Adapted from bdf-go a5e4d7a6 DrawingML chart.go, text.go and layout.go (MIT).
// Copyright and permission notice: ../../compat/shared_chart/UPSTREAM-LICENSE.

///|
fn chart_supported_rich_title(rich : ChartNode) -> Bool {
  let pending = [rich]
  let mut characters = 0
  let mut nodes = 0
  while !pending.is_empty() {
    let node = pending.pop().unwrap()
    nodes += 1
    if nodes > 16384 {
      return false
    }
    let (attrs, children) = match node.name {
      "rich" => ([], ["bodyPr", "lstStyle", "p"])
      "bodyPr" => (["lIns", "tIns", "rIns", "bIns", "wrap"], [])
      "lstStyle" => ([], [])
      "p" => ([], ["pPr", "r", "br", "endParaRPr"])
      "pPr" => (["algn"], ["defRPr"])
      "r" => ([], ["rPr", "t"])
      "br" => ([], [])
      "rPr" | "defRPr" | "endParaRPr" =>
        (["sz", "b", "i", "spc"], ["latin", "solidFill"])
      "latin" => (["typeface"], [])
      "solidFill" => ([], ["srgbClr", "schemeClr"])
      "srgbClr" | "schemeClr" => (["val"], [])
      "t" => ([], [])
      _ => return false
    }
    for attr, value in node.attrs {
      if !attrs.contains(attr) {
        return false
      }
      if attr == "algn" && !["l", "ctr", "r"].contains(value) {
        return false
      }
      if attr == "wrap" && !["square", "none"].contains(value) {
        return false
      }
      if (attr == "b" || attr == "i") &&
        !["0", "1", "false", "true", "off", "on"].contains(value) {
        return false
      }
    }
    if node.name == "t" {
      characters += node.text.length()
      if characters > 16384 {
        return false
      }
      for ch in node.text {
        if !chart_title_character(ch) {
          return false
        }
      }
    }
    for child in node.children {
      if !children.contains(child.name) {
        return false
      }
      pending.push(child)
    }
  }
  true
}

///|
// Han text does not imply a language on its own. Kana and Hangul need
// the language-sensitive title path before they can share this layout.
fn chart_title_character(c : Char) -> Bool {
  let code = c.to_int()
  (' ' <= c && c <= '~') ||
  (code >= 0x2e80 && code <= 0x2fdf) ||
  (code >= 0x3000 && code <= 0x303f) ||
  (code >= 0x3400 && code <= 0x4dbf) ||
  (code >= 0x4e00 && code <= 0x9fff) ||
  (code >= 0xf900 && code <= 0xfaff) ||
  (code >= 0xff01 && code <= 0xff60) ||
  (code >= 0x20000 && code <= 0x323af)
}

///|
fn chart_title_break_space(c : Char) -> Bool {
  c == ' ' || c == '\u{3000}'
}

///|
priv struct ChartTitleChar {
  char : Char
  style : ChartTextStyle
  width : Double
  ascent : Double
  descent : Double
}

///|
priv struct ChartTitleLine {
  chars : ArrayView[ChartTitleChar]
  x : Double
  baseline : Double
  mark : Byte?
}

///|
fn ChartRenderer::rich_title_style(
  self : ChartRenderer,
  inherited : ChartTextStyle,
  props : ChartNode?,
) -> ChartTextStyle {
  let fill = chart_child(props, "solidFill")
  fn enabled(name : String, default : Bool) -> Bool {
    match chart_attr(props, name, "") {
      "1" | "true" | "on" => true
      "0" | "false" | "off" => false
      _ => default
    }
  }
  {
    family: chart_attr(
      chart_child(props, "latin"),
      "typeface",
      inherited.family,
    ),
    size: cr_float(props, "sz", inherited.size * 100) / 100,
    weight: if enabled("b", inherited.weight == 700) {
      700
    } else {
      400
    },
    italic: enabled("i", inherited.italic),
    spacing: cr_float(props, "spc", inherited.spacing * 100) / 100,
    color: self.solid(fill, inherited.color),
  }
}

///|
fn chart_title_same_style(a : ChartTextStyle, b : ChartTextStyle) -> Bool {
  a.family == b.family &&
  a.size == b.size &&
  a.weight == b.weight &&
  a.italic == b.italic &&
  a.color == b.color &&
  a.spacing == b.spacing
}

///|
fn ChartRenderer::rich_title_lines(
  self : ChartRenderer,
  rich : ChartNode,
) -> (Array[ChartTitleLine], Double) raise {
  let frame = rich.child("bodyPr")
  let left = cr_float(frame, "lIns", 91440) / 12700
  let right = cr_float(frame, "rIns", 91440) / 12700
  let top = cr_float(frame, "tIns", 45720) / 12700
  let bottom = cr_float(frame, "bIns", 45720) / 12700
  let width = self.w * 0.8 - left - right
  let wrap = chart_attr(frame, "wrap", "square") != "none"
  cr_geometry([left, right, top, bottom, width])
  if width <= 0 || left < 0 || right < 0 || top < 0 || bottom < 0 {
    raise DrawingmlInvalid("chart title has no usable text box")
  }
  let default_size = (self.base_size() * 120 + 0.5).floor() / 100
  let defaults = self.style(None, default_size, true)
  let lines : Array[ChartTitleLine] = []
  let mut y = top
  let mut has_text = false
  for p in rich.children_named("p") {
    let paragraph = p.child("pPr")
    let align = chart_attr(paragraph, "algn", "ctr")
    let p_style = self.rich_title_style(
      defaults,
      chart_child(paragraph, "defRPr"),
    )
    let end_style = self.rich_title_style(p_style, p.child("endParaRPr"))
    let segments : Array[Array[ChartTitleChar]] = []
    let mut current : Array[ChartTitleChar] = []
    for item in p.children {
      if item.name == "br" {
        segments.push(current)
        current = []
      } else if item.name == "r" {
        let style = self.rich_title_style(p_style, item.child("rPr"))
        if style.size <= 0 {
          raise DrawingmlInvalid("chart title font size must be positive")
        }
        for char in chart_content(item.child("t")) {
          let width = (self.opt.measure)(style, char.to_string())
          let (ascent, descent) = (self.opt.title_vertical_metrics)(style, char)
          cr_geometry([width, style.size, style.spacing, ascent, descent])
          if width < 0 {
            raise DrawingmlInvalid("chart title has negative text advance")
          }
          current.push({ char, style, width, ascent, descent, })
          has_text = true
        }
      }
    }
    segments.push(current)
    for chars in segments {
      let mut start = 0
      while true {
        let mut end = chars.length()
        let mut last_break = start
        let mut used = 0.0
        for i in start..<chars.length() {
          let item = chars[i]
          if wrap &&
            used + item.width > width + 0.000001 &&
            !chart_title_break_space(item.char) &&
            i > start {
            end = if last_break > start { last_break } else { i }
            break
          }
          used += item.width
          if i + 1 == chars.length() ||
            @sheet.line_break_allowed(item.char, chars[i + 1].char) {
            last_break = i + 1
          }
        }
        let mut visible_end = end
        while visible_end > start &&
              chart_title_break_space(chars[visible_end - 1].char) {
          visible_end -= 1
        }
        let mut asc = 0.0
        let mut desc = 0.0
        let mut visible_width = 0.0
        for i in start..<end {
          let item = chars[i]
          asc = asc.max(item.ascent * item.style.size)
          desc = desc.max(item.descent * item.style.size)
          if i < visible_end {
            visible_width += item.width
          }
        }
        if start == end {
          let (a, d) = (self.opt.title_vertical_metrics)(end_style, 'x')
          asc = a * end_style.size
          desc = d * end_style.size
        }
        if visible_width > width + 0.000001 {
          raise DrawingmlInvalid("chart title line exceeds its text box")
        }
        let offset : Double = match align {
          "l" => 0
          "r" => width - visible_width
          _ => (width - visible_width) / 2
        }
        let x = self.w * 0.1 + left + offset
        let baseline = y + asc
        cr_geometry([x, baseline, visible_width, asc, desc])
        lines.push({
          chars: chars[start:visible_end],
          x,
          baseline,
          mark: if lines.is_empty() {
            None
          } else if start == 0 {
            Some(@core.MARK_PARAGRAPH)
          } else if @sheet.line_break_joins(
              chars[start - 1].char,
              chars[start].char,
            ) {
            Some(@core.MARK_WRAP)
          } else {
            Some(@core.MARK_LINE)
          },
        })
        y += asc + desc
        if end == chars.length() {
          break
        }
        start = end
      }
    }
  }
  if has_text {
    cr_geometry([y + bottom])
    (lines, y + bottom)
  } else {
    ([], 0)
  }
}

///|
fn ChartRenderer::draw_rich_title(
  self : ChartRenderer,
  rich : ChartNode,
  top : Double,
) -> Double raise {
  let (lines, height) = self.rich_title_lines(rich)
  if lines.is_empty() {
    return 0
  }
  let obj = self.obj
  obj.save()
  obj.mark(@core.MARK_BOX, "")
  let mut current_font : (Int32, Double)? = None
  let mut current_color : UInt32? = None
  let mut current_spacing = 0.0
  for line in lines {
    if line.mark is Some(mark) {
      obj.mark(mark, "")
    }
    let mut x = line.x
    let mut start = 0
    while start < line.chars.length() {
      let style = line.chars[start].style
      let east_asian = @fontdb.is_cjk(line.chars[start].char.to_int())
      let text = StringBuilder()
      // The fixed Go font selector distinguishes Latin and East Asian
      // choices even when both map to the same fallback font record.
      while start < line.chars.length() &&
            chart_title_same_style(line.chars[start].style, style) &&
            @fontdb.is_cjk(line.chars[start].char.to_int()) == east_asian {
        text.write_char(line.chars[start].char)
        start += 1
      }
      for
        (font, run, width) in (self.opt.title_runs)(
          obj,
          style,
          text.to_string(),
        ) {
        if current_font != Some((font, style.size)) {
          obj.font(font, Float::from_double(style.size))
          current_font = Some((font, style.size))
        }
        if current_color != Some(style.color) {
          obj.fill_color(style.color)
          current_color = Some(style.color)
        }
        if current_spacing != style.spacing {
          obj.text_style(0, 0, 0, Float::from_double(style.spacing))
          current_spacing = style.spacing
        }
        obj.fill_text(
          run,
          Float::from_double(x),
          Float::from_double(top + line.baseline),
          Float::from_double(width),
        )
        x += width
      }
    }
  }
  obj.restore()
  height
}
