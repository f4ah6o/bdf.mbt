///|
let conic_steps = 180

///|
let conic_radius = 16384.0

///|
// Strictly inside the quantized fan: radius*cos(pi/180) > 16381.50,
// before a worst-case coordinate quantization of 0.000011 points.
let conic_covered_radius = 16380.0

///|
let conic_decode_half = 32768.0

///|
let conic_mesh_limit = 128

///|
// A conic pattern uses the tracked CTM. A rounded or non-PDF operand in
// any serialized transform would invalidate that CTM even if its final
// determinant looks regular (for example after subsequent large scales).
fn ContentState::keep_conic_transform(
  self : ContentState,
  operands : Array[Double],
) -> Unit {
  if self.gs.conic_transform_exact {
    for operand in operands {
      let text = num(operand)
      if (operand != 0.0 && operand.abs() < 0.000001) ||
        operand.abs() > 1000000.0 ||
        text.contains("e") ||
        text.contains("E") {
        self.gs.conic_transform_exact = false
        return
      }
    }
  }
}

///|
fn conic_parameters(
  state : ContentState,
  coordinates : Array[Double],
  stops : Array[@core.ColorStop],
) -> Bool {
  if coordinates.length() != 3 ||
    !pdf_finite(coordinates) ||
    coordinates[0].abs() > 2.0 * @math.PI ||
    coordinates[1].abs() > 32768.0 ||
    coordinates[2].abs() > 32768.0 ||
    stops.length() < 2 ||
    stops.length() > 64 ||
    state.gs.alpha != 1.0 ||
    !state.gs.conic_transform_exact ||
    state.resources.conic_meshes >= conic_mesh_limit {
    return false
  }
  for stop in stops {
    if !pdf_finite([stop.offset]) ||
      stop.offset < 0.0 ||
      stop.offset > 1.0 ||
      (stop.color.reinterpret_as_uint() & 0xffU) != 0xffU {
      return false
    }
  }
  let (a, b, c, d, e, f) = state.gs.matrix
  if !pdf_finite([a, b, c, d, e, f]) ||
    [a, b, c, d, e, f].iter().any(x => x.abs() > 1000000.0) {
    return false
  }
  // PDF operand serialization rounds tiny entries down to zero.
  let a = if a.abs() < 0.000001 { 0.0 } else { a }
  let b = if b.abs() < 0.000001 { 0.0 } else { b }
  let c = if c.abs() < 0.000001 { 0.0 } else { c }
  let d = if d.abs() < 0.000001 { 0.0 } else { d }
  (a * d - b * c).abs() >= 0.000001
}

///|
fn conic_contains(coordinates : Array[Double], x : Double, y : Double) -> Bool {
  let dx = x - coordinates[1]
  let dy = y - coordinates[2]
  pdf_finite([x, y]) &&
  dx * dx + dy * dy <= conic_covered_radius * conic_covered_radius
}

///|
fn conic_covers_rect(
  coords : Array[Double],
  rect : (Double, Double, Double, Double),
) -> Bool {
  let (x, y, w, h) = rect
  // Both centers and operands must be representable and bounded.
  w.abs() >= 0.000001 &&
  h.abs() >= 0.000001 &&
  conic_contains(coords, x, y) &&
  conic_contains(coords, x + w, y) &&
  conic_contains(coords, x, y + h) &&
  conic_contains(coords, x + w, y + h)
}

///|
fn conic_pdf_point(
  coords : Array[Double],
  p : (Double, Double),
) -> (Double, Double)? {
  let (x, y) = p
  if !conic_contains(coords, x, y) ||
    [x, y]
    .iter()
    .any(v => {
      let text = num(v)
      text.contains("e") || text.contains("E")
    }) {
    return None
  }
  let x = if x.abs() < 0.000001 { 0.0 } else { x }
  let y = if y.abs() < 0.000001 { 0.0 } else { y }
  // Keep calculations near the fan to limit cancellation in area summation.
  Some((x - coords[1], y - coords[2]))
}

///|
fn conic_cross(a : (Double, Double), b : (Double, Double)) -> Double {
  let (x, y) = a
  let (u, v) = b
  x * v - y * u
}

