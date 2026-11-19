///|
test "pdf ellipse preserves the wedge subpath and rotated endpoint" {
  let quarter = @math.PI / 2.0
  let ops = path_ops({
    verbs: b"\x00\x06\x04\x06",
    coordinates: [
      50.0, 50.0, 50.0, 50.0, 10.0, 6.0, quarter, 0.0, quarter, 0.0, 50.0, 50.0,
      10.0, 6.0, quarter, 0.0, quarter, 0.0,
    ],
  })
  assert_true(ops.has_prefix("50 50 m\n50 60 l\n"))
  assert_true(ops.contains("44 50 c\nh\n50 50 m\n50 60 l\n"))
  assert_true(ops.has_suffix("44 50 c\n"))
  assert_eq(ops.split(" c\n").count(), 3)
  assert_eq(ops.split("h\n").count(), 2)
}

///|
test "pdf ellipse uses the current point after rectangle and quadratic commands" {
  let ops = path_ops({
    verbs: b"\x05\x06\x02",
    coordinates: [
      10,
      12,
      4,
      5,
      20,
      30,
      6,
      4,
      0,
      0,
      @math.PI / 2.0,
      0,
      20,
      37,
      26,
      40,
    ],
  })
  assert_true(ops.has_prefix("10 12 4 5 re\n10 12 m\n26 30 l\n"))
  assert_true(ops.has_suffix("20 34 c\n20 36 22 38 26 40 c\n"))
}

///|
test "pdf ellipse bounds the signed sweep and distinguishes zero from a turn" {
  fn arc(start : Double, end : Double, ccw : Double) -> String {
    path_ops({
      verbs: b"\x06",
      coordinates: [50.0, 50.0, 10.0, 6.0, 0.0, start, end, ccw],
    })
  }
  let q = @math.PI / 2.0
  let cw = arc(0, q, 0)
  let ccw = arc(0, q, 1)
  assert_true(cw.has_prefix("60 50 m\n"))
  assert_true(cw.has_suffix("50 56 c\n"))
  assert_true(ccw.has_suffix("50 56 c\n"))
  assert_eq(cw.split(" c\n").count(), 2)
  assert_eq(ccw.split(" c\n").count(), 4)
  for full in [arc(0, 10.0 * q, 0), arc(0, -10.0 * q, 1)] {
    assert_eq(full.split(" c\n").count(), 5)
    assert_true(full.has_suffix("60 50 c\n"))
    assert_false(full.contains("h\n"))
  }
  assert_eq(arc(q, q, 0), "50 56 m\n50 56 l\n")
  assert_eq(arc(q, q, 1), "50 56 m\n50 56 l\n")
}

///|
test "pdf ellipse handles degenerate and nonfinite operands without invalid numbers" {
  let ops = path_ops({
    verbs: b"\x06\x06",
    coordinates: [
      10,
      12,
      -4,
      5,
      0,
      0,
      @math.PI,
      0,
      20,
      0.0 / 0.0,
      0,
      6,
      0,
      0,
      @math.PI / 2.0,
      0,
    ],
  })
  assert_eq(ops, "20 0 m\n20 6 l\n")
  let large = path_ops({
    verbs: b"\x06",
    coordinates: [1.0e30, 0, 1.0e-5, 0.01, 0, 0, @math.PI / 2, 0],
  })
  assert_false(large.contains("e+"))
  assert_false(large.contains("e-"))
}

///|
test "pdf ellipse fills, strokes and clips from the implicit subpath origin" {
  let arc = [50.0, 50.0, 10.0, 6.0, 0.0, 0.0, @math.PI / 2.0, 0.0]
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  let object = @core.ObjectBuilder::new()
  let paths = []
  for
    (verbs, coordinates, prefix) in [
      (b"\x01\x04\x06", [40.0, 48.0], "40 48 m\n60 50 l\n"),
      (
        b"\x02\x06",
        [40.0, 48.0, 46.0, 54.0],
        "40 48 m\n40 48 42 50 46 54 c\n60 50 l\n",
      ),
      (
        b"\x03\x06",
        [40.0, 48.0, 42.0, 50.0, 46.0, 54.0],
        "40 48 m\n40 48 42 50 46 54 c\n60 50 l\n",
      ),
      (
        b"\x07\x06",
        [40.0, 48.0, 46.0, 54.0, 4.0],
        "40 48 m\n40 48 l\n60 50 l\n",
      ),
      (b"\x07\x06", [40.0, 48.0, 46.0, 54.0, -4.0], "60 50 m\n"),
      (b"\x07\x06", [nan, 48.0, 46.0, 54.0, 4.0], "0 48 m\n0 48 l\n60 50 l\n"),
      (b"\x07\x06", [inf, -inf, 46.0, 54.0, inf], "0 0 m\n0 0 l\n60 50 l\n"),
      (b"\x01\x06", [inf, nan], "0 0 m\n60 50 l\n"),
      (
        b"\x02\x06",
        [inf, 48.0, nan, -inf],
        "0 48 m\n0 48 0 32 0 0 c\n60 50 l\n",
      ),
      (
        b"\x03\x06",
        [nan, 48.0, 42.0, inf, -inf, 54.0],
        "0 48 m\n0 48 42 0 0 54 c\n60 50 l\n",
      ),
      (b"\x00\x01\x06", [inf, 48.0, 46.0, nan], "0 48 m\n46 0 l\n60 50 l\n"),
      (b"\x04\x06", [], "60 50 m\n"),
      (
        b"\x06\x01\x06",
        [50.0, 50.0, -10.0, 6.0, 0.0, 0.0, 1.0, 0.0, 40.0, 48.0],
        "40 48 m\n60 50 l\n",
      ),
    ] {
    let path : @core.Path = {
      verbs: verbs + b"\x04",
      coordinates: coordinates + arc,
    }
    let ops = path_ops(path)
    assert_true(ops.has_prefix(prefix))
    assert_true(ops.contains(" c\nh\n"))
    paths.push(
      path_ops({
        ..path,
        coordinates: path.coordinates.map(x => Float::from_double(x).to_double()),
      }),
    )
    let index = object.add_path(@core.Inline(path))
    object.fill_path(index, 0)
    object.stroke_path(index)
    object.save()
    object.clip_path(index, 0)
    object.fill_rect(0.0F, 0.0F, 100.0F, 100.0F)
    object.restore()
  }
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("obj", object.encode())
  writer.add_view({
    "id": "page",
    "kind": "fixed",
    "pages": [
      { "w": 100, "h": 100, "layers": [{ "role": "body", "obj": hash }] },
    ],
  })
  let result = write_bytes(writer.write_single(), PdfOptions::new())
  assert_eq(result.warnings.length(), 0)
  let pdf = @utf8.decode_lossy(result.bytes)
  assert_false(pdf.contains("NaN"))
  assert_false(pdf.contains("Infinity"))
  for ops in paths {
    assert_true(pdf.contains(ops + "f\n"))
    assert_true(pdf.contains(ops + "S\n"))
    assert_true(pdf.contains(ops + "W n\n"))
  }
}
