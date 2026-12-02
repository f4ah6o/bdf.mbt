// Adapted from bdf-go a5e4d7a6 DrawingML chart.go (MIT).
// Copyright and permission notice: ../../compat/shared_chart/UPSTREAM-LICENSE.
///|
priv struct ChartBarLayout {
  stacked : Bool
  slots : Int32
  overlap : Double
  width : Double
  group : Double
}

///|
fn chart_bar_layout(plot : ChartPlot, band : Double) -> ChartBarLayout? {
  let stacked = plot.grouping == "stacked" || plot.grouping == "percentStacked"
  let slots = if stacked { 1 } else { plot.series.length() }
  let overlap = plot.overlap / 100
  let span = slots.to_double() - (slots - 1).to_double() * overlap
  let denominator = span + plot.gap / 100
  guard denominator > 0 && !denominator.is_inf() else { return None }
  let width = band / denominator
  let group = width * span
  guard width > 0 && !width.is_inf() && !group.is_nan() && !group.is_inf() else {
    return None
  }
  Some({ stacked, slots, overlap, width, group, })
}

///|
fn ChartBarLayout::cross_start(
  self : ChartBarLayout,
  horizontal : Bool,
  center : Double,
  slot : Int32,
) -> Double {
  let offset = slot.to_double() * self.width * (1 - self.overlap)
  if horizontal {
    center + self.group / 2 - offset - self.width
  } else {
    center - self.group / 2 + offset
  }
}

///|
fn chart_bar_layout_fits(
  plot : ChartPlot,
  count : Int32,
  band : Double,
  center : (Int32) -> Double,
) -> Bool {
  // General chart parsing defaults non-finite values. Preserve the existing
  // image route for a DAG chart with a non-finite explicit setting.
  for key in ["gapWidth", "overlap"] {
    let raw = chart_attr(plot.node.child(key), "val", "")
    let value = @string.parse_double(raw) catch { _ => continue }
    if value.is_nan() || value.is_inf() {
      return false
    }
  }
  guard count > 0 && chart_bar_layout(plot, band) is Some(layout) else {
    return false
  }
  // Cross-axis positions vary linearly across category centers and slots.
  cr_geometry([
    layout.width,
    layout.cross_start(plot.horizontal, center(0), 0),
    layout.cross_start(plot.horizontal, center(0), layout.slots - 1),
    layout.cross_start(plot.horizontal, center(count - 1), 0),
    layout.cross_start(plot.horizontal, center(count - 1), layout.slots - 1),
  ]) catch { _ => return false }
  true
}

///|
fn ChartRenderer::bars(
  self : ChartRenderer,
  p : ChartPlot,
  count : Int32,
  band : Double,
  center : (Int32) -> Double,
  vpos : (Double) -> Double,
  axis : CrAxis,
  paint~ : Bool = true,
) -> Bool raise {
  guard chart_bar_layout(p, band) is Some(layout) else { return false }
  let totals = Array::make(count, 0.0)
  if p.grouping == "percentStacked" {
    for se in p.series {
      for i, v in se.vals {
        if i < count && !v.is_nan() && !v.is_inf() {
          totals[i] += v.abs()
        }
      }
    }
  }
  let pos = Array::make(count, 0.0)
  let neg = Array::make(count, 0.0)
  let base = axis.lo.max(0.0.min(axis.hi))
  let mut first_visible = false
  for si, se in p.series {
    let series_gradient = chart_child(se.sp_pr, "gradFill").bind(chart_gradient)
    for i, value in se.vals {
      if i >= count || value.is_nan() || value.is_inf() {
        continue
      }
      let mut v = value
      if p.grouping == "percentStacked" && totals[i] != 0 {
        v /= totals[i]
      }
      let mut v0 = base
      if layout.stacked {
        if v >= 0 {
          v0 = pos[i]
          pos[i] += v
          v = pos[i]
        } else {
          v0 = neg[i]
          neg[i] += v
          v = neg[i]
        }
      }
      let slot = if layout.stacked { 0 } else { si }
      let cross = layout.cross_start(p.horizontal, center(i), slot)
      let a = vpos(v0)
      let b = vpos(v)
      let (x, y, w, h) = if p.horizontal {
        (a.min(b), cross, (b - a).abs(), layout.width)
      } else {
        (cross, a.min(b), layout.width, (b - a).abs())
      }
      if !paint {
        // Compare the stored coordinates of the rectangle before replacing
        // its visible worksheet SVG. Reject out-of-frame bars and plots whose
        // first series collapses at the stored precision.
        cr_geometry([x, y, w, h])
        if x < 0 || y < 0 || x + w > self.w || y + h > self.h {
          return false
        }
        if si == 0 && value != 0 {
          if Float::from_double(x + w) == Float::from_double(x) ||
            Float::from_double(y + h) == Float::from_double(y) {
            return false
          }
          first_visible = true
        }
        continue
      }
      let point_style = se.d_pts.get(i)
      let gradient = if chart_child(point_style, "solidFill") is Some(_) ||
        chart_child(point_style, "noFill") is Some(_) {
        None
      } else if chart_child(point_style, "gradFill") is Some(gradient) {
        chart_gradient(gradient)
      } else {
        series_gradient
      }
      self.rect(
        self.series_fill(p, se, i),
        self.series_line(p, se, i),
        x,
        y,
        w,
        h,
        gradient~,
      )
      self.data_label(p, se, i, v, x + w / 2, y, x + w, y + h / 2)
    }
  }
  first_visible
}

