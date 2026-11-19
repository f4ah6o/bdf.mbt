// Adapted from bdf-go a5e4d7a6 DrawingML chart.go (MIT).
// Copyright and permission notice: ../../compat/shared_chart/UPSTREAM-LICENSE.

///|
struct CrAxis {
  lo : Double
  hi : Double
  step : Double
  reverse : Bool
  deleted : Bool
  mut format : String
}

///|
fn CrAxis::pos(self : CrAxis, v : Double) -> Double {
  if self.hi == self.lo {
    return 0
  }
  let t = (v - self.lo) / (self.hi - self.lo)
  if self.reverse {
    1 - t
  } else {
    t
  }
}

///|
fn CrAxis::ticks(self : CrAxis) -> Array[Double] {
  if self.step <= 0 ||
    self.step.is_nan() ||
    self.step.is_inf() ||
    self.lo.is_nan() ||
    self.lo.is_inf() ||
    self.hi.is_nan() ||
    self.hi.is_inf() {
    return []
  }
  let result = []
  let mut v = self.lo
  while result.length() < 1000 && v <= self.hi + self.step * 0.000001 {
    result.push(v)
    let next = v + self.step
    if next <= v || next.is_inf() {
      break
    }
    v = next
  }
  result
}

///|
fn cr_axis(
  low : Double,
  high : Double,
  node : ChartNode?,
  budget : Int32,
) -> CrAxis {
  let mut lo = low
  let mut hi = high
  if lo.is_inf() || hi.is_inf() || lo.is_nan() || hi.is_nan() {
    lo = 0
    hi = 1
  }
  if lo > 0 && hi - lo > hi / 6 {
    lo = 0
  }
  if hi < 0 && hi - lo > -lo / 6 {
    hi = 0
  }
  if lo == hi {
    if lo == 0 {
      hi = 1
    } else {
      lo = lo.min(0)
      hi = hi.max(0)
    }
  }
  let scaling = chart_child(node, "scaling")
  let fixed_min = chart_child(scaling, "min") is Some(_)
  let fixed_max = chart_child(scaling, "max") is Some(_)
  if fixed_min {
    lo = cr_value(scaling, "min", lo)
  }
  if fixed_max {
    hi = cr_value(scaling, "max", hi)
  }
  let span = hi - lo
  if !fixed_max && hi > 0 {
    hi += span / 20
  }
  if !fixed_min && lo < 0 {
    lo -= span / 20
  }
  let mut step = cr_value(node, "majorUnit", 0)
  if step <= 0 || (hi - lo) / step > 999 {
    let count = budget.max(2).min(10).to_double()
    let mag = @math.pow(10, @math.log10((hi - lo) / count).floor())
    for multiplier in [1.0, 2, 5, 10, 20, 50] {
      step = multiplier * mag
      if (hi / step - 0.000000001).ceil() - (lo / step + 0.000000001).floor() <=
        count {
        break
      }
    }
  }
  if !fixed_min {
    lo = (lo / step + 0.000000001).floor() * step
  }
  if !fixed_max {
    hi = (hi / step - 0.000000001).ceil() * step
  }
  if hi <= lo {
    hi = lo + step
  }
  {
    lo,
    hi,
    step,
    reverse: chart_attr(chart_child(scaling, "orientation"), "val", "minMax") ==
    "maxMin",
    deleted: cr_flag(node, "delete"),
    format: chart_attr(chart_child(node, "numFmt"), "formatCode", "General"),
  }
}

