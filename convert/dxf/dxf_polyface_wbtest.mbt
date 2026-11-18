///|
fn polyface_test_vertex(flags : Int, x : Double, y : Double, indices : Array[Double]) -> DxfEntity {
  let tags = [
    { code: 70, s: "", f: flags.to_double() },
    { code: 10, s: "", f: x }, { code: 20, s: "", f: y },
  ]
  for i, index in indices { tags.push({ code: 71 + i, s: "", f: index }) }
  { typ: "VERTEX", tags, kids: [] }
}

///|
fn polyface_test_entity(indices : Array[Double]) -> DxfEntity {
  { typ: "POLYLINE", tags: [{ code: 70, s: "", f: 64.0 }], kids: [
    polyface_test_vertex(192, 10.0, 10.0, []),
    polyface_test_vertex(192, 30.0, 10.0, []),
    polyface_test_vertex(192, 30.0, 30.0, []),
    polyface_test_vertex(192, 10.0, 30.0, []),
    polyface_test_vertex(128, 0.0, 0.0, indices),
  ] }
}

///|
test "polyface uses face indices rather than face-record coordinates" {
  let path = dxf_polyface_path(polyface_test_entity([1.0, 2.0, 3.0, 4.0]))
  assert_eq(path.points.length(), 8)
  assert_eq(path.points[7], @cad.Point::new(10.0, 10.0))
  let bounds = path.bounds()
  assert_eq(bounds.min, @cad.Point::new(10.0, 10.0))
  assert_eq(bounds.max, @cad.Point::new(30.0, 30.0))
  assert_eq(dxf_polyface_path(polyface_test_entity([1.0, 2.0, 3.0, 0.0])).points.length(), 6)
}

///|
test "polyface hides outgoing negative edges and validates indices safely" {
  assert_eq(dxf_polyface_path(polyface_test_entity([-1.0, 2.0, 3.0, 4.0])).points.length(), 6)
  assert_true(dxf_polyface_path(polyface_test_entity([-1.0, -2.0, -3.0, -4.0])).is_empty())
  for invalid in [0.0, 99.0, -99.0, -2147483648.0, 1.0e30, 1.5] {
    let path = dxf_polyface_path(polyface_test_entity([1.0, invalid, 3.0, 4.0]))
    assert_eq(path.points.length(), 4)
    assert_eq(path.points[0], @cad.Point::new(30.0, 30.0))
  }
  assert_true(dxf_polyface_path(polyface_test_entity([])).is_empty())
}

///|
test "polyface retains multiple faces and ignores forward coordinate references" {
  let first = polyface_test_entity([1.0, 2.0, 3.0])
  let kids = first.kids.copy()
  kids.push(polyface_test_vertex(128, -999.0, -999.0, [1.0, 3.0, 4.0]))
  let both = { ..first, kids }
  assert_eq(dxf_polyface_path(both).points.length(), 12)
  let before = { ..first, kids: [first.kids[4], first.kids[0], first.kids[1], first.kids[2], first.kids[3]] }
  assert_true(dxf_polyface_path(before).is_empty())
}

///|
test "polyface rejects nonfinite data without shifting coordinate indices" {
  let infinity = 1.0 / 0.0
  let nan = 0.0 / 0.0
  for value in [infinity, -infinity, nan] {
    assert_eq(dxf_polyface_index(value, 4), 0)
  }
  let original = polyface_test_entity([1.0, 2.0, 3.0, 4.0])
  let kids = original.kids.copy()
  kids[1] = polyface_test_vertex(192, infinity, 10.0, [])
  let path = dxf_polyface_path({ ..original, kids })
  assert_eq(path.points.length(), 4)
  assert_eq(path.points[0], @cad.Point::new(30.0, 30.0))
  assert_true(path.points.all(p => p.x.is_finite() && p.y.is_finite()))
}
