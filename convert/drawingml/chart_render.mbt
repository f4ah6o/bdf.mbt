// Adapted from bdf-go a5e4d7a6 DrawingML chart.go (MIT).
// Copyright and permission notice: ../../compat/shared_chart/UPSTREAM-LICENSE.
// Ported from shibukawa/bdf a5e4d7a6 converter/internal/ooxml/drawingml/chart.go (MIT).

///|
priv struct ChartRenderer {
  model : ChartModel
  obj : @core.ObjectBuilder
  opt : ChartRenderOptions
  w : Double
  h : Double
  validate_only : Bool
  adapt_data_label : ((ChartTextStyle, String, Double, Double, String, String) -> ChartTextStyle)?
}

///|
fn cr_float(n : ChartNode?, name : String, fallback : Double) -> Double {
  let v = @string.parse_double(chart_attr(n, name, "")) catch { _ => fallback }
  if v.is_nan() || v.is_inf() {
    fallback
  } else {
    v
  }
}

///|
fn cr_value(n : ChartNode?, name : String, fallback : Double) -> Double {
  cr_float(chart_child(n, name), "val", fallback)
}

///|
fn cr_flag(n : ChartNode?, name : String) -> Bool {
  chart_attr(chart_child(n, name), "val", "0") == "1"
}

///|
fn ChartRenderer::base_size(self : ChartRenderer) -> Double {
  cr_float(self.model.base, "sz", 1000) / 100
}

///|
fn ChartRenderer::style(
  self : ChartRenderer,
  tx : ChartNode?,
  size : Double,
  bold : Bool,
) -> ChartTextStyle {
  let node = chart_path(tx, ["p", "pPr", "defRPr"])
  let base = self.model.base
  let family = chart_attr(
    chart_child(node, "latin"),
    "typeface",
    chart_attr(chart_child(base, "latin"), "typeface", self.opt.default_family),
  )
  let color = self.solid(
    chart_child(node, "solidFill"),
    self.solid(chart_child(base, "solidFill"), self.scheme("tx1", 0x000000ffU)),
  )
  {
    family,
    size: cr_float(node, "sz", size * 100) / 100,
    weight: if chart_attr(
        node,
        "b",
        if bold {
          "1"
        } else {
          chart_attr(base, "b", "0")
        },
      ) ==
      "1" {
      700
    } else {
      400
    },
    italic: chart_attr(node, "i", chart_attr(base, "i", "0")) == "1",
    color,
    spacing: cr_float(node, "spc", cr_float(base, "spc", 0)) / 100,
  }
}

///|
fn ChartRenderer::line_height(
  self : ChartRenderer,
  st : ChartTextStyle,
) -> Double raise {
  let height = ((self.opt.ascent)(st) + (self.opt.descent)(st)) * st.size
  cr_geometry([height])
  if height <= 0 {
    raise DrawingmlInvalid("chart text height must be positive")
  }
  height
}

///|
fn ChartRenderer::label(
  self : ChartRenderer,
  st : ChartTextStyle,
  text : String,
  x : Double,
  y : Double,
  ha : String,
  va : String,
) -> Unit raise {
  if text != "" {
    cr_geometry([x, y, st.size, st.spacing])
    if !self.validate_only {
      (self.opt.label)(self.obj, st, text, x, y, ha, va)
    }
  }
}

///|
pub fn render_chart(
  model : ChartModel,
  object : @core.ObjectBuilder,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  options : ChartRenderOptions,
  adapt_data_label? : (ChartTextStyle, String, Double, Double, String, String) -> ChartTextStyle,
) -> Unit raise {
  let ch = {
    model,
    obj: object,
    opt: options,
    w: width,
    h: height,
    validate_only: false,
    adapt_data_label,
  }
  ch.draw_chart(x, y)
}

