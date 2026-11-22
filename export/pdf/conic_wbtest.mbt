///|
fn conic_test_bytes(
  object : @core.ObjectBuilder,
  writer~ : @core.DocumentWriter = @core.DocumentWriter::new(),
) -> Bytes raise {
  let hash = writer.add_part("obj", object.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("page"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(128.0),
          "h": Json::number(128.0),
          "layers": Json::array([
            Json::object({
              "role": Json::string("body"),
              "obj": Json::string(hash),
            }),
          ]),
        }),
      ]),
    }),
  )
  writer.write_single()
}

///|
fn conic_test_stops() -> Array[@core.ColorStop] {
  [
    { offset: 0.0, color: 0xff0000ffU.reinterpret_as_int(), },
    { offset: 0.5, color: 0x00ff00ffU.reinterpret_as_int(), },
    { offset: 1.0, color: 0x0000ffffU.reinterpret_as_int(), },
  ]
}

///|
fn conic_test_rect(
  width~ : Float = 100.0F,
  alpha~ : Float = 1.0F,
  angle~ : Double = 0.0,
  stops~ : Array[@core.ColorStop] = conic_test_stops(),
) -> PdfResult raise {
  let object = @core.ObjectBuilder::new()
  let brush = object.add_paint(@core.Gradient(2, [angle, 0.0, 0.0], stops))
  object.fill_paint(brush)
  object.alpha(alpha)
  object.fill_rect(0.0F, 0.0F, width, 1.0F)
  write_bytes(conic_test_bytes(object), PdfOptions::new())
}

///|
test "bounded opaque conic emits a DeviceRGB Type 4 stream" {
  let res = conic_test_rect()
  let s = res.bytes.to_string()
  assert_true(s.contains("/Length 6480 /ShadingType 4 /ColorSpace /DeviceRGB"))
  assert_true(
    s.contains("/BitsPerCoordinate 32 /BitsPerComponent 8 /BitsPerFlag 8"),
  )
  assert_true(s.contains("/PatternType 2"))
  assert_true(s.contains("/Pattern cs"))
  assert_false(s.contains("/SMask"))
  assert_false(
    res.warnings.contains("gradients are approximated with a solid colour"),
  )
}

///|
test "conic mesh polygon coverage is stricter than the radius" {
  let inside = conic_test_rect(width=16379.0F)
  assert_true(inside.bytes.to_string().contains("/ShadingType 4"))
  let outside = conic_test_rect(width=16383.0F)
  assert_false(outside.bytes.to_string().contains("/ShadingType 4"))
  assert_true(
    outside.warnings.contains("gradients are approximated with a solid colour"),
  )
  let zero = conic_test_rect(width=0.0F)
  assert_false(zero.bytes.to_string().contains("/ShadingType 4"))
}

///|
test "conic fill retains existing fallbacks for unsupported alpha and stops" {
  let warning = "gradients are approximated with a solid colour"
  let alpha = conic_test_rect(alpha=0.75F)
  assert_false(alpha.bytes.to_string().contains("/ShadingType 4"))
  assert_true(alpha.warnings.contains(warning))
  let stop0 : @core.ColorStop = {
    offset: 0.0,
    color: 0xff0000ffU.reinterpret_as_int(),
  }
  let stop1 : @core.ColorStop = {
    offset: 1.0,
    color: 0x00ff00ffU.reinterpret_as_int(),
  }
  let transparent : @core.ColorStop = {
    offset: 0.5,
    color: 0x0000ff7fU.reinterpret_as_int(),
  }
  let close_zero : @core.ColorStop = { offset: 0.0000001, color: stop1.color, }
  let no_endpoint : @core.ColorStop = { offset: 0.9, color: stop1.color, }
  let many : Array[@core.ColorStop] = [
    for i in 0..<65 => { offset: i.to_double() / 64.0, color: stop0.color, }
  ]
  for
    stops in [
      [stop0, transparent, stop1],
      [stop0, stop0, stop1],
      [stop0, close_zero, stop1],
      [stop0, no_endpoint],
      many,
    ] {
    let res = conic_test_rect(stops~)
    assert_false(res.bytes.to_string().contains("/ShadingType 4"))
    assert_true(res.warnings.contains(warning))
  }
  let bad_angle = conic_test_rect(angle=7.0)
  assert_false(bad_angle.bytes.to_string().contains("/ShadingType 4"))
  let valid_max : Array[@core.ColorStop] = [
    for i in 0..<64 => { offset: i.to_double() / 63.0, color: stop0.color, }
  ]
  assert_true(
    conic_test_rect(stops=valid_max).bytes
    .to_string()
    .contains("/ShadingType 4"),
  )
}

