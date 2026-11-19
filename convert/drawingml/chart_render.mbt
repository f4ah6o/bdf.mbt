// Adapted from bdf-go a5e4d7a6 DrawingML chart.go (MIT).
// Copyright and permission notice: ../../compat/shared_chart/UPSTREAM-LICENSE.
// Ported from shibukawa/bdf a5e4d7a6 converter/internal/ooxml/drawingml/chart.go (MIT).

///|
struct ChartRenderer {
  model : ChartModel
  obj : @core.ObjectBuilder
  opt : ChartRenderOptions
  w : Double
  h : Double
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
  cr_geometry([x, y, st.size, st.spacing])
  if text != "" {
    (self.opt.label)(self.obj, st, text, x, y, ha, va)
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
) -> Unit raise {
  for v in [x, y, width, height] {
    if v.is_nan() || v.is_inf() || v.abs() > 1000000000 {
      raise DrawingmlInvalid("chart geometry out of range")
    }
  }
  if width <= 0 || height <= 0 {
    return
  }
  let ch = { model, obj: object, opt: options, w: width, h: height, }
  if !options.figure {
    object.mark(@core.MARK_FIGURE, model.describe(options.table_id == ""))
    if options.table_id != "" {
      object.mark(@core.MARK_DATA, options.table_id)
    }
  }
  object.save()
  object.translate(Float::from_double(x), Float::from_double(y))
  ch.box(model.root.child("spPr"), 0, 0, width, height)
  let mut top = 7.0
  let mut bottom = height - 7
  let mut left = 7.0
  let mut right = width - 7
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
  if model.chart.child("legend") is Some(lg) && model.plots.length() > 0 {
    let bounds = ch.legend(lg, top, bottom, left, right)
    top = bounds.0
    bottom = bounds.1
    left = bounds.2
    right = bounds.3
  }
  if model.plots.length() > 0 {
    let mut px = left
    let mut py = top
    let mut pw = right - left
    let mut ph = bottom - top
    let mut inner = false
    let manual = chart_path(Some(model.plot_area), ["layout", "manualLayout"])
    if chart_child(manual, "w") is Some(_) {
      px = cr_value(manual, "x", 0) * width
      py = cr_value(manual, "y", 0) * height
      pw = cr_value(manual, "w", 1) * width
      ph = cr_value(manual, "h", 1) * height
      inner = chart_attr(chart_child(manual, "layoutTarget"), "val", "outer") ==
        "inner"
    }
    let kind = model.plots[0].kind
    if kind == "pie" || kind == "doughnut" {
      ch.box(model.plot_area.child("spPr"), px, py, pw, ph)
      ch.pie(model.plots[0], px, py, pw, ph)
    } else {
      ch.axes(px, py, pw, ph, inner)
    }
  }
  object.restore()
  if !options.figure {
    object.mark(@core.MARK_END, "")
  }
}

///|
struct CrPath {
  verbs : Array[Byte]
  coords : Array[Double]
}

///|
fn CrPath::new() -> CrPath {
  { verbs: [], coords: [], }
}

///|
fn CrPath::move(self : CrPath, x : Double, y : Double) -> Unit {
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
fn CrPath::add(self : CrPath, obj : @core.ObjectBuilder) -> Int32 raise {
  cr_geometry(self.coords)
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
) -> Bool raise {
  if width.is_nan() ||
    width.is_inf() ||
    width <= 0 ||
    height.is_nan() ||
    height.is_inf() ||
    height <= 0 {
    return false
  }
  if cr_flag(Some(model.chart), "autoTitleDeleted") {
    return true
  }
  guard chart_path(model.chart.child("title"), ["tx", "rich"]) is Some(rich) else {
    return true
  }
  let ch : ChartRenderer = {
    model,
    obj: @core.ObjectBuilder::new(),
    opt: options,
    w: width,
    h: height,
  }
  if chart_supported_rich_title(rich) {
    let (lines, title_height) = ch.rich_title_lines(rich) catch {
      _ => return false
    }
    if lines.is_empty() {
      return true
    }
    // The title starts 7 points below the chart top even with manual plots.
    if 7.0 + title_height > height + 0.000001 {
      return false
    }
    let manual = chart_path(Some(model.plot_area), ["layout", "manualLayout"])
    if !model.has_drawable_plot() || chart_child(manual, "w") is Some(_) {
      return true
    }
    // Leave room for the usual top/bottom plot padding and an axis label
    // line. Falling back retains plot output in shallow drawing anchors.
    let axis_line = match model.plots[0].kind {
      "pie" | "doughnut" => 0.0
      _ => ch.line_height(ch.style(None, ch.base_size(), false)) + 4
    }
    return title_height + 14 + axis_line < height
  }
  let st=ch.style(Some(rich),ch.base_size()*1.2,true)
  let measured=(options.measure)(st,model.title())
  cr_geometry([measured])
  measured <= width*0.8-14.4+0.000001
}
