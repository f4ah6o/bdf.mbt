// Adapted from upstream draw.go point (MIT; licenses/Shibukawa-bdf.txt).

///|
fn dxf_header_num(
  drawing : DxfDrawing,
  name : String,
  fallback : Double,
) -> Double {
  match drawing.header.get(name) {
    Some(tags) => if tags.is_empty() { fallback } else { tags[0].f }
    None => fallback
  }
}

///|
fn dxf_point_path(
  point : @cad.Point,
  mode : Int32,
  size : Double,
) -> @cad.CadPath {
  let path = @cad.CadPath::new()
  let x = point.x
  let y = point.y
  let h = size / 2.0
  match mode & 31 {
    0 => {
      path.move_to(x, y)
      path.line_to(x, y)
    }
    2 => {
      path.move_to(x - h, y)
      path.line_to(x + h, y)
      path.move_to(x, y - h)
      path.line_to(x, y + h)
    }
    3 => {
      path.move_to(x - h, y - h)
      path.line_to(x + h, y + h)
      path.move_to(x - h, y + h)
      path.line_to(x + h, y - h)
    }
    4 => {
      path.move_to(x, y)
      path.line_to(x, y + h)
    }
    _ => ()
  }
  if (mode & 32) != 0 {
    path.circle(point, h)
  }
  if (mode & 64) != 0 {
    path.polyline(
      [
        { x: x - h, y: y - h, },
        { x: x + h, y: y - h, },
        { x: x + h, y: y + h, },
        { x: x - h, y: y + h, },
      ],
      true,
    )
  }
  path
}

///|
fn DxfCtx::point(
  self : DxfCtx,
  drawing : DxfDrawing,
  entity : DxfEntity,
) -> Unit {
  let mode = dxf_header_num(drawing, "$PDMODE", 0.0).to_int()
  if (mode & 31) == 1 && (mode & 96) == 0 {
    return
  }
  let point = entity.point(10)
  let size = dxf_header_num(drawing, "$PDSIZE", 0.0)
  let pen = self.pen(drawing, entity, self.matrix)
  pen.dash = None
  if size > 0.0 || ((mode & 31) == 0 && (mode & 96) == 0) {
    self.drawing.stroke(
      dxf_point_path(point, mode, size).transform(self.matrix),
      pen,
    )
  } else {
    self.deferred_points.push((self.matrix, pen, point, mode, size))
  }
}
