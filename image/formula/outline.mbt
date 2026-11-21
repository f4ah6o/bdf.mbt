///|
const MAX_OUTLINE_VERBS : Int32 = 128

///|
// Coordinates are bounded before any scaling or Float conversion. The point
// envelope is conservative for the fill of multiple intersecting contours.
fn validate_outline(path : @core.Path) -> Unit raise FormulaError {
  guard path.verbs.length() > 0 &&
    path.verbs.length() <= MAX_OUTLINE_VERBS &&
    path.coordinates.length() <= MAX_OUTLINE_VERBS * 2 else {
    raise FormulaError("glyph outline exceeds its size limit")
  }
  let mut offset = 0
  let mut points = 0
  let mut twice_area = 0.0
  let mut start_x = 0.0
  let mut start_y = 0.0
  let mut prev_x = 0.0
  let mut prev_y = 0.0
  for verb in path.verbs {
    match verb {
      0 | 1 => {
        guard (verb == 0 && points == 0) || (verb == 1 && points > 0) else {
          raise FormulaError("outline must have closed polygon contours")
        }
        guard path.coordinates.get(offset) is Some(x) &&
          path.coordinates.get(offset + 1) is Some(y) &&
          x.abs() <= 4.0 &&
          y.abs() <= 4.0 else {
          raise FormulaError("invalid glyph coordinates")
        }
        if verb == 0 {
          start_x = x
          start_y = y
          twice_area = 0.0
        } else {
          twice_area += prev_x * y - prev_y * x
        }
        prev_x = x
        prev_y = y
        points += 1
        offset += 2
      }
      4 => {
        guard points >= 3 &&
          (twice_area + prev_x * start_y - prev_y * start_x).abs() >= 0.000001 else {
          raise FormulaError("degenerate glyph contour")
        }
        points = 0
      }
      _ =>
        raise FormulaError(
          "only move, line and close outline verbs are supported",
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
