///|
fn gradient_test_document(
  paint : @core.Paint,
  stroke~ : Bool = false,
  text~ : Bool = false,
) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let index = object.add_paint(paint)
  if text {
    let font = object.add_font({
      hash: None,
      family: "Helvetica",
      weight: 400,
      style: 0,
    })
    object.font(font, 32.0F)
    if stroke {
      object.stroke_paint(index)
      object.stroke_text("MMM", 0.0F, 60.0F, 80.0F)
    } else {
      object.fill_paint(index)
      object.fill_text("MMM", 0.0F, 60.0F, 80.0F)
    }
  } else if stroke {
    object.stroke_paint(index)
    object.line(10.0F, 0, 0, 10.0F)
    let path = object.add_path(
      @core.Inline({
        verbs: b"\x00\x01",
        coordinates: [0.0, 50.0, 100.0, 50.0],
      }),
    )
    object.stroke_path(path)
  } else {
    object.fill_paint(index)
    object.fill_rect(0.0F, 0.0F, 100.0F, 100.0F)
  }
  let hash = writer.add_part("obj", object.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("page"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(100.0),
          "h": Json::number(100.0),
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
test "PDF uses gradient text fills and warns for solid text strokes" {
  let stops : Array[@core.ColorStop] = [
    { offset: 0.0, color: 0xff0000ffU.reinterpret_as_int(), },
    { offset: 1.0, color: 0x0000ffffU.reinterpret_as_int(), },
  ]
  let paint = @core.Gradient(0, [0.0, 0.0, 100.0, 0.0], stops)
  let fill = write_bytes(
    gradient_test_document(paint, text=true),
    PdfOptions::new(),
  )
  assert_true(fill.bytes.to_string().contains("/Pattern cs"))
  assert_false(
    fill.warnings.contains("gradients are approximated with a solid colour"),
  )
  let stroke = write_bytes(
    gradient_test_document(paint, stroke=true, text=true),
    PdfOptions::new(),
  )
  assert_true(
    stroke.warnings.contains("gradients are approximated with a solid colour"),
  )
  assert_true(stroke.bytes.to_string().contains("1 Tr"))
}

///|
test "PDF writes opaque axial and radial gradient patterns" {
  let stops : Array[@core.ColorStop] = [
    { offset: 0.0, color: 0xff0000ffU.reinterpret_as_int(), },
    { offset: 1.0, color: 0x0000ffffU.reinterpret_as_int(), },
  ]
  for
    (kind, coordinates, shading) in [
      (0, [0.0, 0.0, 100.0, 0.0], "/ShadingType 2"),
      (1, [50.0, 50.0, 0.0, 50.0, 50.0, 50.0], "/ShadingType 3"),
    ] {
    let result = write_bytes(
      gradient_test_document(@core.Gradient(kind, coordinates, stops)),
      PdfOptions::new(),
    )
    let pdf = result.bytes.to_string()
    assert_true(pdf.contains(shading))
    assert_true(pdf.contains("/PatternType 2"))
    assert_true(pdf.contains("/Pattern cs"))
    assert_false(
      result.warnings.contains("gradients are approximated with a solid colour"),
    )
    assert_eq(@pdf.convert(result.bytes).pages, 1)
  }
}

///|
test "PDF keeps warnings for gradients outside the supported subset" {
  let stops : Array[@core.ColorStop] = [
    { offset: 0.0, color: 0xff000080U.reinterpret_as_int(), },
    { offset: 1.0, color: 0x0000ffffU.reinterpret_as_int(), },
  ]
  let result = write_bytes(
    gradient_test_document(@core.Gradient(0, [0.0, 0.0, 100.0, 0.0], stops)),
    PdfOptions::new(),
  )
  assert_true(
    result.warnings.contains("gradients are approximated with a solid colour"),
  )
  assert_false(result.bytes.to_string().contains("/PatternType 2"))
  let stroke = write_bytes(
    gradient_test_document(
      @core.Gradient(0, [0.0, 0.0, 100.0, 0.0], stops),
      stroke=true,
    ),
    PdfOptions::new(),
  )
  assert_true(
    stroke.warnings.contains("gradients are approximated with a solid colour"),
  )
}

///|
test "PDF writes a gradient stroke as a shading pattern" {
  let stops : Array[@core.ColorStop] = [
    { offset: 0.0, color: 0xff0000ffU.reinterpret_as_int(), },
    { offset: 1.0, color: 0x0000ffffU.reinterpret_as_int(), },
  ]
  let result = write_bytes(
    gradient_test_document(
      @core.Gradient(0, [0.0, 0.0, 100.0, 0.0], stops),
      stroke=true,
    ),
    PdfOptions::new(),
  )
  assert_true(result.bytes.to_string().contains("/Pattern CS"))
  assert_false(
    result.warnings.contains("gradients are approximated with a solid colour"),
  )
}

///|
test "PDF uses stitching functions for opaque multistop gradients" {
  let stops : Array[@core.ColorStop] = [
    { offset: 1.0, color: 0x0000ffffU.reinterpret_as_int(), },
    { offset: 0.0, color: 0xff0000ffU.reinterpret_as_int(), },
    { offset: 0.25, color: 0x00ff00ffU.reinterpret_as_int(), },
  ]
  let result = write_bytes(
    gradient_test_document(@core.Gradient(0, [0.0, 0.0, 100.0, 0.0], stops)),
    PdfOptions::new(),
  )
  let pdf = result.bytes.to_string()
  assert_true(pdf.contains("/FunctionType 3"))
  assert_true(pdf.contains("/Bounds [0.25]"))
  assert_eq(@pdf.convert(result.bytes).pages, 1)
}

///|
test "PDF refuses gradient bounds that round to the same PDF number" {
  let stops : Array[@core.ColorStop] = [
    { offset: 0.0, color: 0xff0000ffU.reinterpret_as_int(), },
    { offset: 0.0000005, color: 0x00ff00ffU.reinterpret_as_int(), },
    { offset: 1.0, color: 0x0000ffffU.reinterpret_as_int(), },
  ]
  let result = write_bytes(
    gradient_test_document(@core.Gradient(0, [0.0, 0.0, 100.0, 0.0], stops)),
    PdfOptions::new(),
  )
  assert_true(
    result.warnings.contains("gradients are approximated with a solid colour"),
  )
  assert_false(result.bytes.to_string().contains("/PatternType 2"))
}