///|
fn chart_area_has_visible_span(
  pts : Array[(Double, Double, Double)],
  base : Double,
) -> Bool {
  let baseline = Float::from_double(base)
  for i in 1..<pts.length() {
    let (left_x, left_y, _) = pts[i - 1]
    let (right_x, right_y, _) = pts[i]
    // Test width and height on the same interval at BDF path precision.
    if Float::from_double(left_x) != Float::from_double(right_x) &&
      (Float::from_double(left_y) != baseline || Float::from_double(right_y) != baseline) {
      return true
    }
  }
  false
}

///|
fn ChartRenderer::lines(
  self : ChartRenderer,
  p : ChartPlot,
  center : (Int32) -> Double,
  vpos : (Double) -> Double,
  axis : CrAxis,
  paint~ : Bool = true,
) -> Bool raise {
  let mut n = 0
  for se in p.series {
    n = n.max(se.vals.length())
  }
  let totals = Array::make(n, 0.0)
  for se in p.series {
    for i, v in se.vals {
      if !v.is_nan() && !v.is_inf() {
        totals[i] += v.abs()
      }
    }
  }
  let acc = Array::make(n, 0.0)
  let stacked = p.grouping == "stacked" || p.grouping == "percentStacked"
  let base = vpos(axis.lo.max(0.0.min(axis.hi)))
  let mut previous_top : Array[(Double, Double, Double)] = []
  for series_index, se in p.series {
    let pts : Array[(Double, Double, Double)] = []
    for i, value in se.vals {
      if value.is_nan() || value.is_inf() {
        continue
      }
      let mut v = value
      if p.grouping == "percentStacked" && totals[i] != 0 {
        v /= totals[i]
      }
      if stacked {
        acc[i] += v
        v = acc[i]
      }
      pts.push((center(i), vpos(v), v))
    }
    let gradient = if p.kind == "area" {
      chart_child(se.sp_pr, "gradFill").bind(chart_srgb_gradient)
    } else {
      None
    }
    if !paint {
      if !(base >= 0 && base <= self.h) ||
        !pts.all(point => {
          point.0 >= 0 && point.0 <= self.w && point.1 >= 0 && point.1 <= self.h
        }) {
        return false
      }
      if series_index == 0 {
        // Worksheet SVG draws the first area series. Check that its fill
        // survives layout and the coordinate conversion used by the path.
        let visible = match gradient {
          // The fixed Go paint uses a 1pt box. A transparent stop can
          // cover the whole area outside that box through gradient padding.
          Some(gradient) => gradient.stops.all(stop => (stop.color & 255) != 0)
          None =>
            self.series_fill(p, se, -1) is Some(color) && (color & 255U) != 0
        }
        if !visible || !chart_area_has_visible_span(pts, base) {
          return false
        }
      }
      continue
    }
    if pts.length() == 0 {
      continue
    }
    if p.kind == "area" {
      let path = CrPath::new()
      path.move_to(pts[0].0, pts[0].1)
      for i in 1..<pts.length() {
        path.line(pts[i].0, pts[i].1)
      }
      if stacked && !previous_top.is_empty() {
        for i = previous_top.length() - 1; i >= 0; i = i - 1 {
          path.line(previous_top[i].0, previous_top[i].1)
        }
      } else {
        path.line(pts[pts.length() - 1].0, base)
        path.line(pts[0].0, base)
      }
      path.close()
      self.obj.save()
      if gradient is Some(gradient) {
        self.set_gradient_fill(gradient, 1.0, 1.0)
        self.obj.fill_path(path.add(self.obj), 0)
      } else if self.series_fill(p, se, -1) is Some(color) {
        self.obj.fill_color(color)
        self.obj.fill_path(path.add(self.obj), 0)
      }
      if self.series_line(p, se, -1) is Some(line) {
        self.set_line(line)
        self.obj.stroke_path(path.add(self.obj))
      }
      self.obj.restore()
      previous_top = pts
      continue
    }
    if self.series_line(p, se, -1) is Some(line) && pts.length() > 1 {
      let path = CrPath::new()
      path.move_to(pts[0].0, pts[0].1)
      for i in 1..<pts.length() {
        path.line(pts[i].0, pts[i].1)
      }
      self.obj.save()
      self.set_line(line)
      self.obj.stroke_path(path.add(self.obj))
      self.obj.restore()
    }
    if p.markers {
      for q in pts {
        self.marker(Some(se), self.marker_fill(p, se), q.0, q.1, "", 0)
      }
    }
    for i, q in pts {
      self.data_label(p, se, i, q.2, q.0, q.1 - 4, q.0 + 4, q.1)
    }
  }
  !paint && !p.series.is_empty()
}

