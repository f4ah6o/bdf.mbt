///|
fn ps_color_values(color : Int32, gray : Bool) -> String raise {
  let r = ((color >> 24) & 255).to_double() / 255
  let g = ((color >> 16) & 255).to_double() / 255
  let b = ((color >> 8) & 255).to_double() / 255
  if gray {
    ps_num(0.2126 * r + 0.7152 * g + 0.0722 * b)
  } else {
    ps_numbers([r, g, b])
  }
}

///|
fn ps_color(color : Int32, gray : Bool) -> String raise {
  ps_color_values(color, gray) + (if gray { " g" } else { " rg" })
}

///|
fn ps_gradient(paint : @core.Paint, gray : Bool) -> String raise {
  guard paint is @core.Gradient(kind, coords, raw) else {
    raise Unsupported("pattern requires raster flattening")
  }
  if kind == 2 {
    raise Unsupported("conic gradient requires raster flattening")
  }
  if raw.length() == 0 {
    return ""
  }
  if raw.length() > 256 {
    raise Limit("gradient stops")
  }
  let stops : Array[@core.ColorStop] = []
  for stop in raw {
    ignore(ps_num(stop.offset))
    if (stop.color & 255) != 255 {
      raise Unsupported("gradient alpha requires raster flattening")
    }
    stops.push({ offset: ps_max(0, ps_min(1, stop.offset)), color: stop.color, })
  }
  stops.sort_by((a, b) => a.offset.compare(b.offset))
  // Hard-stop coincident offsets need a discontinuous function, not epsilon drift.
  for i in 1..<stops.length() {
    if stops[i].offset == stops[i - 1].offset {
      raise Unsupported("coincident gradient stops")
    }
  }
  let c = coords.copy()
  if (kind == 0 && c.length() != 4) || (kind == 1 && c.length() != 6) {
    raise Invalid("gradient coordinates")
  }
  for n in c {
    ignore(ps_num(n))
  }
  if kind == 0 && c[0] == c[2] && c[1] == c[3] {
    return ""
  }
  if kind == 1 {
    c[2] = ps_max(0, c[2])
    c[5] = ps_max(0, c[5])
    if c[0] == c[3] && c[1] == c[4] && c[2] == c[5] {
      return ""
    }
  }
  if stops[0].offset > 0 {
    stops.insert(0, { offset: 0, color: stops[0].color, })
  }
  if stops[stops.length() - 1].offset < 1 {
    stops.push({ offset: 1, color: stops[stops.length() - 1].color, })
  }
  let functions : Array[String] = []
  let bounds : Array[String] = []
  let encode : Array[String] = []
  for i in 0..<(stops.length() - 1) {
    functions.push(
      "<< /FunctionType 2 /Domain [0 1] /C0 [" +
      ps_color_values(stops[i].color, gray) +
      "] /C1 [" +
      ps_color_values(stops[i + 1].color, gray) +
      "] /N 1 >>",
    )
    encode.push("0 1")
    if i > 0 {
      bounds.push(ps_num(stops[i].offset))
    }
  }
  let function = if functions.length() == 1 {
    functions[0]
  } else {
    "<< /FunctionType 3 /Domain [0 1] /Functions [" +
    functions.join(" ") +
    "] /Bounds [" +
    bounds.join(" ") +
    "] /Encode [" +
    encode.join(" ") +
    "] >>"
  }
  "<< /ShadingType " +
  (if kind == 0 { "2" } else { "3" }) +
  " /ColorSpace " +
  (if gray { "/DeviceGray" } else { "/DeviceRGB" }) +
  " /Coords [" +
  ps_numbers(c) +
  "] /Function " +
  function +
  " /Extend [true true] >> shfill\n"
}
