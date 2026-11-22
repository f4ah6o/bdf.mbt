///|
const MAX_OUTLINE_VERBS : Int32 = 512

///|
const MAX_INTERSECTION_YS : Int32 = 2048

///|
fn valid_coord(value : Double) -> Bool {
  value.is_finite() && value.abs() <= 4.0
}

///|
priv struct ContourEdge {
  x_at_lo : Double
  y_lo : Double
  x_at_hi : Double
  y_hi : Double
  dir : Int32
}

///|
fn filled_width_at(edges : Array[ContourEdge], y : Double) -> Double {
  let crossings : Array[(Double, Int32)] = []
  for edge in edges {
    if edge.y_lo >= y {
      break
    }
    if y < edge.y_hi {
      let x = edge.x_at_lo +
        (y - edge.y_lo) *
        (edge.x_at_hi - edge.x_at_lo) /
        (edge.y_hi - edge.y_lo)
      crossings.push((x, edge.dir))
    }
  }
  if crossings.length() < 2 {
    return 0.0
  }
  crossings.sort_by((a, b) => a.0.compare(b.0))
  let mut width = 0.0
  let mut winding : Int32 = 0
  let mut prev_x = 0.0
  for crossing in crossings {
    let (cx, dir) = crossing
    if winding != 0 {
      width += cx - prev_x
    }
    winding += dir
    prev_x = cx
  }
  width
}

