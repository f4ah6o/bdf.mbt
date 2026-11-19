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
  stops : Array[(Double, ChartNode)]
}

///|
// Only gradient fills of bar series and points have both a drawing and a
// legend implementation. Other positions keep their format-specific route.
fn chart_gradient_path(parent : String, child : String) -> String {
  match (parent, child) {
    ("chartSpace", "chart") => "chart"
    ("chart", "plotArea") => "plotArea"
    ("plotArea", "barChart" | "bar3DChart") => "barChart"
    ("barChart", "ser") => "barSeries"
    ("barSeries", "dPt") => "barPoint"
    ("barSeries" | "barPoint", "spPr") => "barStyle"
    ("barStyle", "gradFill") => "gradient"
    _ => ""
  }
}

///|
fn chart_gradient_offset(raw : String) -> Double? {
  let text = raw.trim().to_string()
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
fn chart_linear_geometry(
  gradient : ChartNode,
  linear : ChartNode,
) -> ChartGradientGeometry? {
  if !gradient.attrs.is_empty() ||
    gradient.children.length() != 2 ||
    !linear.children.is_empty() {
    return None
  }
  let angle = chart_int(Some(linear), "ang", -1)
  if angle < 0 || angle >= 21600000 {
    return None
  }
  let scaled = chart_attr(Some(linear), "scaled", "0")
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
  // These optional default attributes are present in Office chart files.
  // Fixed Go uses the same paint with or without them.
  for key, value in gradient.attrs {
    if key != "rotWithShape" || !["0", "1", "false", "true"].contains(value) {
      return None
    }
  }
  if gradient.children.length() != 2 &&
    !(gradient.children.length() == 3 &&
    gradient.child("tileRect") is Some(tile) &&
    tile.attrs.is_empty() &&
    tile.children.is_empty()) {
    return None
  }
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
      chart_gradient_offset(value) is Some(fraction) else {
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
fn chart_gradient(node : ChartNode) -> ChartGradient? {
  guard node.child("gsLst") is Some(list) &&
    list.attrs.is_empty() &&
    list.children.length() >= 2 &&
    list.children.length() <= 16 else {
    return None
  }
  let geometry = match (node.child("lin"), node.child("path")) {
    (Some(linear), None) => chart_linear_geometry(node, linear)
    (None, Some(path)) => chart_radial_geometry(node, path)
    _ => None
  }
  guard geometry is Some(geometry) else { return None }
  let stops = []
  let mut previous = -1.0
  for stop in list.children {
    guard stop.name == "gs" &&
      stop.attrs.length() == 1 &&
      stop.children is [color] &&
      color.name == "srgbClr" &&
      color.attrs.length() == 1 &&
      color.children.is_empty() &&
      chart_gradient_offset(stop.attr("pos")) is Some(offset) &&
      offset > previous else {
      return None
    }
    let rgb = color.attr("val")
    if rgb.length() != 6 ||
      !rgb.iter().all(c => c is ('0'..<='9' | 'A'..<='F' | 'a'..<='f')) {
      return None
    }
    stops.push((offset, stop))
    previous = offset
  }
  Some({ geometry, stops, })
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
  let stops : Array[@core.ColorStop] = gradient.stops.map(stop => {
    let (offset, color) = stop
    {
      offset,
      color: self.solid(Some(color), 0x000000ffU).reinterpret_as_int(),
    }
  })
  self.obj.fill_paint(
    self.obj.add_paint(@core.Gradient(kind, coordinates, stops)),
  )
}