///|
fn conic_quad_control(
  p : (Double, Double),
  q : (Double, Double),
) -> (Double, Double) {
  let (x, y) = p
  let (qx, qy) = q
  (x + (qx - x) * 2.0 / 3.0, y + (qy - y) * 2.0 / 3.0)
}

///|
fn conic_cubic_area(
  start : (Double, Double),
  c1 : (Double, Double),
  c2 : (Double, Double),
  end : (Double, Double),
) -> Double {
  // Integral of x dy - y dx for this cubic. First use exactly the
  // coordinates that our PDF path writes, including converted quadratics.
  let (x0, y0) = start
  let (x1, y1) = c1
  let (x2, y2) = c2
  let (x3, y3) = end
  let a = (3.0 * (x1 - x0), 3.0 * (y1 - y0))
  let b = (3.0 * (x2 - 2.0 * x1 + x0), 3.0 * (y2 - 2.0 * y1 + y0))
  let c = (x3 - 3.0 * x2 + 3.0 * x1 - x0, y3 - 3.0 * y2 + 3.0 * y1 - y0)
  conic_cross(start, end) +
  conic_cross(a, b) / 3.0 +
  conic_cross(a, c) / 2.0 +
  conic_cross(b, c) / 5.0
}

///|
fn conic_covers_path(coords : Array[Double], path : @core.Path) -> Bool {
  // This slice supports a single contour, with an optional terminal close.
  // Two separate open lines (or opposing retraced segments) cannot together
  // "prove" an extent; leave such paths on the old fill and do not allocate.
  if path.verbs.length() < 2 ||
    path.verbs.length() > 256 ||
    path.coordinates.length() < 2 ||
    path.coordinates.length() > 512 ||
    path.verbs[0] != b'\x00' {
    return false
  }
  let first_raw = (path.coordinates[0], path.coordinates[1])
  guard conic_pdf_point(coords, first_raw) is Some(first) else { return false }
  let mut at = 2
  let mut last_raw = first_raw
  let mut last = first
  let mut area = 0.0
  for i in 1..<path.verbs.length() {
    let pairs = match path.verbs[i] {
      b'\x01' => 1
      b'\x02' => 2
      b'\x03' => 3
      b'\x04' if i == path.verbs.length() - 1 => 0
      _ => return false
    }
    if pairs == 0 {
      continue
    }
    if at + pairs * 2 > path.coordinates.length() {
      return false
    }
    let points : Array[(Double, Double)] = []
    for k in 0..<pairs {
      let j = at + 2 * k
      let point = (path.coordinates[j], path.coordinates[j + 1])
      let (x, y) = point
      if !conic_contains(coords, x, y) {
        return false
      }
      points.push(point)
    }
    let end_raw = points[pairs - 1]
    guard conic_pdf_point(coords, end_raw) is Some(end) else { return false }
    if pairs == 1 {
      area += conic_cross(last, end)
    } else {
      let (c1_raw, c2_raw) = if pairs == 2 {
        (
          conic_quad_control(last_raw, points[0]),
          conic_quad_control(end_raw, points[0]),
        )
      } else {
        (points[0], points[1])
      }
      guard conic_pdf_point(coords, c1_raw) is Some(c1) &&
        conic_pdf_point(coords, c2_raw) is Some(c2) else {
        return false
      }
      area += conic_cubic_area(last, c1, c2, end)
    }
    last_raw = end_raw
    last = end
    at += pairs * 2
  }
  // PDF fills implicitly close the contour. Small or cancelling signed
  // areas remain legacy; a nonzero signed area is not a topology proof
  // for arbitrary self-overlapping paths.
  at == path.coordinates.length() &&
  (area + conic_cross(last, first)).abs() > 0.01
}

///|
fn conic_channel(a : Int32, b : Int32, shift : Int32, t : Double) -> Byte {
  let l = ((a.reinterpret_as_uint() >> shift) & 0xffU).to_double() / 255.0
  let r = ((b.reinterpret_as_uint() >> shift) & 0xffU).to_double() / 255.0
  ((l + (r - l) * t) * 255.0 + 0.5).to_int().to_byte()
}

