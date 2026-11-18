///|
fn ps_test_doc(builder : @core.ObjectBuilder) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("obj", builder.encode())
  ps_test_view(writer, hash)
  writer.write_single()
}

///|
fn ps_test_view(writer : @core.DocumentWriter, hash : String) -> Unit {
  writer.add_view(
    Json::object({
      "id": Json::string("page"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(100),
          "h": Json::number(80),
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
}

///|
test "PS real DSC output and escaped device strings" {
  let b = @core.ObjectBuilder::new()
  b.fill_color(0xff0000ffU)
  b.fill_rect(10, 10, 20, 20)
  let o = {
    ..PostScriptOptions::new(),
    title: "bad\n%%Pages: 999 (x)\\日本",
    media_type: "x) pop (",
    copies: 2,
    collate: true,
    sides: "two-sided-short-edge",
    media_position: 3,
  }
  let r = write_bytes(ps_test_doc(b), options=o)
  let text = @utf8.decode(r.bytes)
  assert_eq(r.pages, 1)
  assert_eq(r.pictures, 0)
  assert_eq(r.warnings.length(), 0)
  assert_true(text.has_prefix("%!PS-Adobe-3.0\n"))
  assert_true(text.contains("/PageSize [100 80]"))
  assert_true(text.contains("10 10 20 20 re"))
  assert_true(text.contains("/NumCopies 2"))
  assert_true(!text.contains("\n%%Pages: 999"))
  assert_true(text.contains("\\012%%Pages: 999"))
  assert_true(text.contains("/MediaType (x\\) pop \\()"))
  for byte in r.bytes {
    assert_true(byte.to_int() < 128)
  }
}

///|
test "PS default rejects alpha and explicit omission reports it" {
  let b = @core.ObjectBuilder::new()
  b.alpha(0.5)
  b.fill_rect(10, 10, 20, 20)
  b.fill_rect(30, 30, 5, 5)
  let bytes = ps_test_doc(b)
  assert_true(
    try {
      ignore(write_bytes(bytes))
      false
    } catch {
      _ => true
    },
  )
  let r = write_bytes(bytes, options={
    ..PostScriptOptions::new(),
    unsupported: OmitWithWarnings,
  })
  assert_eq(r.warnings.length(), 1)
  assert_true(!@utf8.decode(r.bytes).contains("10 10 20 20 re"))
}

///|
test "PS masked group omits preceding content atomically" {
  let b = @core.ObjectBuilder::new()
  b.group_begin(1, 0, 0, 0, 100, 80)
  b.fill_rect(10, 10, 20, 20)
  b.mask_begin(0, 0, b"")
  b.fill_rect(0, 0, 50, 50)
  b.mask_end()
  b.group_end()
  b.fill_rect(70, 70, 2, 2)
  let r = write_bytes(ps_test_doc(b), options={
    ..PostScriptOptions::new(),
    unsupported: OmitWithWarnings,
  })
  let text = @utf8.decode(r.bytes)
  assert_true(!text.contains("10 10 20 20 re"))
  assert_true(!text.contains("0 0 50 50 re"))
  assert_true(text.contains("70 70 2 2 re"))
  assert_true(r.warnings.length() > 0)
}

///|
test "PS child state isolated and unmatched restore cannot pop parent" {
  let writer = @core.DocumentWriter::new()
  let child = @core.ObjectBuilder::new()
  child.fill_color(0xff0000ffU)
  child.fill_rect(1, 1, 2, 2)
  let hash = writer.add_part("obj", child.encode())
  let parent = @core.ObjectBuilder::new()
  parent.fill_color(0x0000ffff)
  parent.use_object(parent.add_object(hash, (0, 0, 4, 4)))
  parent.fill_rect(5, 5, 2, 2)
  let root = writer.add_part("obj", parent.encode())
  ps_test_view(writer, root)
  let text = @utf8.decode(write_bytes(writer.write_single()).bytes)
  assert_true(text.contains("1 0 0 rg"))
  assert_true(text.contains("0 0 1 rg"))
  let broken = @core.ObjectBuilder::new()
  broken.restore()
  broken.fill_rect(1, 1, 2, 2)
  assert_true(
    try {
      ignore(write_bytes(ps_test_doc(broken)))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "PS page selection blank sheets roles and placement" {
  let b = @core.ObjectBuilder::new()
  b.fill_rect(1, 1, 2, 2)
  let bytes = ps_test_doc(b)
  let o = {
    ..PostScriptOptions::new(),
    pages: Some([-1, 0, -1, 0, 999]),
    skip_roles: ["body"],
    place: Some(fn(_, _) { (120.0, 90.0, (1.0, 0.0, 0.0, -1.0, 10.0, 80.0)) }),
  }
  let r = write_bytes(bytes, options=o)
  assert_eq(r.pages, 3)
  assert_true(!@utf8.decode(r.bytes).contains("1 1 2 2 re"))
  assert_true(
    try {
      ignore(write_bytes(bytes, options={ ..o, views: ["missing"], }))
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(write_bytes(bytes, options={ ..o, pages: Some([]), }))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "PS budgets and nonfinite transforms fail rather than truncate" {
  let b = @core.ObjectBuilder::new()
  for _ in 0..<20 {
    b.fill_rect(1, 1, 2, 2)
  }
  let bytes = ps_test_doc(b)
  assert_true(
    try {
      ignore(
        write_bytes(bytes, options={
          ..PostScriptOptions::new(),
          max_instructions: 10,
        }),
      )
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(
        write_bytes(bytes, options={
          ..PostScriptOptions::new(),
          max_output_bytes: 1024,
        }),
      )
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(ps_num(0.0 / 0.0))
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(ps_mul((1.0e12, 0, 0, 1.0e12, 0, 0), (1.0e12, 0, 0, 1.0e12, 0, 0)))
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(ps_mul((1, 0, 0, 1, 0, 0), (0, 0, 0, 1, 0, 0)))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "PS path curves roundrect and Canvas open-subpath behavior" {
  let path : @core.Path = {
    verbs: b"\x01\x01\x04\x01\x08\x06",
    coordinates: [
      1, 2, 3, 4, 5, 6, 10, 10, 20, 20, 4, 40, 40, 5, 3, 0, 0, 6.283185307179586,
      0,
    ],
  }
  let text = ps_path(path)
  assert_true(text.contains("1 2 m"))
  assert_true(text.contains("3 4 l"))
  assert_true(text.contains("h\n1 2 m\n5 6 l"))
  assert_true(text.contains(" c\n"))
  assert_true(
    try {
      ignore(ps_path({ verbs: b"\x03", coordinates: [1], }))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "PS gradients use real shading and reject alpha pattern hard stops" {
  let stops : Array[@core.ColorStop] = [
    { offset: 0, color: 0xff0000ffU.reinterpret_as_int(), },
    { offset: 1, color: 0x0000ffff, },
  ]
  assert_true(
    ps_gradient(@core.Gradient(0, [0, 0, 20, 0], stops), false).contains(
      "/ShadingType 2",
    ),
  )
  assert_true(
    ps_gradient(@core.Gradient(1, [10, 10, 0, 10, 10, 10], stops), true).contains(
      "/DeviceGray",
    ),
  )
  assert_true(
    try {
      ignore(ps_gradient(@core.Pattern(0, 0, [1, 0, 0, 1, 0, 0]), false))
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(
        ps_gradient(
          @core.Gradient(0, [0, 0, 1, 1], [{ offset: 0, color: 1, }]),
          false,
        ),
      )
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(
        ps_gradient(
          @core.Gradient(0, [0, 0, 1, 1], [stops[0], stops[0]]),
          false,
        ),
      )
      false
    } catch {
      _ => true
    },
  )
}

///|
test "PS binary DAG reuse is limited by expanded work not only depth" {
  let writer = @core.DocumentWriter::new()
  let leaf = @core.ObjectBuilder::new()
  leaf.fill_rect(1, 1, 1, 1)
  let mut hash = writer.add_part("obj", leaf.encode())
  for _ in 0..<12 {
    let b = @core.ObjectBuilder::new()
    let n = b.add_object(hash, (0, 0, 2, 2))
    b.use_object(n)
    b.use_object(n)
    hash = writer.add_part("obj", b.encode())
  }
  ps_test_view(writer, hash)
  assert_true(
    try {
      ignore(
        write_bytes(writer.write_single(), options={
          ..PostScriptOptions::new(),
          max_instructions: 100,
        }),
      )
      false
    } catch {
      _ => true
    },
  )
}

///|
test "PS normal group resets alpha and restores surrounding state" {
  let b = @core.ObjectBuilder::new()
  b.alpha(0.5)
  b.group_begin(1, 0, 0, 0, 50, 50)
  b.fill_rect(3, 4, 5, 6)
  b.group_end()
  b.fill_rect(7, 8, 9, 10)
  let r = write_bytes(ps_test_doc(b), options={
    ..PostScriptOptions::new(),
    unsupported: OmitWithWarnings,
  })
  let text = @utf8.decode(r.bytes)
  assert_true(text.contains("3 4 5 6 re"))
  assert_true(!text.contains("7 8 9 10 re"))
  assert_eq(r.warnings.length(), 1)
}

///|
test "PS image y-down pixel matrix and crop closure" {
  let image : PsImage = {
    width: 2,
    height: 2,
    components: 3,
    data: b"\xff\x00\x00\x00\xff\x00\x00\x00\xff\xff\xff\x00",
    jpeg: false,
    transform: None,
  }
  let text = image.draw(0, 0, 2, 2, 10, 20, 30, 40, false)
  assert_true(text.contains("/ImageMatrix [2 0 0 2 0 0]"))
  assert_true(text.contains("10 20 30 40 re W n"))
  assert_true(text.has_suffix(">\nQ\n"))
  assert_eq(image.draw(0, 0, 0, 2, 10, 20, 30, 40, false), "")
}

///|
test "PS tiny nonzero matrix coefficients survive serialization" {
  assert_true(ps_num(1.0e-10) != "0")
  let matrix = ps_mul((1, 0, 0, 1, 0, 0), (1.0e-10, 0, 0, 1, 0, 0))
  assert_true(!ps_matrix(matrix).has_prefix("0 "))
  assert_eq(ps_num(-0.0), "0")
}

///|
test "PS grayscale follows fixed PostScript luma rather than RGB luminance" {
  assert_eq(ps_color_values(0xff0000ffU.reinterpret_as_int(), true), "0.299")
  assert_eq(ps_color_values(0x00ff00ff, true), "0.587")
  assert_eq(ps_color_values(0x0000ffff, true), "0.114")
}