///|
fn cr_checked_axis(
  lo : Double,
  hi : Double,
  node : ChartNode?,
  budget : Int32,
) -> CrAxis raise {
  let scaling = chart_child(node, "scaling")
  if chart_child(scaling, "min") is Some(_) &&
    chart_child(scaling, "max") is Some(_) &&
    cr_value(scaling, "min", 0) >= cr_value(scaling, "max", 0) {
    raise DrawingmlInvalid("chart fixed maximum must exceed minimum")
  }
  let axis = cr_axis(lo, hi, node, budget)
  if axis.lo.is_nan() || axis.lo.is_inf() ||
    axis.hi.is_nan() || axis.hi.is_inf() ||
    axis.step.is_nan() || axis.step.is_inf() ||
    axis.step <= 0 || axis.hi <= axis.lo {
    raise DrawingmlInvalid("invalid chart value axis range")
  }
  axis
}

///|
fn chart_render_number(value : Double, code : String) -> String {
  if value.is_nan() {
    return "NaN"
  }
  if value.is_inf() {
    return if value < 0 { "-Inf" } else { "+Inf" }
  }
  if code == "" || code == "General" || code == "general" {
    let text = if value == 0 { "0" } else { value.to_string() }
    if text.length() <= 10 {
      return text
    }
    // Six significant figures for long general labels, as upstream.
    let exp = @math.log10(value.abs()).floor()
    let scale = @math.pow(10, 5 - exp)
    return ((value * scale).round() / scale).to_string()
  }
  let section = code.split(";").to_array()[0].to_string()
  let percent = section.contains("%")
  let v = if percent { value * 100 } else { value }
  let mut decimals = 0
  let mut after = false
  for c in section {
    if after {
      if c == '0' || c == '#' {
        decimals += 1
      } else {
        break
      }
    }
    if c == '.' {
      after = true
    }
  }
  // Format codes are untrusted; avoid unbounded decimal output or integer overflow.
  decimals = decimals.min(12)
  let factor = @math.pow(10, decimals.to_double())
  if v.abs() * factor > 9000000000000000 {
    return v.to_string()
  }
  let digits = (v.abs() * factor).round().to_int64().to_string()
  let padded = StringBuilder()
  for _ in 0..<(decimals + 1 - digits.length()).max(0) {
    padded.write_string("0")
  }
  padded.write_string(digits)
  let raw = padded.to_string()
  let integer = raw.length() - decimals
  let out = StringBuilder()
  for cur in ["$", "¥", "€", "£", "￥"] {
    if section.contains(cur) {
      out.write_string(cur)
      break
    }
  }
  if v < 0 {
    out.write_string("-")
  }
  for i in 0..<raw.length() {
    if i == integer && decimals > 0 {
      out.write_string(".")
    }
    if i > 0 && i < integer && (integer - i) % 3 == 0 && section.contains(",") {
      out.write_string(",")
    }
    out.write_char(raw[i].to_int().unsafe_to_char())
  }
  if percent {
    out.write_string("%")
  }
  out.to_string()
}