///|
fn ChartRenderer::scatter_plot(
  self : ChartRenderer,
  p : ChartPlot,
  xpos : (Double) -> Double,
  ypos : (Double) -> Double,
) -> Unit raise {
  let style = chart_attr(p.node.child("scatterStyle"), "val", "lineMarker")
  for se in p.series {
    let points : Array[(Double, Double)] = []
    for i, y in se.vals {
      let x = se.xs.get(i).unwrap_or((i + 1).to_double())
      if !x.is_nan() && !y.is_nan() {
        points.push((xpos(x), ypos(y)))
      }
    }
    if points.is_empty() {
      continue
    }
    let line = if style == "marker" ||
      (style == "none" && chart_child(se.sp_pr, "ln") is None) {
      None
    } else {
      self.series_line(p, se, -1)
    }
    if line is Some(line) && points.length() > 1 {
      let path = CrPath::new()
      path.move_to(points[0].0, points[0].1)
      for i in 1..<points.length() {
        path.line(points[i].0, points[i].1)
      }
      self.obj.save()
      self.set_line(line)
      self.obj.stroke_path(path.add(self.obj))
      self.obj.restore()
    }
    if chart_attr(chart_child(se.marker, "symbol"), "val", "auto") != "none" {
      let fill = self.marker_fill(p, se)
      for (x, y) in points {
        self.marker(Some(se), fill, x, y, "", 0)
      }
    }
  }
}

///|
fn ChartRenderer::marker_fill(
  self : ChartRenderer,
  p : ChartPlot,
  se : ChartSeries,
) -> UInt32? {
  let fallback = match self.series_line(p, se, -1) {
    Some(line) => Some(line.color)
    None => Some(self.auto_color(se.idx))
  }
  self.fill(chart_child(se.marker, "spPr"), fallback)
}