///|
test "only regular in-bound paths receive conic meshes" {
  let coords = [0.0, 0.0, 0.0]
  assert_true(
    conic_covers_path(coords, {
      verbs: b"\x00\x01\x02\x03\x04",
      coordinates: [
        0.0, 0.0, 99.0, 0.0, 100.0, 20.0, 100.0, 40.0, 90.0, 100.0, 10.0, 100.0,
        0.0, 40.0,
      ],
    }),
  )
  assert_false(
    conic_covers_path(coords, { verbs: b"\x01", coordinates: [1.0, 2.0], }),
  )
  assert_false(
    conic_covers_path(coords, {
      verbs: b"\x05",
      coordinates: [1.0, 2.0, 20.0, 30.0],
    }),
  )
  assert_false(
    conic_covers_path(coords, {
      verbs: b"\x00\x01",
      coordinates: [1.0, 2.0, 16385.0, 0.0],
    }),
  )
  assert_false(
    conic_covers_path(coords, {
      verbs: b"\x00\x01",
      coordinates: [1.0, 2.0, 0.0 / 0.0, 0.0],
    }),
  )
}

///|
test "conic stops at the document budget without starving axial gradients" {
  let object = @core.ObjectBuilder::new()
  let stops = conic_test_stops()
  let conic = object.add_paint(@core.Gradient(2, [0.0, 50.0, 50.0], stops))
  let axial = object.add_paint(
    @core.Gradient(0, [0.0, 50.0, 90.0, 50.0], stops),
  )
  object.fill_paint(conic)
  for _ in 0..<129 {
    object.fill_rect(0.0F, 0.0F, 100.0F, 100.0F)
  }
  object.fill_paint(axial)
  object.fill_rect(0.0F, 0.0F, 100.0F, 100.0F)
  let res = write_bytes(conic_test_bytes(object), PdfOptions::new())
  let s = res.bytes.to_string()
  assert_eq(s.split("/ShadingType 4").to_array().length(), 129)
  assert_true(s.contains("/ShadingType 2"))
  assert_true(
    res.warnings.contains("gradients are approximated with a solid colour"),
  )
}

///|
test "conic does not change stroke and text fallbacks" {
  let paint = @core.Gradient(2, [0.0, 50.0, 50.0], conic_test_stops())
  for mode in [(true, false), (false, true), (true, true)] {
    let (stroke, text) = mode
    let res = write_bytes(
      gradient_test_document(paint, stroke~, text~),
      PdfOptions::new(),
    )
    assert_false(res.bytes.to_string().contains("/ShadingType 4"))
    assert_true(
      res.warnings.contains("gradients are approximated with a solid colour"),
    )
  }
}

///|
test "scoped conic retains placed and repeated path fallback" {
  let object = @core.ObjectBuilder::new()
  let brush = object.add_paint(
    @core.Gradient(2, [0.0, 15.0, 15.0], conic_test_stops()),
  )
  let index = object.add_path(
    @core.Inline({
      verbs: b"\x00\x01\x01\x04",
      coordinates: [0.0, 0.0, 30.0, 0.0, 15.0, 30.0],
    }),
  )
  object.fill_paint(brush)
  object.fill_path_at(index, 0, 30.0F, 12.0F)
  object.fill_path_run(0, [{ path: index, x: 4.0F, y: 7.0F, }])
  let result = write_bytes(conic_test_bytes(object), PdfOptions::new())
  assert_false(result.bytes.to_string().contains("/ShadingType 4"))
  assert_true(
    result.warnings.contains("gradients are approximated with a solid colour"),
  )
}

///|
test "singular or rounded local transforms fall back and do not leak past restore" {
  let object = @core.ObjectBuilder::new()
  let brush = object.add_paint(
    @core.Gradient(2, [0.0, 36.0, 36.0], conic_test_stops()),
  )
  object.fill_paint(brush)
  object.save()
  object.transform(1.0F, 1.0F, 1.0F, 1.0F, 0.0F, 0.0F)
  object.fill_rect(4.0F, 4.0F, 60.0F, 60.0F)
  object.restore()
  object.save()
  object.translate(0.0000001F, 0.0F)
  object.fill_rect(4.0F, 4.0F, 60.0F, 60.0F)
  object.restore()
  object.fill_rect(4.0F, 4.0F, 60.0F, 60.0F)
  let result = write_bytes(conic_test_bytes(object), PdfOptions::new())
  assert_eq(
    result.bytes.to_string().split("/ShadingType 4").to_array().length(),
    2,
  )
  assert_true(
    result.warnings.contains("gradients are approximated with a solid colour"),
  )
}

