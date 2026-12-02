// Adapted from bdf-go a5e4d7a6 DrawingML fill.go (MIT).
// Copyright and permission notice: ../../compat/shared_chart/UPSTREAM-LICENSE.

///|
priv enum ChartGradientGeometry {
  Linear(Int32, Bool)
  Radial(Double, Double, Double, Double)
}

///|
priv struct ChartGradient {
  geometry : ChartGradientGeometry
  stops : Array[@core.ColorStop]
}

///|
// Track the chart locations with explicitly supported drawing styles.
fn chart_gradient_path(parent : String, child : String) -> String {
  match (parent, child) {
    ("chartSpace", "chart") => "chart"
    ("chart", "plotArea") => "plotArea"
    ("chartSpace" | "plotArea", "spPr") => "backgroundStyle"
    ("backgroundStyle", "gradFill") => "backgroundGradient"
    ("plotArea", "areaChart") => "areaChart"
    ("areaChart", "ser") => "areaSeries"
    ("areaSeries", "spPr") => "areaSeriesStyle"
    ("areaSeriesStyle", "gradFill") => "areaGradient"
    ("plotArea", "barChart") => "barChart"
    ("plotArea", "bar3DChart") => "bar3DChart"
    ("barChart", "ser") => "barSeries"
    ("bar3DChart", "ser") => "bar3DSeries"
    ("barSeries" | "bar3DSeries", "dPt") => "barPoint"
    ("barSeries", "spPr") => "barSeriesStyle"
    ("bar3DSeries" | "barPoint", "spPr") => "barStyle"
    ("barSeriesStyle" | "barStyle", "gradFill") => "gradient"
    ("barSeriesStyle", "effectDag") => "barSeriesEffect"
    ("barSeriesStyle", "effectLst") => "barSeriesShadowList"
    _ => ""
  }
}

///|
fn chart_background_outline_supported(style : ChartNode) -> Bool {
  // Leave compound or styled outlines on the established background route.
  guard style.attrs.is_empty() else { return false }
  guard style.child("ln") is Some(line) else {
    return style.children.length() == 1
  }
  guard style.children.length() == 2 &&
    line.attrs.length() == 1 &&
    line.children is [fill] &&
    fill.name == "solidFill" &&
    fill.attrs.is_empty() &&
    fill.children is [color] &&
    color.name == "srgbClr" &&
    color.attrs.length() == 1 &&
    color.children.is_empty() else {
    return false
  }
  let width = @string.parse_int64(line.attr("w")) catch { _ => return false }
  let rgb = color.attr("val")
  width > 0L && width <= 12700000000000L &&
  rgb.length() == 6 &&
  rgb.iter().all(c => c is ('0'..<='9' | 'A'..<='F' | 'a'..<='f'))
}

///|
fn chart_gradient_fraction(raw : String) -> Double? {
  let text = raw.trim().to_owned()
  let percent = text.has_suffix("%")
  let number = if percent { text[:text.length() - 1].to_owned() } else { text }
  let value = @string.parse_double(number) catch { _ => return None }
  let offset = value / (if percent { 100.0 } else { 100000.0 })
  if offset >= 0 && offset <= 1 {
    Some(offset)
  } else {
    None
  }
}

///|
fn chart_gradient_geometry_metadata(
  gradient : ChartNode,
  required_children : Int32,
) -> Bool {
  // Go does not use rotWithShape or an empty tile rectangle in gradientPaint.
  for key, value in gradient.attrs {
    if key != "rotWithShape" || !["0", "1", "false", "true"].contains(value) {
      return false
    }
  }
  gradient.children.length() == required_children ||
  (gradient.children.length() == required_children + 1 &&
  gradient.child("tileRect") is Some(tile) &&
  tile.attrs.is_empty() &&
  tile.children.is_empty())
}

///|
fn chart_linear_geometry(
  gradient : ChartNode,
  linear : ChartNode?,
) -> ChartGradientGeometry? {
  guard linear is Some(linear) else {
    return if chart_gradient_geometry_metadata(gradient, 1) {
      Some(Linear(0, false))
    } else {
      None
    }
  }
  if !chart_gradient_geometry_metadata(gradient, 2) ||
    !linear.children.is_empty() {
    return None
  }
  let angle = @string.parse_int(linear.attr("ang", default="0")) catch {
    _ => return None
  }
  if angle < 0 || angle >= 21600000 {
    return None
  }
  let scaled = linear.attr("scaled", default="0")
  if !["0", "1", "false", "true"].contains(scaled) {
    return None
  }
  for key, _ in linear.attrs {
    if key != "ang" && key != "scaled" {
      return None
    }
  }
  Some(Linear(angle, scaled == "1" || scaled == "true"))
}

