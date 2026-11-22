///|
const MAX_OUTLINE_VERBS : Int32 = 512

///|
fn valid_coord(value : Double) -> Bool {
  value.is_finite() && value.abs() <= 4.0
}

///|
// Coordinates are bounded before any scaling or Float conversion. The point
// envelope is conservative for the fill of multiple intersecting contours,
// and exact Green's theorem signed areas reject degenerate curved or polygon loops.
fn validate_outline(path : @core.Path) -> Unit raise FormulaError {
  guard path.verbs.length() > 0 &&
    path.verbs.length() <= MAX_OUTLINE_VERBS &&
    path.coordinates.length() <= MAX_OUTLINE_VERBS * 6 else {
    raise FormulaError("glyph outline exceeds its size limit")
  }
  let mut offset = 0
  let mut points = 0
  let mut segments = 0
  let mut has_curve = false
  let mut twice_area = 0.0
  let mut start_x = 0.0
  let mut start_y = 0.0
  let mut prev_x = 0.0
  let mut prev_y = 0.0
  for verb in path.verbs {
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
        guard ((has_curve && segments >= 1) || points >= 3) &&
          (twice_area + prev_x * start_y - prev_y * start_x).abs() >= 0.000001 else {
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