///|
fn ChartRenderer::marker(
  self : ChartRenderer,
  series : ChartSeries?,
  fill : UInt32?,
  x : Double,
  y : Double,
  given_symbol : String,
  given_size : Double,
) -> Unit raise {
  let mut symbol = given_symbol
  let mut size = given_size
  if series is Some(se) {
    symbol = chart_attr(chart_child(se.marker, "symbol"), "val", "auto")
    if symbol == "auto" {
      symbol = [
          "diamond", "square", "triangle", "x", "star", "circle", "plus", "dot",
          "dash",
        ][se.idx.max(0) % 9]
    }
    size = cr_value(se.marker, "size", 5) * 1.4
  }
  if symbol == "none" {
    return
  }
  let r = size / 2
  let path = CrPath::new()
  let mut stroke = false
  match symbol {
    "circle" | "dot" => path.ellipse(x, y, r, 0, 2 * @math.PI, false)
    "diamond" => {
      path.move_to(x, y - r)
      path.line(x + r, y)
      path.line(x, y + r)
      path.line(x - r, y)
      path.close()
    }
    "triangle" => {
      path.move_to(x, y - r)
      path.line(x + r, y + r)
      path.line(x - r, y + r)
      path.close()
    }
    "x" | "star" | "plus" => {
      stroke = true
      if symbol != "plus" {
        path.move_to(x - r, y - r)
        path.line(x + r, y + r)
        path.move_to(x - r, y + r)
        path.line(x + r, y - r)
      }
      if symbol != "x" {
        path.move_to(x, y - r)
        path.line(x, y + r)
        path.move_to(x - r, y)
        path.line(x + r, y)
      }
    }
    "dash" => path.rect(x - r, y - r / 4, 2 * r, r / 2)
    _ => path.rect(x - r, y - r, 2 * r, 2 * r)
  }
  let reference = path.add(self.obj)
  self.obj.save()
  if fill is Some(color) {
    if stroke {
      self.obj.line(1, 0, 0, 10)
      self.obj.stroke_color(color)
      self.obj.stroke_path(reference)
    } else {
      self.obj.fill_color(color)
      self.obj.fill_path(reference, 0)
    }
  }
  self.obj.restore()
}