///|
fn contour_has_filled_area(
  path : @core.Path,
  start_verb : Int32,
  start_coord : Int32,
) -> Bool {
  let mut curve_count : Int32 = 0
  let mut scan_verb = start_verb
  while scan_verb < path.verbs.length() {
    match path.verbs[scan_verb] {
      2 | 3 => curve_count += 1
      4 => break
      _ => ()
    }
    scan_verb += 1
  }
  let curve_steps : Int32 = if curve_count <= 32 {
    8
  } else if curve_count <= 128 {
    4
  } else {
    2
  }
  let edges : Array[ContourEdge] = []
  let ys : Array[Double] = []
  let push_edge = (x0 : Double, y0 : Double, x1 : Double, y1 : Double) => {
    if y0 != y1 {
      let (x_at_lo, y_lo, x_at_hi, y_hi, dir) = if y0 < y1 {
        (x0, y0, x1, y1, (1 : Int32))
      } else {
        (x1, y1, x0, y0, (-1 : Int32))
      }
      edges.push({ x_at_lo, y_lo, x_at_hi, y_hi, dir })
      ys.push(y_lo)
      ys.push(y_hi)
    }
  }
  let mut offset = start_coord
  let mut sx = 0.0
  let mut sy = 0.0
  let mut px = 0.0
  let mut py = 0.0
  for verb_index in start_verb..<path.verbs.length() {
    match path.verbs[verb_index] {
      0 => {
        sx = path.coordinates[offset]
        sy = path.coordinates[offset + 1]
        px = sx
        py = sy
        offset += 2
      }
      1 => {
        let x = path.coordinates[offset]
        let y = path.coordinates[offset + 1]
        push_edge(px, py, x, y)
        px = x
        py = y
        offset += 2
      }
      2 => {
        let cx = path.coordinates[offset]
        let cy = path.coordinates[offset + 1]
        let x = path.coordinates[offset + 2]
        let y = path.coordinates[offset + 3]
        let mut seg_x = px
        let mut seg_y = py
        for step in 1..<=curve_steps {
          let (nx, ny) = if step == curve_steps {
            (x, y)
          } else {
            let t = step.to_double() / curve_steps.to_double()
            let u = 1.0 - t
            (
              u * u * px + 2.0 * u * t * cx + t * t * x,
              u * u * py + 2.0 * u * t * cy + t * t * y,
            )
          }
          push_edge(seg_x, seg_y, nx, ny)
          seg_x = nx
          seg_y = ny
        }
        px = x
        py = y
        offset += 4
      }
      3 => {
        let c1x = path.coordinates[offset]
        let c1y = path.coordinates[offset + 1]
        let c2x = path.coordinates[offset + 2]
        let c2y = path.coordinates[offset + 3]
        let x = path.coordinates[offset + 4]
        let y = path.coordinates[offset + 5]
        let mut seg_x = px
        let mut seg_y = py
        for step in 1..<=curve_steps {
          let (nx, ny) = if step == curve_steps {
            (x, y)
          } else {
            let t = step.to_double() / curve_steps.to_double()
            let u = 1.0 - t
            let u2 = u * u
            let t2 = t * t
            let b0 = u2 * u
            let b1 = 3.0 * u2 * t
            let b2 = 3.0 * u * t2
            let b3 = t2 * t
            (
              b0 * px + b1 * c1x + b2 * c2x + b3 * x,
              b0 * py + b1 * c1y + b2 * c2y + b3 * y,
            )
          }
          push_edge(seg_x, seg_y, nx, ny)
          seg_x = nx
          seg_y = ny
        }
        px = x
        py = y
        offset += 6
      }
      4 => {
        push_edge(px, py, sx, sy)
        break
      }
      _ => ()
    }
  }
  if edges.length() < 2 {
    return false
  }
  edges.sort_by((a, b) => a.y_lo.compare(b.y_lo))
  let mut added_intersections : Int32 = 0
  let mut capped = false
  for i in 0..<edges.length() {
    if capped {
      break
    }
    let a = edges[i]
    let dx1 = a.x_at_hi - a.x_at_lo
    let dy1 = a.y_hi - a.y_lo
    let a_min_x = Double::min(a.x_at_lo, a.x_at_hi)
    let a_max_x = Double::max(a.x_at_lo, a.x_at_hi)
    for j in (i + 1)..<edges.length() {
      let b = edges[j]
      if b.y_lo >= a.y_hi {
        break
      }
      if b.y_hi <= a.y_lo {
        continue
      }
      let b_min_x = Double::min(b.x_at_lo, b.x_at_hi)
      let b_max_x = Double::max(b.x_at_lo, b.x_at_hi)
      if b_max_x <= a_min_x || a_max_x <= b_min_x {
        continue
      }
      let dx2 = b.x_at_hi - b.x_at_lo
      let dy2 = b.y_hi - b.y_lo
      let denom = dx1 * dy2 - dy1 * dx2
      if denom.abs() <= 1.0e-12 {
        continue
      }
      let rx = b.x_at_lo - a.x_at_lo
      let ry = b.y_lo - a.y_lo
      let t = (rx * dy2 - ry * dx2) / denom
      let u = (rx * dy1 - ry * dx1) / denom
      if t > 1.0e-9 && t < 1.0 - 1.0e-9 && u > 1.0e-9 && u < 1.0 - 1.0e-9 {
        ys.push(a.y_lo + t * dy1)
        added_intersections += 1
        if added_intersections >= MAX_INTERSECTION_YS {
          capped = true
          break
        }
      }
    }
  }
  ys.sort_by((a, b) => a.compare(b))
  let mut filled_area = 0.0
  for k in 0..<(ys.length() - 1) {
    let ya = ys[k]
    let yb = ys[k + 1]
    let dy = yb - ya
    if dy <= 1.0e-9 {
      continue
    }
    let width = if !capped {
      filled_width_at(edges, (ya + yb) * 0.5)
    } else {
      (
        filled_width_at(edges, ya + 0.25 * dy) +
        filled_width_at(edges, ya + 0.5 * dy) +
        filled_width_at(edges, ya + 0.75 * dy)
      ) /
      3.0
    }
    filled_area += width * dy
    if filled_area >= 0.0000005 {
      return true
    }
  }
  false
}