///|
fn ChartRenderer::draw_chart(
  ch : ChartRenderer,
  x : Double,
  y : Double,
) -> Unit raise {
  let { model, obj: object, opt: options, w: width, h: height, validate_only, .. } = ch
  for v in [x, y, width, height] {
    if v.is_nan() || v.is_inf() || v.abs() > 1000000000 {
      raise DrawingmlInvalid("chart geometry out of range")
    }
  }
  if width <= 0 || height <= 0 {
    return
  }
  if !options.figure {
    let description = model.describe(options.table_id == "")
    if !validate_only {
      object.mark(@core.MARK_FIGURE, description)
      if options.table_id != "" {
        object.mark(@core.MARK_DATA, options.table_id)
      }
    }
  }
  if !validate_only {
    object.save()
    object.translate(Float::from_double(x), Float::from_double(y))
  }
  ch.box(model.root.child("spPr"), 0, 0, width, height)
  let mut top = 7.0
  if !cr_flag(Some(model.chart), "autoTitleDeleted") {
    let title = model.chart.child("title")
    let automatic = title is None &&
      model.plots.length() == 1 &&
      model.plots[0].series.length() == 1
    if chart_path(title, ["tx", "rich"]) is Some(rich) &&
      chart_supported_rich_title(rich) {
      top += ch.draw_rich_title(rich, top)
    } else if title is Some(_) || automatic {
      let text = if title is Some(_) &&
        chart_child(title, "tx") is None &&
        !automatic &&
        !(model.plots.length() == 1 && model.plots[0].series.length() == 1) {
        "Chart Title"
      } else {
        model.title()
      }
      if text != "" {
        let rich = chart_path(title, ["tx", "rich"])
        let st = ch.style(
          if rich is Some(_) {
            rich
          } else {
            chart_child(title, "txPr")
          },
          ch.base_size() * 1.2,
          true,
        )
        if rich is Some(_) {
          // Restricted one-paragraph/one-run body, validated by parse_chart.
          // Upstream layoutText adds the default 3.6pt vertical insets, unlike
          // the ordinary chart label's 4pt trailing gap. Symmetric 7.2pt side
          // insets preserve the centered x, but reduce available wrap width.
          let measured = (options.measure)(st, text)
          cr_geometry([measured])
          if measured > width * 0.8 - 14.4 + 0.000001 {
            raise DrawingmlInvalid("simple rich chart title would wrap")
          }
          ch.label(st, text, width / 2, top + 3.6, "c", "t")
          top += ch.line_height(st) + 7.2
        } else {
          ch.label(st, text, width / 2, top, "c", "t")
          top += ch.line_height(st) + 4
        }
      }
    }
  }
  let plot_drawn = ch.chart_plot(top, paint=true)
  if validate_only && !plot_drawn {
    raise DrawingmlInvalid("chart plot does not fit")
  }
  if !validate_only {
    object.restore()
    if !options.figure {
      object.mark(@core.MARK_END, "")
    }
  }
}

///|
// Both rendering and rich-title preflight use the same plot placement.
// Preflight applies the legend and axes layout without emitting commands.
fn ChartRenderer::chart_plot(
  self : ChartRenderer,
  top : Double,
  paint~ : Bool,
  title_bounds~ : ChartTitleBounds? = None,
) -> Bool raise {
  guard self.model.plots.get(0) is Some(first) else { return false }
  let legend = self.model.chart.child("legend")
  // Rotated titles crossing the ordinary title band can overlap a legend,
  // including an overlay legend. The existing fallback retains that case.
  if title_bounds is Some(title) && legend is Some(_) && title.bottom > top {
    return false
  }
  let (top, bottom, left, right) = match legend {
    Some(legend) => self.legend(legend, top, self.h - 7, 7, self.w - 7, paint~)
    None => (top, self.h - 7, 7, self.w - 7)
  }
  let mut px = left
  let mut py = top
  let mut pw = right - left
  let mut ph = bottom - top
  let mut inner = false
  let plot_area = self.model.plot_area
  let manual = chart_path(Some(plot_area), ["layout", "manualLayout"])
  if chart_child(manual, "w") is Some(_) {
    px = cr_value(manual, "x", 0) * self.w
    py = cr_value(manual, "y", 0) * self.h
    pw = cr_value(manual, "w", 1) * self.w
    ph = cr_value(manual, "h", 1) * self.h
    inner = chart_attr(chart_child(manual, "layoutTarget"), "val", "outer") ==
      "inner"
  }
  if title_bounds is Some(title) && title.overlaps(px, py, px + pw, py + ph) {
    return false
  }
  if first.kind == "pie" || first.kind == "doughnut" {
    if !paint || self.validate_only {
      if !(pw > 0 && ph > 0) {
        return false
      }
      if !paint {
        return true
      }
    }
    self.box(plot_area.child("spPr"), px, py, pw, ph)
    self.pie(first, px, py, pw, ph)
    true
  } else {
    self.axes(px, py, pw, ph, inner, paint~, title_bounds~)
  }
}