///|
fn ChartRenderer::axes(
  self : ChartRenderer,
  initial_x : Double,
  initial_y : Double,
  initial_w : Double,
  initial_h : Double,
  inner : Bool,
  paint~ : Bool,
  title_bounds~ : ChartTitleBounds?,
) -> Bool raise {
  let plots = self.model.plots
  let first = plots[0]
  let horizontal = first.kind == "bar" && first.horizontal
  let scatter = first.kind == "scatter"
  let mut x_lo = 1.0 / 0.0
  let mut x_hi = -1.0 / 0.0
  let mut ncat = 0
  let mut lo = 1.0 / 0.0
  let mut hi = -1.0 / 0.0
  let mut cats : Array[String] = []
  for p in plots {
    let pos : Map[Int32, Double] = Map([])
    let neg : Map[Int32, Double] = Map([])
    for se in p.series {
      ncat = ncat.max(se.vals.length())
      if se.cats.length() > cats.length() {
        cats = se.cats
      }
      if p.kind == "scatter" {
        for i in 0..<se.vals.length() {
          let x = se.xs.get(i).unwrap_or((i + 1).to_double())
          if !x.is_nan() {
            x_lo = x_lo.min(x)
            x_hi = x_hi.max(x)
          }
        }
      }
      for i, value in se.vals {
        if value.is_nan() || value.is_inf() || p.grouping == "percentStacked" {
          continue
        }
        let mut v = value
        if p.grouping == "stacked" {
          if v >= 0 {
            v += pos.get(i).unwrap_or(0)
            pos[i] = v
          } else {
            v += neg.get(i).unwrap_or(0)
            neg[i] = v
          }
          lo = lo.min(0)
        }
        lo = lo.min(v)
        hi = hi.max(v)
      }
    }
    if p.grouping == "percentStacked" {
      lo = lo.min(0)
      hi = hi.max(1)
    }
  }
  let pa = self.model.plot_area
  let mut val_node : ChartNode? = None
  let mut cat_node : ChartNode? = None
  for node in pa.children {
    if node.name == "valAx" {
      let position = chart_attr(node.child("axPos"), "val", "l")
      if scatter && (position == "b" || position == "t") && cat_node is None {
        cat_node = Some(node)
      } else if val_node is None {
        val_node = Some(node)
      }
    }
    if (node.name == "catAx" || node.name == "dateAx") && cat_node is None {
      cat_node = Some(node)
    }
  }
  let vs = self.style(chart_child(val_node, "txPr"), self.base_size(), false)
  let cs = self.style(chart_child(cat_node, "txPr"), self.base_size(), false)
  fn horizontal_budget(st : ChartTextStyle, min : Double, max : Double) -> Int32 {
    let width = (self.opt.measure)(st, chart_render_number(max, "General")).max(
        (self.opt.measure)(st, chart_render_number(min, "General")),
      ) + st.size / 2
    (initial_w / (1.5 * width)).to_int()
  }
  let budget = if horizontal {
    horizontal_budget(vs, lo, hi)
  } else {
    (initial_h / (1.5 * self.line_height(vs))).to_int()
  }
  let va = cr_checked_axis(lo, hi, val_node, budget)
  let xa = if scatter {
    Some(cr_checked_axis(x_lo, x_hi, cat_node, horizontal_budget(cs, x_lo, x_hi)))
  } else {
    None
  }

  if first.grouping == "percentStacked" &&
    chart_child(val_node, "numFmt") is None {
    va.format = "0%"
  }
  if va.format == "General" &&
    first.series.length() > 0 &&
    chart_attr(chart_child(val_node, "numFmt"), "sourceLinked", "1") != "0" {
    va.format = first.series[0].format
  }
  let cat_reverse = chart_attr(
      chart_path(cat_node, ["scaling", "orientation"]),
      "val",
      "minMax",
    ) ==
    "maxMin"
  let cat_deleted = cr_flag(cat_node, "delete")
  let show_val = !va.deleted &&
    chart_attr(chart_child(val_node, "tickLblPos"), "val", "nextTo") != "none"
  let show_cat = !cat_deleted &&
    chart_attr(chart_child(cat_node, "tickLblPos"), "val", "nextTo") != "none"
  let ticks = va.ticks()
  let labels = ticks.map(v => chart_render_number(v, va.format))
  let cat_ticks = match xa { Some(axis) => axis.ticks(); None => [] }
  let categories = if xa is Some(axis) {
    cat_ticks.map(value => chart_render_number(value, axis.format))
  } else {
    let labels : Array[String] = []
    for i in 0..<ncat {
      let raw = if i < cats.length() && cats[i] != "" {
        cats[i]
      } else {
        (i + 1).to_string()
      }
      let number = Some(@string.parse_double(raw)) catch { _ => None }
      labels.push(
        match number {
          Some(v) =>
            chart_render_number(
              v,
              chart_attr(chart_child(cat_node, "numFmt"), "formatCode", "General"),
            )
          None => raw
        },
      )
    }
    labels
  }
  let mut px = initial_x
  let py = initial_y
  let mut pw = initial_w
  let mut ph = initial_h
  if !inner {
    let mut vw = 0.0
    let mut cw = 0.0
    for text in labels {
      vw = vw.max((self.opt.measure)(vs, text))
    }
    for text in categories {
      cw = cw.max((self.opt.measure)(cs, text))
    }
    if horizontal {
      if show_cat {
        px += cw + 6
        pw -= cw + 6
      }
      if show_val {
        ph -= self.line_height(vs) + 4
      }
    } else {
      if show_val {
        px += vw + 6
        pw -= vw + 6
      }
      if show_cat {
        ph -= self.line_height(cs) + 4
      }
    }
  }
  if pw <= 0 || ph <= 0 {
    return false
  }
  fn vpos(v : Double) -> Double {
    if horizontal {
      px + va.pos(v) * pw
    } else {
      py + ph - va.pos(v) * ph
    }
  }
  fn xpos(v : Double) -> Double {
    match xa {
      Some(axis) => px + axis.pos(v) * pw
      None => px
    }
  }
  let band = if ncat > 0 {
    (if horizontal { ph } else { pw }) / ncat.to_double()
  } else {
    0.0
  }
  let between = chart_attr(
      chart_child(val_node, "crossBetween"),
      "val",
      "between",
    ) ==
    "between" ||
    first.kind == "bar"
  fn center(index : Int32) -> Double {
    let i = if cat_reverse != horizontal { ncat - 1 - index } else { index }
    let off = if between {
      i.to_double() * band + band / 2
    } else if ncat > 1 {
      i.to_double() *
      (if horizontal { ph } else { pw }) /
      (ncat - 1).to_double()
    } else {
      i.to_double() * band
    }
    (if horizontal { py } else { px }) + off
  }
  fn axis_label(
    style : ChartTextStyle,
    text : String,
    x : Double,
    y : Double,
    left_side : Bool,
  ) -> Bool raise {
    if title_bounds is Some(title) &&
      !self.title_clears_axis_label(title, style, text, x, y, left_side) {
      return false
    }
    if paint {
      let (ha, va) = if left_side { ("r", "m") } else { ("c", "t") }
      self.label(style, text, x, y, ha, va)
    }
    true
  }
  fn axis_labels() -> Bool raise {
    if show_val {
      for i, v in ticks {
        let fits = if horizontal {
          axis_label(vs, labels[i], vpos(v), py + ph + 3, false)
        } else {
          axis_label(vs, labels[i], px - 4, vpos(v), true)
        }
        if !fits {
          return false
        }
      }
    }
    if show_cat {
      for i, text in categories {
        let fits = if scatter {
          axis_label(cs, text, xpos(cat_ticks[i]), py + ph + 3, false)
        } else if horizontal {
          axis_label(cs, text, px - 4, center(i), true)
        } else {
          axis_label(cs, text, center(i), py + ph + 3, false)
        }
        if !fits {
          return false
        }
      }
    }
    true
  }
  let axis_default : CrLine = {
    color: 0x878787ffU,
    width: 0.75,
    cap: 0,
    join: 0,
    miter: 8,
    dash: [],
  }
  let cat_line = if cat_deleted {
    None
  } else {
    self.line_style(chart_path(cat_node, ["spPr", "ln"]), Some(axis_default))
  }
  let val_line = if va.deleted {
    None
  } else {
    self.line_style(chart_path(val_node, ["spPr", "ln"]), Some(axis_default))
  }
  let grid_line = if chart_child(val_node, "majorGridlines") is Some(grid) {
    self.line_style(
      chart_path(Some(grid), ["spPr", "ln"]),
      Some({
        color: 0xd9d9d9ffU,
        width: 0.75,
        cap: 0,
        join: 0,
        miter: 8,
        dash: [],
      }),
    )
  } else {
    None
  }
  if !paint {
    if self.model.has_area_series_gradient() &&
      !self.lines(first, center, vpos, va, paint=false) {
      return false
    }
    if self.model.has_bar_series_shadow() &&
      plots.any(p => p.kind == "bar" && !chart_bar_layout_fits(p, ncat, band, center)) {
      return false
    }
    if self.model.has_bar_series_shadow(list_only=true) {
      for
        outline in [
          self.box_line(pa.child("spPr")),
          cat_line,
          val_line,
          grid_line,
        ] {
        if outline is Some(line) {
          line.validate()
        }
      }
      if !self.bars(first, ncat, band, center, vpos, va, paint=false) {
        return false
      }
    }
    return title_bounds is None || axis_labels()
  }
  self.box(pa.child("spPr"), px, py, pw, ph)
  if grid_line is Some(line) {
    for v in ticks {
      if horizontal {
        self.stroke(Some(line), vpos(v), py, vpos(v), py + ph)
      } else {
        self.stroke(Some(line), px, vpos(v), px + pw, vpos(v))
      }
    }
  }
  if scatter && chart_child(cat_node, "majorGridlines") is Some(grid) {
    let line = self.line_style(
      chart_path(Some(grid), ["spPr", "ln"]),
      Some({
        color: 0xd9d9d9ffU,
        width: 0.75,
        cap: 0,
        join: 0,
        miter: 8,
        dash: [],
      }),
    )
    for value in cat_ticks {
      self.stroke(line, xpos(value), py, xpos(value), py + ph)
    }
  }
  for p in plots {
    match p.kind {
      "bar" => ignore(self.bars(p, ncat, band, center, vpos, va))
      "line" | "area" => ignore(self.lines(p, center, vpos, va))
      "scatter" => self.scatter_plot(p, xpos, vpos)
      _ => ()
    }
  }
  let zero = vpos(va.lo.max(0.0.min(va.hi)))
  if !cat_deleted {
    if horizontal {
      self.stroke(cat_line, zero, py, zero, py + ph)
    } else {
      self.stroke(cat_line, px, zero, px + pw, zero)
    }
  }
  if !va.deleted {
    if horizontal {
      self.stroke(val_line, px, py + ph, px + pw, py + ph)
    } else {
      let x = match xa {
        Some(axis) => xpos(axis.lo.max(0.0.min(axis.hi)))
        None => px
      }
      self.stroke(val_line, x, py, x, py + ph)
    }
  }
  ignore(axis_labels())
  if self.opt.draw_axis_titles {
    self.axis_titles(val_node, cat_node)
  }
  true
}