///|
// Coordinates are bounded before any scaling or Float conversion. The point
// envelope is conservative for the fill of multiple intersecting contours;
// fast Green's theorem signed areas reject zero-area loops, with a nonzero-winding
// filled-area fallback so valid self-intersecting contours (such as bow-ties)
// pass while collinear or zero-width retracing loops are rejected.
fn validate_outline(path : @core.Path) -> Unit raise FormulaError {
  guard path.verbs.length() > 0 &&
    path.verbs.length() <= MAX_OUTLINE_VERBS &&
    path.coordinates.length() <= MAX_OUTLINE_VERBS * 6 else {
    raise FormulaError("glyph outline exceeds its size limit")
  }
  let mut offset = 0
  let mut contour_start_verb = 0
  let mut contour_start_coord = 0
  let mut points = 0
  let mut segments = 0
  let mut has_curve = false
  let mut twice_area = 0.0
  let mut start_x = 0.0
  let mut start_y = 0.0
  let mut prev_x = 0.0
  let mut prev_y = 0.0
  for verb_index in 0..<path.verbs.length() {
    let verb = path.verbs[verb_index]
    match verb {
      0 => {
        guard points == 0 else {
          raise FormulaError("outline must have closed contours")
        }
        guard path.coordinates.get(offset) is Some(x) &&
          path.coordinates.get(offset + 1) is Some(y) &&
          valid_coord(x) &&
          valid_coord(y) else {
          raise FormulaError("invalid glyph coordinates")
        }
        contour_start_verb = verb_index
        contour_start_coord = offset
        start_x = x
        start_y = y
        prev_x = x
        prev_y = y
        twice_area = 0.0
        points = 1
        segments = 0
        has_curve = false
        offset += 2
      }
      1 => {
        guard points > 0 else {
          raise FormulaError("outline must start contours with move")
        }
        guard path.coordinates.get(offset) is Some(x) &&
          path.coordinates.get(offset + 1) is Some(y) &&
          valid_coord(x) &&
          valid_coord(y) else {
          raise FormulaError("invalid glyph coordinates")
        }
        twice_area += prev_x * y - prev_y * x
        prev_x = x
        prev_y = y
        points += 1
        segments += 1
        offset += 2
      }
      2 => {
        guard points > 0 else {
          raise FormulaError("outline must start contours with move")
        }
        guard path.coordinates.get(offset) is Some(cx) &&
          path.coordinates.get(offset + 1) is Some(cy) &&
          path.coordinates.get(offset + 2) is Some(x) &&
          path.coordinates.get(offset + 3) is Some(y) &&
          valid_coord(cx) &&
          valid_coord(cy) &&
          valid_coord(x) &&
          valid_coord(y) else {
          raise FormulaError("invalid glyph coordinates")
        }
        twice_area += (
          (prev_x * cy - prev_y * cx) * 2.0 +
          (cx * y - cy * x) * 2.0 +
          (prev_x * y - prev_y * x)
        ) /
        3.0
        prev_x = x
        prev_y = y
        points += 1
        segments += 1
        has_curve = true
        offset += 4
      }
      3 => {
        guard points > 0 else {
          raise FormulaError("outline must start contours with move")
        }
        guard path.coordinates.get(offset) is Some(c1x) &&
          path.coordinates.get(offset + 1) is Some(c1y) &&
          path.coordinates.get(offset + 2) is Some(c2x) &&
          path.coordinates.get(offset + 3) is Some(c2y) &&
          path.coordinates.get(offset + 4) is Some(x) &&
          path.coordinates.get(offset + 5) is Some(y) &&
          valid_coord(c1x) &&
          valid_coord(c1y) &&
          valid_coord(c2x) &&
          valid_coord(c2y) &&
          valid_coord(x) &&
          valid_coord(y) else {
          raise FormulaError("invalid glyph coordinates")
        }
        twice_area += (
          6.0 * (prev_x * c1y - prev_y * c1x) +
          3.0 * (prev_x * c2y - prev_y * c2x) +
          (prev_x * y - prev_y * x) +
          3.0 * (c1x * c2y - c1y * c2x) +
          3.0 * (c1x * y - c1y * x) +
          6.0 * (c2x * y - c2y * x)
        ) /
        10.0
        prev_x = x
        prev_y = y
        points += 1
        segments += 1
        has_curve = true
        offset += 6
      }
      4 => {
        let closed_twice_area = twice_area + prev_x * start_y - prev_y * start_x
        guard ((has_curve && segments >= 1) || points >= 3) &&
          (
            closed_twice_area.abs() >= 0.000001 ||
            contour_has_filled_area(
              path, contour_start_verb, contour_start_coord,
            )
          ) else {
          raise FormulaError("degenerate glyph contour")
        }
        points = 0
        segments = 0
        has_curve = false
      }
      _ =>
        raise FormulaError(
          "only move, line, quad, cubic and close outline verbs are supported",
        )
    }
  }
  guard points == 0 && offset == path.coordinates.length() else {
    raise FormulaError(
      "outline must have closed contours and exact coordinates",
    )
  }
}

