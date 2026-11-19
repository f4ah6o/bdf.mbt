// Adapted from bdf-go a5e4d7a6 DrawingML fill.go (MIT).
// Copyright and permission notice: ../../compat/shared_chart/UPSTREAM-LICENSE.

///|
priv struct ChartLinearGradient {
  angle : Int32
  scaled : Bool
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
    ("barStyle", "gradFill") => "linear"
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
fn chart_linear_gradient(node : ChartNode) -> ChartLinearGradient? {
  guard node.child("gsLst") is Some(list) && node.child("lin") is Some(linear) else {
    return None
  }
  if !node.attrs.is_empty() ||
    node.children.length() != 2 ||
    !list.attrs.is_empty() ||
    !linear.children.is_empty() ||
    list.children.length() < 2 ||
    list.children.length() > 16 {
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
  Some({ angle, scaled: scaled == "1" || scaled == "true", stops, })
}

///|
fn ChartRenderer::set_linear_fill(
  self : ChartRenderer,
  gradient : ChartLinearGradient,
  width : Double,
  height : Double,
) -> Unit raise {
  // Go rounds the constant expression once, as the sheet renderer does.
  let angle = gradient.angle.to_double() * 2.9088820866572161809e-7
  let mut gx = @math.cos(angle)
  let mut gy = @math.sin(angle)
  if gradient.scaled && width > 0 && height > 0 {
    gx /= width
    gy /= height
  }
  let extent = (gx.abs() * width + gy.abs() * height) / 2
  let length_squared = gx * gx + gy * gy
  let coordinates = if extent == 0 || length_squared == 0 {
    [0.0, 0.0, width, 0.0]
  } else {
    let dx = gx * extent / length_squared
    let dy = gy * extent / length_squared
    let cx = width / 2
    let cy = height / 2
    [cx - dx, cy - dy, cx + dx, cy + dy]
  }
  cr_geometry(coordinates)
  let stops : Array[@core.ColorStop] = gradient.stops.map(stop => {
    let (offset, color) = stop
    {
      offset,
      color: self.solid(Some(color), 0x000000ffU).reinterpret_as_int(),
    }
  })
  self.obj.fill_paint(self.obj.add_paint(@core.Gradient(0, coordinates, stops)))
}