///|
fn chart_radial_geometry(
  gradient : ChartNode,
  path : ChartNode,
) -> ChartGradientGeometry? {
  guard chart_gradient_geometry_metadata(gradient, 2) else { return None }
  for key, value in path.attrs {
    if key != "path" || !["circle", "rect", "shape"].contains(value) {
      return None
    }
  }
  if path.children.is_empty() {
    return Some(Radial(0.0, 0.0, 0.0, 0.0))
  }
  guard path.children is [rect] &&
    rect.name == "fillToRect" &&
    rect.children.is_empty() else {
    return None
  }
  let fractions : Map[String, Double] = Map([])
  for key, value in rect.attrs {
    guard ["l", "t", "r", "b"].contains(key) &&
      chart_gradient_fraction(value) is Some(fraction) else {
      return None
    }
    fractions[key] = fraction
  }
  Some(
    Radial(
      fractions.get("l").unwrap_or(0.0),
      fractions.get("t").unwrap_or(0.0),
      fractions.get("r").unwrap_or(0.0),
      fractions.get("b").unwrap_or(0.0),
    ),
  )
}

///|
fn chart_gradient_hex_rgb(rgb : String) -> Int32? {
  guard rgb.length() == 6 &&
    rgb.iter().all(c => c is ('0'..<='9' | 'A'..<='F' | 'a'..<='f')) else {
    return None
  }
  Some(@string.parse_int(rgb, radix=16)) catch { _ => None }
}

///|
fn chart_gradient_linear_channel(value : Double) -> Double {
  if value <= 0.0031308 {
    value * 12.92
  } else {
    1.055 * @math.pow(value, 1.0 / 2.4) - 0.055
  }
}

///|
fn chart_gradient_hsl_rgb(color : ChartNode) -> Int32? {
  let angle = @string.parse_int(color.attr("hue")) catch { _ => return None }
  guard angle >= 0 && angle < 21600000 &&
    chart_gradient_fraction(color.attr("sat")) is Some(saturation) &&
    chart_gradient_fraction(color.attr("lum")) is Some(lightness) else {
    return None
  }
  let hue = angle.to_double() / 60000.0 / 360.0
  // Keep the fixed Go channel evaluation order and wrap in [0, 1).
  let rgb = if saturation == 0 {
    cr_rgba(lightness, lightness, lightness, 1.0)
  } else {
    let q = if lightness < 0.5 {
      lightness * (1.0 + saturation)
    } else {
      lightness + saturation - lightness * saturation
    }
    let p = 2.0 * lightness - q
    fn channel(turn : Double) -> Double {
      let t = turn - turn.floor()
      if t < 1.0 / 6.0 {
        p + (q - p) * 6.0 * t
      } else if t < 0.5 {
        q
      } else if t < 2.0 / 3.0 {
        p + (q - p) * (2.0 / 3.0 - t) * 6.0
      } else {
        p
      }
    }
    cr_rgba(channel(hue + 1.0 / 3.0), channel(hue), channel(hue - 1.0 / 3.0), 1.0)
  }
  Some((rgb >> 8).reinterpret_as_int())
}

///|
fn chart_gradient_rgb(color : ChartNode) -> Int32? {
  match color.name {
    "srgbClr" if color.attrs.length() == 1 =>
      chart_gradient_hex_rgb(color.attr("val"))
    "sysClr" if color.attr("val") != "" => {
      match color.attrs.get("lastClr") {
        Some(last) if color.attrs.length() == 2 => chart_gradient_hex_rgb(last)
        None if color.attrs.length() == 1 =>
          // These system colors default to white in the fixed Go renderer.
          Some(
            if ["window", "btnHighlight", "highlightText", "menu", "info"].contains(color.attr("val")) {
              0xffffff
            } else {
              0
            },
          )
        _ => None
      }
    }
    "scrgbClr" if color.attrs.length() == 3 => {
      guard chart_gradient_fraction(color.attr("r")) is Some(r) &&
        chart_gradient_fraction(color.attr("g")) is Some(g) &&
        chart_gradient_fraction(color.attr("b")) is Some(b) else {
        return None
      }
      let rgb = cr_rgba(
        chart_gradient_linear_channel(r),
        chart_gradient_linear_channel(g),
        chart_gradient_linear_channel(b),
        1.0,
      )
      Some((rgb >> 8).reinterpret_as_int())
    }
    "hslClr" if color.attrs.length() == 3 => chart_gradient_hsl_rgb(color)
    _ => None
  }
}