///|
fn scaled_outline(path : @core.Path, scale : Double) -> @core.Path {
  {
    verbs: path.verbs,
    coordinates: path.coordinates.map(value => {
      Float::from_double(value * scale).to_double()
    }),
  }
}

///|
fn scaled_outline_xy(
  path : @core.Path,
  scale_x : Double,
  scale_y : Double,
) -> @core.Path {
  let coords : Array[Double] = []
  for i in 0..<(path.coordinates.length() / 2) {
    coords.push(Float::from_double(path.coordinates[i * 2] * scale_x).to_double())
    coords.push(
      Float::from_double(path.coordinates[i * 2 + 1] * scale_y).to_double(),
    )
  }
  { verbs: path.verbs, coordinates: coords, }
}

///|
fn outline_y_bounds(path : @core.Path) -> (Double, Double) {
  let mut min_y = 1.0e10
  let mut max_y = -1.0e10
  for i in 0..<(path.coordinates.length() / 2) {
    let py = path.coordinates[i * 2 + 1]
    min_y = Double::min(min_y, py)
    max_y = Double::max(max_y, py)
  }
  (min_y, max_y)
}

///|
priv struct InkBounds {
  mut min_x : Double
  mut min_y : Double
  mut max_x : Double
  mut max_y : Double
}

///|
fn new_bounds() -> InkBounds {
  { min_x: 1.0e10, min_y: 1.0e10, max_x: -1.0e10, max_y: -1.0e10, }
}

///|
fn InkBounds::include_outline(
  self : InkBounds,
  path : @core.Path,
  x : Float,
  y : Float,
) -> Unit {
  for i in 0..<(path.coordinates.length() / 2) {
    let px = path.coordinates[i * 2] + x.to_double()
    let py = path.coordinates[i * 2 + 1] + y.to_double()
    self.min_x = Double::min(self.min_x, px)
    self.min_y = Double::min(self.min_y, py)
    self.max_x = Double::max(self.max_x, px)
    self.max_y = Double::max(self.max_y, py)
  }
}

///|
// Conservative floating-point margin only: converting the origin and span
// separately to wire f32 must not crop points at either edge.
fn InkBounds::wire_bbox(self : InkBounds) -> (Float, Float, Float, Float) {
  let max_x = Double::max(self.min_x.abs(), self.max_x.abs())
  let max_y = Double::max(self.min_y.abs(), self.max_y.abs())
  let pad = Double::max(1.0, Double::max(max_x, max_y)) * 0.00000025
  (
    Float::from_double(self.min_x - pad),
    Float::from_double(self.min_y - pad),
    Float::from_double(self.max_x - self.min_x + pad * 2.0),
    Float::from_double(self.max_y - self.min_y + pad * 2.0),
  )
}