///|
// XLSX opt-in compatibility only. Fixed Go drawingml does not draw these
// titles; callers requesting exact upstream behavior leave this disabled.
fn ChartRenderer::axis_titles(
  self : ChartRenderer,
  value_axis : ChartNode?,
  category_axis : ChartNode?,
) -> Unit raise {
  let st : ChartTextStyle = {
    family: self.opt.default_family,
    size: 11,
    weight: 400,
    italic: false,
    color: 0x000000ffU,
    spacing: 0,
  }
  let value = match chart_child(value_axis, "title") {
    Some(n) => n.content().trim().to_string()
    None => ""
  }
  let category = match chart_child(category_axis, "title") {
    Some(n) => n.content().trim().to_string()
    None => ""
  }
  // Keep legacy XLSX chart-local positions, independent of the new shared
  // plot's label/legend margins. This is a deliberate compatibility extension.
  let plot_top = 40.0
  let plot_height = (self.h - plot_top - 50).max(10)
  let plot_width = (self.w - 60 - 140).max(10)
  if value != "" {
    if self.opt.axis_title_embedded {
      self.obj.save()
      self.obj.transform(
        0,
        -1,
        1,
        0,
        14,
        Float::from_double(plot_top + plot_height / 2),
      )
      self.label(st, value, 0, 0, "c", "baseline")
      self.obj.restore()
    } else {
      self.label(st, value, 4, plot_top + plot_height / 2, "l", "baseline")
    }
  }
  if category != "" {
    self.label(st, category, 60 + plot_width / 2, self.h - 6, "c", "baseline")
  }
}
