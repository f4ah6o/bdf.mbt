// Adapted from bdf-go a5e4d7a6 DrawingML chart.go (MIT).
// Copyright and permission notice: ../../compat/shared_chart/UPSTREAM-LICENSE.

///|
priv struct CrLine {
  color : UInt32
  width : Double
  cap : Byte
  join : Byte
  miter : Double
  dash : Array[Float]
}

///|
fn ChartRenderer::scheme(
  self : ChartRenderer,
  name : String,
  fallback : UInt32,
) -> UInt32 {
  self.opt.theme
  .get(name)
  .unwrap_or(
    match name {
      "bg1" | "lt1" => 0xffffffffU
      "tx1" | "dk1" => 0x000000ffU
      _ => fallback
    },
  )
}

///|
fn cr_rgba(r : Double, g : Double, b : Double, a : Double) -> UInt32 {
  fn byte(v : Double) -> UInt32 {
    (v.max(0).min(1) * 255).round().to_uint()
  }
  (byte(r) << 24) | (byte(g) << 16) | (byte(b) << 8) | byte(a)
}

///|
fn cr_lum(c : UInt32, m : Double, off : Double) -> UInt32 {
  let r = ((c >> 24) & 255).to_double() / 255
  let g = ((c >> 16) & 255).to_double() / 255
  let b = ((c >> 8) & 255).to_double() / 255
  let hi = r.max(g).max(b)
  let lo = r.min(g).min(b)
  let l = (hi + lo) / 2
  let mut hue = 0.0
  let mut sat = 0.0
  if hi != lo {
    let d = hi - lo
    sat = if l > 0.5 { d / (2 - hi - lo) } else { d / (hi + lo) }
    hue = if hi == r {
      (g - b) / d + (if g < b { 6.0 } else { 0.0 })
    } else if hi == g {
      (b - r) / d + 2
    } else {
      (r - g) / d + 4
    }
    hue /= 6
  }
  let light = (l * m + off).max(0).min(1)
  let q = if light < 0.5 {
    light * (1 + sat)
  } else {
    light + sat - light * sat
  }
  let p = 2.0 * light - q
  fn channel(t0 : Double) -> Double {
    let t = if t0 < 0 { t0 + 1 } else if t0 > 1 { t0 - 1 } else { t0 }
    if t < 1.0 / 6 {
      p + (q - p) * 6 * t
    } else if t < 0.5 {
      q
    } else if t < 2.0 / 3 {
      p + (q - p) * (2.0 / 3 - t) * 6
    } else {
      p
    }
  }
  cr_rgba(
    channel(hue + 1.0 / 3),
    channel(hue),
    channel(hue - 1.0 / 3),
    (c & 255).to_double() / 255,
  )
}

///|
fn ChartRenderer::auto_color(self : ChartRenderer, index : Int32) -> UInt32 {
  let i = index.max(0)
  let palette = [
    0x4472c4ffU, 0xed7d31ffU, 0xa5a5a5ffU, 0xffc000ffU, 0x5b9bd5ffU, 0x70ad47ffU,
  ]
  let color = self.scheme("accent" + (i % 6 + 1).to_string(), palette[i % 6])
  match i / 6 % 6 {
    1 => cr_lum(color, 0.6, 0)
    2 => cr_lum(color, 0.8, 0.2)
    3 => cr_lum(color, 0.8, 0)
    4 => cr_lum(color, 0.6, 0.4)
    5 => cr_lum(color, 0.5, 0)
    _ => color
  }
}