///|
priv struct CrPath {
  verbs : Array[Byte]
  coords : Array[Double]
}

///|
fn CrPath::new() -> CrPath {
  { verbs: [], coords: [], }
}

///|
fn CrPath::move_to(self : CrPath, x : Double, y : Double) -> Unit {
  self.verbs.push(0)
  self.coords.push(x)
  self.coords.push(y)
}

///|
fn CrPath::line(self : CrPath, x : Double, y : Double) -> Unit {
  self.verbs.push(1)
  self.coords.push(x)
  self.coords.push(y)
}

///|
fn CrPath::close(self : CrPath) -> Unit {
  self.verbs.push(4)
}

///|
fn CrPath::rect(
  self : CrPath,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  self.verbs.push(5)
  for v in [x, y, w, h] {
    self.coords.push(v)
  }
}

///|
fn CrPath::ellipse(
  self : CrPath,
  x : Double,
  y : Double,
  r : Double,
  a : Double,
  b : Double,
  ccw : Bool,
) -> Unit {
  self.verbs.push(6)
  for v in [x, y, r, r, 0, a, b, if ccw { 1.0 } else { 0.0 }] {
    self.coords.push(v)
  }
}

///|
fn CrPath::validate(self : CrPath) -> Unit raise {
  cr_geometry(self.coords)
}

///|
fn CrPath::add(self : CrPath, obj : @core.ObjectBuilder) -> Int32 raise {
  self.validate()
  obj.add_path(
    @core.Inline({
      verbs: Bytes::from_array(self.verbs),
      coordinates: self.coords,
    }),
  )
}

///|
fn cr_geometry(values : Array[Double]) -> Unit raise {
  for value in values {
    if value.is_nan() || value.is_inf() || value.abs() > 1000000000 {
      raise DrawingmlInvalid("chart generated geometry out of range")
    }
  }
}

///|
// Pure capability preflight for layout-dependent rich-title support. Adapters
// call this before registering tables or writing any object instructions.
pub fn chart_fits(
  model : ChartModel,
  width : Double,
  options : ChartRenderOptions,
  height~ : Double = 1000000000.0,
  origin~ : (Double, Double) = (0, 0),
) -> Bool raise {
  let zero_pie = chart_zero_pie_explosions(model.root) > 0
  if zero_pie && !model.has_drawable_plot() {
    return false
  }
  if model.has_bar_series_shadow(list_only=true) || zero_pie {
    // These subsets previously used the format-specific drawing path.
    return chart_drawing_fits(model, width, options, height, origin) catch {
      _ => false
    }
  }
  chart_layout_fits(model, width, options, height)
}

///|
fn chart_drawing_fits(
  model : ChartModel,
  width : Double,
  options : ChartRenderOptions,
  height : Double,
  origin : (Double, Double),
) -> Bool raise {
  if !chart_layout_fits(model, width, options, height) {
    return false
  }
  let ch : ChartRenderer = {
    model,
    obj: @core.ObjectBuilder::new(),
    opt: options,
    w: width,
    h: height,
    validate_only: true,
    adapt_data_label: None,
  }
  // Walk the actual drawing branches without allocating paths or
  // registering fonts, text, or other resources in the caller's object.
  ch.draw_chart(origin.0, origin.1)
  true
}