///|
fn chart_gradient_stop(node : ChartNode) -> @core.ColorStop? {
  guard node.name == "gs" &&
    node.attrs.length() == 1 &&
    node.children is [color] &&
    chart_gradient_fraction(node.attr("pos")) is Some(offset) &&
    chart_gradient_rgb(color) is Some(value) else {
    return None
  }
  let opacity = match color.children {
    [] => 1.0
    [alpha] if alpha.name == "alpha" &&
      alpha.children.is_empty() &&
      alpha.attrs.length() == 1 => {
      guard chart_gradient_fraction(alpha.attr("val")) is Some(opacity) else {
        return None
      }
      opacity
    }
    _ => return None
  }
  Some({ offset, color: (value << 8) | (opacity * 255).round().to_int(), })
}

///|
fn chart_gradient(node : ChartNode) -> ChartGradient? {
  guard node.child("gsLst") is Some(list) &&
    list.attrs.is_empty() &&
    !list.children.is_empty() &&
    list.children.length() <= 16 else {
    return None
  }
  let geometry = match (node.child("lin"), node.child("path")) {
    (linear, None) => chart_linear_geometry(node, linear)
    (None, Some(path)) => chart_radial_geometry(node, path)
    _ => None
  }
  guard geometry is Some(geometry) else { return None }
  let ordered : Array[(@core.ColorStop, Int32)] = []
  for index, child in list.children {
    guard chart_gradient_stop(child) is Some(stop) else { return None }
    ordered.push((stop, index))
  }
  // Go stably sorts the full-precision positions, then encodes them as f32.
  // Preserve order at equal positions so the color jump keeps its direction.
  ordered.sort_by((a, b) => {
    if a.0.offset == b.0.offset {
      a.1.compare(b.1)
    } else {
      a.0.offset.compare(b.0.offset)
    }
  })
  Some({ geometry, stops: ordered.map(entry => entry.0), })
}

///|
fn chart_srgb_gradient(node : ChartNode) -> ChartGradient? {
  guard node.child("gsLst") is Some(list) &&
    list.children.all(stop => {
      stop.children is [color] && color.name == "srgbClr"
    }) else {
    return None
  }
  chart_gradient(node)
}

///|
fn chart_linear_coordinates(
  angle_units : Int32,
  scaled : Bool,
  width : Double,
  height : Double,
) -> Array[Double] {
  // Go rounds the constant expression once, as the sheet renderer does.
  let angle = angle_units.to_double() * 2.9088820866572161809e-7
  let mut gx = @math.cos(angle)
  let mut gy = @math.sin(angle)
  if scaled && width > 0 && height > 0 {
    gx /= width
    gy /= height
  }
  let extent = (gx.abs() * width + gy.abs() * height) / 2
  let length_squared = gx * gx + gy * gy
  if extent == 0 || length_squared == 0 {
    [0.0, 0.0, width, 0.0]
  } else {
    let dx = gx * extent / length_squared
    let dy = gy * extent / length_squared
    let cx = width / 2
    let cy = height / 2
    [cx - dx, cy - dy, cx + dx, cy + dy]
  }
}

///|
fn ChartRenderer::set_gradient_fill(
  self : ChartRenderer,
  gradient : ChartGradient,
  width : Double,
  height : Double,
) -> Unit raise {
  if gradient.stops is [stop] {
    if !self.validate_only {
      self.obj.fill_color(stop.color.reinterpret_as_uint())
    }
    return
  }
  let (kind, coordinates) = match gradient.geometry {
    Linear(angle, scaled) =>
      (0, chart_linear_coordinates(angle, scaled, width, height))
    Radial(left, top, right, bottom) => {
      let cx = width * (left + (1.0 - right)) / 2
      let cy = height * (top + (1.0 - bottom)) / 2
      // For a center inside the bar, the farthest corner combines the
      // larger distance on each axis. Go uses this half-diagonal for
      // rect/shape paths, and the equivalent corner search for circle.
      let radius = @math.hypot(cx.max(width - cx), cy.max(height - cy))
      (1, [cx, cy, 0.0, cx, cy, radius])
    }
  }
  cr_geometry(coordinates)
  if !self.validate_only {
    self.obj.fill_paint(
      self.obj.add_paint(@core.Gradient(kind, coordinates, gradient.stops)),
    )
  }
}