///|
fn ChartRenderer::solid(
  self : ChartRenderer,
  fill : ChartNode?,
  fallback : UInt32,
) -> UInt32 {
  let node = match fill {
    Some(n) if n.children.length() > 0 => Some(n.children[0])
    _ => None
  }
  let mut color = fallback
  if node is Some(n) {
    if n.name == "schemeClr" {
      color = self.scheme(n.attr("val"), fallback)
    }
    if n.name == "srgbClr" || n.name == "sysClr" {
      let s = n.attr(if n.name == "sysClr" { "lastClr" } else { "val" })
      if s.length() == 6 {
        let mut value = 0U
        let mut valid = true
        for ch in s {
          let k = ch.to_int()
          let digit = if k >= 48 && k <= 57 {
            k - 48
          } else if k >= 65 && k <= 70 {
            k - 55
          } else if k >= 97 && k <= 102 {
            k - 87
          } else {
            -1
          }
          if digit < 0 {
            valid = false
          } else {
            value = (value << 4) | digit.reinterpret_as_uint()
          }
        }
        if valid {
          color = (value << 8) | 255
        }
      }
    }
    // Luminance transforms act on HSL, not independently on RGB channels.
    let mut mod = 1.0
    let mut off = 0.0
    for transform in n.children {
      let v = cr_float(Some(transform), "val", 100000) / 100000
      match transform.name {
        "lumMod" => mod *= v
        "lumOff" => off += v
        "alpha" =>
          color = (color & 0xffffff00U) |
            (v.max(0).min(1) * 255).round().to_uint()
        _ => ()
      }
    }
    color = cr_lum(color, mod, off)
  }
  color
}

///|
fn ChartRenderer::fill(
  self : ChartRenderer,
  sp : ChartNode?,
  fallback : UInt32?,
) -> UInt32? {
  if chart_child(sp, "noFill") is Some(_) {
    None
  } else {
    match chart_child(sp, "solidFill") {
      Some(n) => Some(self.solid(Some(n), fallback.unwrap_or(0x000000ffU)))
      None => fallback
    }
  }
}

///|
fn ChartRenderer::series_fill(
  self : ChartRenderer,
  p : ChartPlot,
  se : ChartSeries,
  point : Int32,
) -> UInt32? {
  let auto = self.auto_color(
    if p.vary && p.series.length() == 1 {
      point
    } else {
      se.idx
    },
  )
  let base = self.fill(se.sp_pr, Some(auto))
  self.fill(se.d_pts.get(point), base)
}

///|
fn ChartRenderer::line_style(
  self : ChartRenderer,
  node : ChartNode?,
  fallback : CrLine?,
) -> CrLine? {
  if node is None {
    return fallback
  }
  if chart_child(node, "noFill") is Some(_) {
    return None
  }
  if chart_child(node, "solidFill") is None && fallback is None {
    return None
  }
  let default : CrLine = fallback.unwrap_or({
    color: 0x000000ffU,
    width: 0.75,
    cap: 0,
    join: 0,
    miter: 8,
    dash: [],
  })
  let width = cr_float(node, "w", default.width * 12700) / 12700
  let cap : Byte = match chart_attr(node, "cap", "") {
    "rnd" => 1
    "sq" => 2
    _ => default.cap
  }
  let join : Byte = if chart_child(node, "round") is Some(_) {
    1
  } else if chart_child(node, "bevel") is Some(_) {
    2
  } else {
    default.join
  }
  let dash : Array[Double] = match
    chart_attr(chart_child(node, "prstDash"), "val", "") {
    "dot" | "sysDot" => [1, 1]
    "dash" | "sysDash" => [3, 1]
    "lgDash" => [8, 3]
    "dashDot" | "sysDashDot" => [3, 1, 1, 1]
    "lgDashDot" => [8, 3, 1, 3]
    "lgDashDotDot" | "sysDashDotDot" => [8, 3, 1, 3, 1, 3]
    _ => []
  }
  Some({
    color: self.solid(chart_child(node, "solidFill"), default.color),
    width,
    cap,
    join,
    miter: cr_float(chart_child(node, "miter"), "lim", default.miter * 100000) /
    100000,
    dash: dash.map(v => Float::from_double(v * width)),
  })
}