///|
fn chart_layout_fits(
  model : ChartModel,
  width : Double,
  options : ChartRenderOptions,
  height : Double,
) -> Bool raise {
  if width.is_nan() ||
    width.is_inf() ||
    width <= 0 ||
    height.is_nan() ||
    height.is_inf() ||
    height <= 0 {
    return false
  }
  let title_deleted = cr_flag(Some(model.chart), "autoTitleDeleted")
  let title = model.chart.child("title")
  let rich = chart_path(title, ["tx", "rich"])
  let check_shadow_plot = model.has_bar_series_shadow()
  let check_plot = check_shadow_plot || model.has_area_series_gradient()
  if (title_deleted || rich is None) && !check_plot {
    return true
  }
  let ch : ChartRenderer = {
    model,
    obj: @core.ObjectBuilder::new(),
    opt: options,
    w: width,
    h: height,
    validate_only: true,
    adapt_data_label: None,
  }
  if (check_plot && !model.has_drawable_plot()) ||
    (check_shadow_plot && !chart_shadow_bar_fills_visible(model)) {
    return false
  }
  if title_deleted {
    return ch.chart_plot(7.0, paint=false)
  }
  guard rich is Some(rich) else {
    // The verified no-title case has no implicit single-series title either.
    return title is None &&
      !(model.plots.length() == 1 && model.plots[0].series.length() == 1) &&
      ch.chart_plot(7.0, paint=false)
  }
  if chart_supported_rich_title(rich) {
    let (lines, title_height) = ch.rich_title_lines(rich) catch {
      _ => return false
    }
    if lines.is_empty() {
      return !check_plot || ch.chart_plot(7.0, paint=false)
    }
    // The title starts 7 points below the chart top even with manual plots.
    if 7.0 + title_height > height + 0.000001 {
      return false
    }
    if ch.title_rotation(rich, 7.0) is Some(rotation) {
      return ch.rotated_title_fits(rotation, lines, 7.0, title_height) catch {
        _ => false
      }
    }
    return !model.has_drawable_plot() ||
      ch.chart_plot(7.0 + title_height, paint=false)
  }
  let st = ch.style(Some(rich), ch.base_size() * 1.2, true)
  let measured = (options.measure)(st, model.title())
  cr_geometry([measured])
  measured <= width * 0.8 - 14.4 + 0.000001 &&
  (!check_plot || ch.chart_plot(7.0 + ch.line_height(st) + 7.2, paint=false))
}

///|
// The worksheet SVG paints ordinary bars even when their shared fill is
// suppressed. Keep that route for shadow charts with unverified visible fills.
fn chart_shadow_bar_fills_visible(model : ChartModel) -> Bool {
  let list = model.has_bar_series_shadow(list_only=true)
  fn visible(style : ChartNode?) -> Bool {
    if chart_child(style, "noFill") is Some(_) ||
      chart_child(style, "grpFill") is Some(_) {
      return false
    }
    if chart_child(style, "solidFill") is Some(fill) {
      return fill.children is [color] &&
        color.name == "srgbClr" &&
        color.children.is_empty() &&
        chart_gradient_hex_rgb(color.attr("val")) is Some(_)
    }
    if chart_child(style, "gradFill") is Some(fill) {
      guard chart_gradient(fill) is Some(gradient) else { return false }
      return if list {
        gradient.stops.all(stop => (stop.color & 255) != 0)
      } else {
        gradient.stops.any(stop => (stop.color & 255) != 0)
      }
    }
    true
  }
  for plot in model.plots {
    if plot.kind != "bar" {
      continue
    }
    for series in plot.series {
      if !visible(series.sp_pr) {
        return false
      }
      for _, style in series.d_pts {
        if !visible(Some(style)) {
          return false
        }
      }
    }
  }
  true
}