///|
fn conic_vertex(
  buffer : @buffer.Buffer,
  x : Double,
  y : Double,
  stops : Array[@core.ColorStop],
  t : Double,
) -> Unit {
  buffer.write_byte(0)
  for v in [x, y] {
    let word = ((v + conic_decode_half) /
    (2.0 * conic_decode_half) *
    4294967295.0 +
    0.5).to_uint()
    buffer.write_uint_be(word)
  }
  let mut i = 1
  while i < stops.length() - 1 && stops[i].offset < t {
    i += 1
  }
  let low = stops[i - 1]
  let high = stops[i]
  let k = (t - low.offset) / (high.offset - low.offset)
  for shift in [24, 16, 8] {
    buffer.write_byte(conic_channel(low.color, high.color, shift, k))
  }
}

///|
fn PdfResources::conic_pattern(
  self : PdfResources,
  coords : Array[Double],
  sorted : Array[@core.ColorStop],
  matrix : @render.Matrix,
) -> String {
  let out = @buffer.Buffer()
  let angle = coords[0]
  let center_x = coords[1]
  let center_y = coords[2]
  for i in 0..<conic_steps {
    let t0 = i.to_double() / conic_steps.to_double()
    let t1 = (i + 1).to_double() / conic_steps.to_double()
    let theta0 = angle + t0 * 2.0 * @math.PI
    let theta1 = angle + t1 * 2.0 * @math.PI
    // Match the pinned upstream order, including cancellation around center.
    conic_vertex(out, 0.0, 0.0, sorted, (t0 + t1) / 2.0)
    conic_vertex(
      out,
      center_x + conic_radius * @math.cos(theta0) - center_x,
      center_y + conic_radius * @math.sin(theta0) - center_y,
      sorted,
      t0,
    )
    conic_vertex(
      out,
      center_x + conic_radius * @math.cos(theta1) - center_x,
      center_y + conic_radius * @math.sin(theta1) - center_y,
      sorted,
      t1,
    )
  }
  let decode = [
      center_x - conic_decode_half,
      center_x + conic_decode_half,
      center_y - conic_decode_half,
      center_y + conic_decode_half,
    ]
    .map(pdf_decimal_operand)
    .join(" ")
  let shading = self.writer.add_stream(
    "/ShadingType 4 /ColorSpace /DeviceRGB /BitsPerCoordinate 32 " +
    "/BitsPerComponent 8 /BitsPerFlag 8 /Decode [" +
    decode +
    " 0 1 0 1 0 1]",
    out.to_bytes(),
  )
  let (a, b, c, d, e, f) = matrix
  let matrix_pdf = [a, b, c, d, e, f].map(pdf_decimal_operand).join(" ")
  let name = "P" + self.patterns.length().to_string()
  let pattern = self.writer.add_string(
    "<< /Type /Pattern /PatternType 2 /Shading " +
    shading.to_string() +
    " 0 R /Matrix [" +
    matrix_pdf +
    "] >>",
  )
  self.patterns.push((name, pattern))
  self.conic_meshes += 1
  name
}

///|
// Do not change the meaning of conic paints for stroke or text: only the
// rectangle and regular-path fill dispatchers call this private path.
fn conic_fill_name(
  state : ContentState,
  paint : @core.Paint,
  path : @core.Path?,
  rect : (Double, Double, Double, Double)?,
) -> String {
  guard paint is @core.Gradient(2, coords, stops) &&
    conic_parameters(state, coords, stops) else {
    return ""
  }
  let covered = match (path, rect) {
    (Some(path), None) => conic_covers_path(coords, path)
    (None, Some(rect)) => conic_covers_rect(coords, rect)
    _ => false
  }
  if !covered {
    return ""
  }
  let sorted = [ for stop in stops => stop ]
  sorted.sort_by((a, b) => a.offset.compare(b.offset))
  if sorted[0].offset != 0.0 || sorted[sorted.length() - 1].offset != 1.0 {
    return ""
  }
  for i in 1..<sorted.length() {
    if sorted[i].offset <= sorted[i - 1].offset ||
      num(sorted[i].offset) == num(sorted[i - 1].offset) {
      return ""
    }
  }
  state.resources.conic_pattern(coords, sorted, state.gs.matrix)
}