///|
fn ChartRenderer::pie(
  self : ChartRenderer,
  p : ChartPlot,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit raise {
  if p.series.length() == 0 {
    return
  }
  let se = p.series[0]
  let mut total = 0.0
  for v in se.vals {
    // The legacy pie includes negative values in its total and sweep.
    // Moving that input to the positive-only shared pie changes the slices.
    if self.validate_only && v < 0 {
      raise DrawingmlInvalid("chart pie has negative values")
    }
    if !v.is_nan() && !v.is_inf() && v > 0 {
      total += v
    }
  }
  if total <= 0 || total.is_inf() {
    return
  }
  let radius = w.min(h) / 2 * 0.95
  let cx = x + w / 2
  let cy = y + h / 2
  if self.validate_only &&
    (
      cx - radius < 0 ||
      cy - radius < 0 ||
      cx + radius > self.w ||
      cy + radius > self.h ||
      Float::from_double(cx - radius) == Float::from_double(cx + radius) ||
      Float::from_double(cy - radius) == Float::from_double(cy + radius)
    ) {
    raise DrawingmlInvalid("chart pie does not fit")
  }
  let mut angle = (p.first_ang - 90) * @math.PI / 180
  let varied : ChartPlot = { ..p, vary: true, kind: "", series: [se], }
  for i, v in se.vals {
    if v.is_nan() || v.is_inf() || v <= 0 {
      continue
    }
    let sweep = v / total * 2 * @math.PI
    let end = angle + sweep
    // BDF stores ellipse angles as Float32. An equal pair encodes no arc.
    if self.validate_only &&
      Float::from_double(end) <= Float::from_double(angle) {
      raise DrawingmlInvalid("chart pie slice collapses at stored precision")
    }
    let path = CrPath::new()
    if p.hole > 0 {
      path.ellipse(cx, cy, radius, angle, end, false)
      path.ellipse(cx, cy, radius * p.hole, end, angle, true)
    } else {
      path.move_to(cx, cy)
      path.ellipse(cx, cy, radius, angle, end, false)
    }
    path.close()
    let fill = self.series_fill(varied, se, i)
    let mut line = self.series_line(varied, se, i)
    if line is None &&
      chart_child(se.sp_pr, "solidFill") is None &&
      chart_child(se.sp_pr, "noFill") is None {
      line = Some({
        color: self.scheme("bg1", 0xffffffffU),
        width: 0.75,
        cap: 0,
        join: 1,
        miter: 8,
        dash: [],
      })
    }
    if self.validate_only {
      guard fill is Some(color) && (color & 255U) != 0 else {
        raise DrawingmlInvalid("chart pie fill is not visible")
      }
      path.validate()
      if line is Some(l) {
        self.set_line(l)
      }
    } else {
      let reference = path.add(self.obj)
      self.obj.save()
      if fill is Some(c) {
        self.obj.fill_color(c)
        self.obj.fill_path(reference, 0)
      }
      if line is Some(l) {
        self.set_line(l)
        self.obj.stroke_path(reference)
      }
      self.obj.restore()
    }
    let lr = if p.hole > 0 { radius * (1 + p.hole) / 2 } else { radius * 0.65 }
    let mid = angle + sweep / 2
    self.pie_label(
      varied,
      se,
      i,
      v,
      v / total,
      cx + lr * @math.cos(mid),
      cy + lr * @math.sin(mid),
    )
    angle = end
  }
}

///|
fn cr_labels(p : ChartPlot, se : ChartSeries) -> ChartNode? {
  match se.d_lbls {
    Some(n) => Some(n)
    None => p.d_lbls
  }
}

///|
fn ChartRenderer::emit_data_label(
  self : ChartRenderer,
  style : ChartTextStyle,
  text : String,
  x : Double,
  y : Double,
  ha : String,
  va : String,
) -> Unit raise {
  if text != "" && self.adapt_data_label is Some(adapt) {
    cr_geometry([x, y, style.size, style.spacing])
    let adjusted = adapt(style, text, x, y, ha, va)
    if adjusted.size != style.size {
      // The output font can have a different advance from the measurement
      // font. Match the legacy image viewport for the restored label only.
      self.obj.save()
      defer self.obj.restore()
      self.obj.clip_rect(
        0.0F,
        0.0F,
        Float::from_double(self.w),
        Float::from_double(self.h),
      )
      self.label(adjusted, text, x, y, ha, va)
      return
    }
    self.label(adjusted, text, x, y, ha, va)
  } else {
    self.label(style, text, x, y, ha, va)
  }
}

///|
fn ChartRenderer::data_label(
  self : ChartRenderer,
  p : ChartPlot,
  se : ChartSeries,
  i : Int32,
  v : Double,
  x : Double,
  y : Double,
  hx : Double,
  hy : Double,
) -> Unit raise {
  let d = cr_labels(p, se)
  if d is None || cr_flag(d, "delete") {
    return
  }
  let parts : Array[String] = []
  if cr_flag(d, "showSerName") {
    parts.push(se.name)
  }
  if cr_flag(d, "showCatName") && i < se.cats.length() {
    parts.push(se.cats[i])
  }
  if cr_flag(d, "showVal") {
    parts.push(
      chart_render_number(
        v,
        chart_attr(chart_child(d, "numFmt"), "formatCode", se.format),
      ),
    )
  }
  if parts.length() == 0 {
    return
  }
  let st = self.style(chart_child(d, "txPr"), self.base_size(), false)
  let text = parts.join(", ")
  if p.kind == "bar" && p.horizontal {
    self.emit_data_label(st, text, hx + 3, hy, "l", "m")
  } else {
    self.emit_data_label(st, text, x, y - 2, "c", "b")
  }
}

///|
fn ChartRenderer::pie_label(
  self : ChartRenderer,
  p : ChartPlot,
  se : ChartSeries,
  i : Int32,
  v : Double,
  fraction : Double,
  x : Double,
  y : Double,
) -> Unit raise {
  let d = cr_labels(p, se)
  if d is None || cr_flag(d, "delete") {
    return
  }
  let parts : Array[String] = []
  if cr_flag(d, "showCatName") && i < se.cats.length() {
    parts.push(se.cats[i])
  }
  if cr_flag(d, "showVal") {
    parts.push(
      chart_render_number(
        v,
        chart_attr(chart_child(d, "numFmt"), "formatCode", se.format),
      ),
    )
  }
  if cr_flag(d, "showPercent") {
    parts.push(chart_render_number(fraction, "0%"))
  }
  if parts.length() > 0 {
    self.emit_data_label(
      self.style(chart_child(d, "txPr"), self.base_size(), false),
      parts.join("\u00a0"),
      x,
      y,
      "c",
      "m",
    )
  }
}