///|
test "parallel empty subpaths cannot consume document conic budget" {
  let object = @core.ObjectBuilder::new()
  let brush = object.add_paint(
    @core.Gradient(2, [0.0, 15.0, 15.0], conic_test_stops()),
  )
  let empty = object.add_path(
    @core.Inline({
      verbs: b"\x00\x01\x00\x01",
      coordinates: [0.0, 0.0, 30.0, 0.0, 0.0, 10.0, 30.0, 10.0],
    }),
  )
  let square = object.add_path(
    @core.Inline({
      verbs: b"\x00\x01\x01\x01\x04",
      coordinates: [0.0, 0.0, 30.0, 0.0, 30.0, 30.0, 0.0, 30.0],
    }),
  )
  object.fill_paint(brush)
  for _ in 0..<128 {
    object.fill_path(empty, 1)
  }
  object.fill_path(square, 1)
  object.fill_rect(40.0F, 40.0F, 20.0F, 20.0F)
  let result = write_bytes(conic_test_bytes(object), PdfOptions::new())
  let pdf = @utf8.decode_lossy(result.bytes)
  assert_eq(pdf.split("/ShadingType 4").to_array().length(), 3)
  let path_tail = pdf.split("/P0 scn\n").to_array()
  assert_eq(path_tail.length(), 2)
  let rect_tail = path_tail[1].split("/P1 scn\n").to_array()
  assert_eq(rect_tail.length(), 2)
  assert_true(rect_tail[0].contains(" l\nh\nf*\nQ"))
  assert_true(rect_tail[1].contains(" re\nf\nQ"))
  assert_true(
    result.warnings.contains("gradients are approximated with a solid colour"),
  )
}

///|
test "single contours with cancelling or collinear area remain ineligible" {
  let coords = [0.0, 0.0, 0.0]
  // One triangle, followed by the exact reverse traversal.
  assert_false(
    conic_covers_path(coords, {
      verbs: b"\x00\x01\x01\x01\x01\x04",
      coordinates: [0.0, 0.0, 30.0, 0.0, 15.0, 30.0, 30.0, 0.0, 0.0, 0.0],
    }),
  )
  assert_false(
    conic_covers_path(coords, {
      verbs: b"\x00\x03\x04",
      coordinates: [0.0, 0.0, 1.0, 1.0, 5.0, 5.0, 20.0, 20.0],
    }),
  )
}

///|
test "ignored transform operands disable conic until balanced restore" {
  let object = @core.ObjectBuilder::new()
  let brush = object.add_paint(
    @core.Gradient(2, [0.0, 36.0, 36.0], conic_test_stops()),
  )
  let malformed = 0.0F / 0.0F
  object.fill_paint(brush)
  for mode in 0..<3 {
    object.save()
    match mode {
      0 => object.transform(1.0F, 0.0F, 0.0F, 1.0F, malformed, 0.0F)
      1 => object.translate(malformed, 0.0F)
      _ => object.scale(malformed, 1.0F)
    }
    object.fill_rect(4.0F, 4.0F, 60.0F, 60.0F)
    object.restore()
  }
  object.fill_rect(4.0F, 4.0F, 60.0F, 60.0F)
  let result = write_bytes(conic_test_bytes(object), PdfOptions::new())
  assert_eq(
    result.bytes.to_string().split("/ShadingType 4").to_array().length(),
    2,
  )
  for kind in ["transform", "translation", "scale"] {
    assert_true(
      result.warnings.contains(
        "a non-finite or overflowing " + kind + " is ignored",
      ),
    )
  }
}

///|
test "ignored transform in actually entered child does not poison parent" {
  let writer = @core.DocumentWriter::new()
  let child = @core.ObjectBuilder::new()
  let conic = @core.Gradient(2, [0.0, 36.0, 36.0], conic_test_stops())
  let child_brush = child.add_paint(conic)
  child.translate(0.0F / 0.0F, 0.0F)
  child.fill_paint(child_brush)
  child.fill_rect(4.0F, 4.0F, 60.0F, 60.0F)
  let hash = writer.add_part("obj", child.encode())
  let parent = @core.ObjectBuilder::new()
  let ref = parent.add_object(hash, (0.0F, 0.0F, 64.0F, 64.0F))
  parent.use_object_at(ref, 20.0F, 20.0F)
  let parent_brush = parent.add_paint(conic)
  parent.fill_paint(parent_brush)
  parent.fill_rect(4.0F, 4.0F, 60.0F, 60.0F)
  let result = write_bytes(conic_test_bytes(parent, writer~), PdfOptions::new())
  assert_eq(
    result.bytes.to_string().split("/ShadingType 4").to_array().length(),
    2,
  )
  assert_true(
    result.warnings.contains(
      "a non-finite or overflowing translation is ignored",
    ),
  )
  assert_true(
    result.warnings.contains("gradients are approximated with a solid colour"),
  )
}
