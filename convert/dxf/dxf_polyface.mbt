///|
/// A signed, one-based index into coordinates already seen. Validate while
/// still a Double so INT_MIN, huge numbers and NaN cannot wrap during abs/int.
/// Fractional indices are invalid rather than rounded to another vertex.
fn dxf_polyface_index(value : Double, count : Int) -> Int {
  if value >= -count.to_double() && value <= count.to_double() &&
    value == value.floor() {
    value.to_int()
  } else {
    0
  }
}

///|
/// POLYLINE bit64: bit64 VERTEX records provide coordinates, bit128-only
/// records supply up to four signed indices (71..74). Stream order matches
/// the fixed upstream: a face cannot refer to coordinates not yet seen.
/// Adapted from shibukawa/bdf converter/dxf polyface behavior (MIT, see
/// licenses/Shibukawa-bdf.txt); each face contributes at most four edges.
fn dxf_polyface_path(entity : DxfEntity) -> @cad.CadPath {
  let vertices : Array[@cad.Point?] = []
  let path = @cad.CadPath::new()
  for child in entity.kids {
    if child.typ != "VERTEX" { continue }
    let flags = child.int(70, 0)
    if (flags & 64) != 0 {
      let point = child.point(10)
      vertices.push(if point.x.is_finite() && point.y.is_finite() {
        Some(point)
      } else {
        None
      })
      continue
    }
    if (flags & 128) == 0 { continue }
    let values = [child.num(71, 0.0), child.num(72, 0.0),
      child.num(73, 0.0), child.num(74, 0.0)]
    let mut length = 4
    // Only actual trailing zero means triangle/shorter face. Invalid nonzero
    // indices retain their position, so invalid edges cannot create shortcuts.
    while length > 0 && values[length - 1] == 0.0 { length -= 1 }
    for k in 0..<length {
      let a = dxf_polyface_index(values[k], vertices.length())
      let b = dxf_polyface_index(values[(k + 1) % length], vertices.length())
      // Negative a hides its outgoing edge; negative b is a visible endpoint.
      if a <= 0 || b == 0 { continue }
      let end = if b < 0 { -b } else { b }
      match (vertices[a - 1], vertices[end - 1]) {
        (Some(pa), Some(pb)) => {
          path.move_to(pa.x, pa.y)
          path.line_to(pb.x, pb.y)
        }
        _ => ()
      }
    }
  }
  path
}