///|
fn ChartRenderer::series_line(
  self : ChartRenderer,
  p : ChartPlot,
  se : ChartSeries,
  point : Int32,
) -> CrLine? {
  // resolveLine walks point properties before series properties. A missing
  // paint is not black: line and scatter charts receive an automatic stroke.
  let nodes : Array[ChartNode] = []
  if chart_child(se.d_pts.get(point), "ln") is Some(n) {
    nodes.push(n)
  }
  if chart_child(se.sp_pr, "ln") is Some(n) {
    nodes.push(n)
  }
  let attrs : Map[String, String] = Map([])
  let children : Array[ChartNode] = []
  let names : Map[String, Bool] = Map([])
  let mut paint : ChartNode? = None
  for node in nodes {
    for name, value in node.attrs {
      if !attrs.contains(name) {
        attrs[name] = value
      }
    }
    for child in node.children {
      if ["solidFill", "noFill"].contains(child.name) && paint is None {
        paint = Some(child)
      }
      if !names.contains(child.name) {
        children.push(child)
        names[child.name] = true
      }
    }
  }
  if paint is Some(paint_node) {
    if paint_node.name == "noFill" {
      return None
    }
    // The first fill in the precedence chain wins, including an overridden
    // lower-priority noFill. Keep only the selected paint in the merged node.
    let selected = children.filter(n => {
      n.name != "solidFill" && n.name != "noFill"
    })
    selected.push(paint_node)
    let merged : ChartNode = {
      name: "ln",
      attrs,
      text: "",
      children: selected,
    }
    return self.line_style(Some(merged), None)
  }
  if p.kind != "line" && p.kind != "scatter" {
    return None
  }
  Some({
    color: self.auto_color(se.idx),
    width: cr_float(
      Some({ name: "ln", attrs, text: "", children: [], }),
      "w",
      2.25 * 12700,
    ) /
    12700,
    cap: 1,
    join: 1,
    miter: 8,
    dash: [],
  })
}

///|
fn ChartRenderer::set_line(self : ChartRenderer, line : CrLine) -> Unit raise {
  cr_geometry([line.width, line.miter])
  if self.validate_only {
    return
  }
  self.obj.line(
    Float::from_double(line.width),
    line.cap,
    line.join,
    Float::from_double(line.miter),
  )
  if line.dash.length() > 0 {
    self.obj.dash(line.dash, 0)
  }
  self.obj.stroke_color(line.color)
}

///|
fn ChartRenderer::stroke(
  self : ChartRenderer,
  line : CrLine?,
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
) -> Unit raise {
  if line is Some(l) {
    let path = CrPath::new()
    path.move_to(x0, y0)
    path.line(x1, y1)
    if self.validate_only {
      self.set_line(l)
      path.validate()
      return
    }
    self.obj.save()
    self.set_line(l)
    self.obj.stroke_path(path.add(self.obj))
    self.obj.restore()
  }
}

///|
fn ChartRenderer::box(
  self : ChartRenderer,
  sp : ChartNode?,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit raise {
  let fill = self.fill(sp, None)
  let line = self.line_style(chart_child(sp, "ln"), None)
  let gradient = chart_child(sp, "gradFill").bind(chart_srgb_gradient)
  if fill is None && line is None && gradient is None {
    return
  }
  self.rect(fill, line, x, y, w, h, gradient~)
}

///|
fn ChartRenderer::rect(
  self : ChartRenderer,
  fill : UInt32?,
  line : CrLine?,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  gradient~ : ChartGradient? = None,
) -> Unit raise {
  cr_geometry([x, y, w, h])
  if self.validate_only {
    if gradient is Some(g) {
      self.set_gradient_fill(g, w, h)
    }
    if line is Some(l) {
      self.set_line(l)
    }
    return
  }
  self.obj.save()
  self.obj.translate(Float::from_double(x), Float::from_double(y))
  let path = CrPath::new()
  path.rect(0, 0, w, h)
  let reference = path.add(self.obj)
  if gradient is Some(gradient) {
    self.set_gradient_fill(gradient, w, h)
    self.obj.fill_path(reference, 0)
  } else if fill is Some(c) {
    self.obj.fill_color(c)
    self.obj.fill_path(reference, 0)
  }
  if line is Some(l) {
    self.obj.save()
    self.set_line(l)
    self.obj.stroke_path(reference)
    self.obj.restore()
  }
  self.obj.restore()
}
