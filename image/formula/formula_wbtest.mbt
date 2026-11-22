///|
fn fixture_glyph(ch : Char) -> Glyph? {
  if !is_glyph(ch) &&
    ch != '+' &&
    ch != '-' &&
    ch != '=' &&
    ch != '(' &&
    ch != ')' {
    return None
  }
  Some({
    advance: 0.625,
    outline: {
      verbs: b"\x00\x01\x01\x01\x04",
      coordinates: [0.0, -0.5, 0.5, -0.5, 0.5, 0.0, 0.0, 0.0],
    },
  })
}

///|
fn near(actual : Double, expected : Double) -> Unit raise {
  assert_true((actual - expected).abs() < 0.0001)
}

///|
fn decode_formula_placements(
  resources : @core.ObjectResources,
) -> Array[(Int32, Double, Double)] raise {
  let reader = @core.Reader::new(resources.object.ops)
  assert_eq(reader.u8(), 0x10)
  ignore(reader.take(4))
  assert_eq(reader.u8(), 0x25)
  assert_eq(reader.u8(), 0)
  let count = reader.varuint()
  let out : Array[(Int32, Double, Double)] = []
  for _ in 0..<count {
    let path = reader.varuint()
    let x = reader.f32()
    let y = reader.f32()
    out.push((path, x, y))
  }
  assert_eq(reader.remaining(), 0)
  out
}

///|
test "path-only x^2+y_1 has ordered scripts and padded wire bounds" {
  let result = layout_object("x^2+y_1", 32.0, fixture_glyph)
  assert_eq(@core.hash_of(result.bytes), "bec23c9d5261c2d41824255561ab4571")
  let resources = @core.decode_object_resources(result.bytes)
  assert_eq(resources.paths.length(), 5)
  assert_true(resources.fonts.is_empty())
  assert_true(resources.object.images.is_empty())
  assert_true(resources.object.objects.is_empty())
  let (x, y, width, span) = resources.object.bbox
  assert_true(x <= 0.0 && y <= -result.height)
  assert_true(x + width >= 93.19999 && y + span >= result.depth)
  near(result.width, 96.0)
  near(result.height, 30.4)
  near(result.depth, 12.8)
  let double = layout_object("x^2+y_1", 64.0, fixture_glyph)
  near(double.width, result.width * 2.0)
  near(double.height, result.height * 2.0)
  near(double.depth, result.depth * 2.0)
  assert_eq(
    result.bytes,
    layout_object("x^{2} + y_{1}", 32.0, fixture_glyph).bytes,
  )
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("obj", result.bytes)
  let doc = @core.open_single(writer.write_single())
  assert_eq(doc.part(hash), result.bytes)
}

///|
test "same glyph is resolved once per call and same scaled path is reused" {
  let called : Array[Char] = []
  let result = layout_object("x_2^2 + x^{x^2}", 32.0, ch => {
    called.push(ch)
    fixture_glyph(ch)
  })
  assert_eq(called, ['x', '2', '+'])
  let resources = @core.decode_object_resources(result.bytes)
  assert_eq(resources.paths.length(), 5)
  let other = layout_object("x^2_2+x^{x^2}", 32.0, fixture_glyph)
  assert_eq(result.bytes, other.bytes)
}

///|
fn rejects(
  text : String,
  size : Double,
  glyph : (Char) -> Glyph?,
) -> Unit raise {
  let result = Ok(layout_object(text, size, glyph)) catch {
    error => Err(error)
  }
  assert_true(result is Err(FormulaError(_)))
}

///|
test "malformed subsets fail before calling the glyph provider" {
  for
    invalid in [
      "", "  ", "+x", "x+", "x++y", "a{b}", "x}", "x^", "x^{}", "x^{2", "x^2^3",
      "x_1_2", "x^{+1}", "x^2\\sqrt{y}", "α", "x^{x^{x^{x^{x^2}}}}}",
      "-", "--x", "x-", "x=", "=x", "x+-y", "()", "(x", "x)", "(x)^2^3",
      "\\frac", "\\frac{a}", "\\frac{}{b}", "\\frac{a}{}", "\\frac a b",
      "(((((x)))))", "\\frac{1}{\\frac{1}{\\frac{1}{\\frac{1}{\\frac{1}{2}}}}}",
    ] {
    rejects(invalid, 32.0, _ => abort("invalid formula requested a glyph"))
  }
  rejects(String::make(257, 'x'), 32.0, fixture_glyph)
  rejects("x", 0.999, fixture_glyph)
  rejects("x", 256.001, fixture_glyph)
  rejects("x", 0.0 / 0.0, fixture_glyph)
  rejects("x", 1.0 / 0.0, fixture_glyph)
  rejects("x^2", 32.0, ch => if ch == 'x' { fixture_glyph(ch) } else { None })
  ignore(layout_object("x^{x^{x^{x^2}}}", 1.0, fixture_glyph))
  ignore(layout_object("((((x))))", 32.0, fixture_glyph))
  ignore(layout_object(String::make(256, 'x'), 256.0, fixture_glyph))
}

///|
test "glyph path bounds and malformed outlines are rejected" {
  let valid = fixture_glyph('x').unwrap()
  for advance in [0.0, 4.001, 0.0 / 0.0, 1.0 / 0.0] {
    rejects("x", 12.0, _ => Some({ ..valid, advance, }))
  }
  let paths : Array[@core.Path] = [
    { ..valid.outline, verbs: Bytes::make(513, 0), },
    { ..valid.outline, verbs: b"\x00\x01\x01\x01", },
    { ..valid.outline, verbs: b"\x00\x01\x04", },
    { ..valid.outline, verbs: b"\x00\x01\x01\x05\x04", },
    { ..valid.outline, coordinates: [0.0], },
    { ..valid.outline, coordinates: [0.0, 0.0, 1.0, 1.0, 2.0, 2.0, 3.0, 3.0], },
    {
      verbs: b"\x00\x02\x02\x04",
      coordinates: [0.0, 0.0, 0.25, 0.0, 0.5, 0.0, 0.25, 0.0, 0.0, 0.0],
    },
    {
      verbs: b"\x00\x03\x04",
      coordinates: [0.0, 0.0, 0.1, 0.0, 0.2, 0.0, 0.3, 0.0],
    },
    {
      ..valid.outline,
      coordinates: [0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0, 2.0],
    },
    {
      ..valid.outline,
      coordinates: [0.0, -0.5, 4.001, -0.5, 0.5, 0.0, 0.0, 0.0],
    },
    {
      ..valid.outline,
      coordinates: [0.0, -0.5, 1.0 / 0.0, -0.5, 0.5, 0.0, 0.0, 0.0],
    },
    {
      verbs: b"\x00\x02\x04",
      coordinates: [0.0, 0.0, 4.001, -0.5, 0.5, 0.0],
    },
    {
      verbs: b"\x00\x03\x04",
      coordinates: [0.0, 0.0, 0.1, 0.0, 0.0 / 0.0, -0.5, 0.5, 0.0],
    },
    // Non-collinear zero-width folded/retracing polygon loop.
    {
      verbs: b"\x00\x01\x01\x01\x04",
      coordinates: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 1.0, 0.0],
    },
    // Zero-width retracing quadratic loop.
    {
      verbs: b"\x00\x02\x02\x04",
      coordinates: [0.0, 0.0, 0.5, -0.5, 1.0, 0.0, 0.5, -0.5, 0.0, 0.0],
    },
  ]
  for path in paths {
    rejects("x", 12.0, _ => Some({ ..valid, outline: path, }))
  }
}

///|
test "self-intersecting contours with cancelling signed area are accepted" {
  // Exact bow-tie contour M(0,0) L(1,1) L(0,1) L(1,0) Z whose signed area sums to 0.
  let bowtie : Glyph = {
    advance: 1.0,
    outline: {
      verbs: b"\x00\x01\x01\x01\x04",
      coordinates: [0.0, 0.0, 1.0, 1.0, 0.0, 1.0, 1.0, 0.0],
    },
  }
  let res = layout_object("x", 32.0, _ => Some(bowtie))
  let resources = @core.decode_object_resources(res.bytes)
  assert_eq(resources.paths.length(), 1)
  guard resources.paths[0] is @core.Inline(p) else {
    abort("expected inline bow-tie path")
  }
  assert_eq(p.verbs, b"\x00\x01\x01\x01\x04")
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("obj", res.bytes)
  let doc = @core.open_single(writer.write_single())
  assert_eq(doc.part(hash), res.bytes)

  // Symmetric cubic S-curve and quadratic figure-8 contours with cancelling signed area.
  let cubic_s : Glyph = {
    advance: 0.625,
    outline: {
      verbs: b"\x00\x03\x04",
      coordinates: [0.0, 0.0, 0.0, -0.5, 0.5, 0.5, 0.5, 0.0],
    },
  }
  let quad_fig8 : Glyph = {
    advance: 1.0,
    outline: {
      verbs: b"\x00\x02\x02\x04",
      coordinates: [0.0, 0.0, 0.25, -0.5, 0.5, 0.0, 0.75, 0.5, 1.0, 0.0],
    },
  }
  let curved = layout_object("x+y", 32.0, ch => {
    match ch {
      'x' => Some(cubic_s)
      'y' => Some(quad_fig8)
      '+' => Some(bowtie)
      _ => None
    }
  })
  assert_eq(@core.decode_object_resources(curved.bytes).paths.length(), 3)
}

///|
test "quadratic and cubic curved glyph outlines are validated and preserved" {
  let quad_glyph : Glyph = {
    advance: 0.625,
    outline: {
      verbs: b"\x00\x02\x02\x04",
      coordinates: [0.0, -0.25, 0.25, -0.75, 0.5, -0.25, 0.25, 0.25, 0.0, -0.25],
    },
  }
  let cubic_glyph : Glyph = {
    advance: 0.625,
    outline: {
      verbs: b"\x00\x03\x04",
      coordinates: [0.0, 0.0, 0.0, -0.5, 0.5, -0.5, 0.5, 0.0],
    },
  }
  let result = layout_object("x+y", 32.0, ch => {
    match ch {
      'x' => Some(quad_glyph)
      'y' => Some(cubic_glyph)
      '+' => fixture_glyph(ch)
      _ => None
    }
  })
  let resources = @core.decode_object_resources(result.bytes)
  assert_eq(resources.paths.length(), 3)
  guard resources.paths[0] is @core.Inline(p0) && p0.verbs == b"\x00\x02\x02\x04" else {
    abort("expected preserved quadratic path")
  }
  guard resources.paths[2] is @core.Inline(p2) && p2.verbs == b"\x00\x03\x04" else {
    abort("expected preserved cubic path")
  }
}

///|
test "extended operators, parentheses, and stacked fractions lay out cleanly" {
  let res = layout_object("a=-\\frac{x+1}{(y-1)^2}", 32.0, fixture_glyph)
  let resources = @core.decode_object_resources(res.bytes)
  let placements = decode_formula_placements(resources)
  // 0:'a', 1:'=', 2:'-', 3..5:numerator ('x','+','1'), 6..11:denominator ('(','y','-','1',')','2'), 12:bar.
  assert_eq(placements.length(), 13)
  // Unary '-' stays tight to its operand while binary '=' keeps operator padding.
  assert_true(placements[1].1 > 0.625 * 32.0)
  assert_true(placements[2].1 > placements[1].1 + 0.625 * 32.0)
  // Fraction bar is the last path added in the fraction slot (right before trailing run).
  let bar_index = placements.length() - 1
  let (bar_path_idx, bar_x, bar_y) = placements[bar_index]
  guard resources.paths[bar_path_idx] is @core.Inline(bar_path) else {
    abort("expected inline fraction bar")
  }
  let bar_width = bar_path.coordinates[2]
  let bar_height = bar_path.coordinates[5]
  near(bar_x, placements[2].1 + 0.625 * 32.0 + 32.0 * 0.06)
  // Numerator glyphs (x, +, 1: indices 3..5) lie strictly above the bar.
  for i in 3..<=5 {
    let (_, _, py) = placements[i]
    assert_true(py < bar_y, msg="numerator must sit above fraction bar")
  }
  // Denominator glyphs ((, y, -, 1, ), 2: indices 6..11) lie below the bar.
  for i in 6..<=11 {
    let (_, _, py) = placements[i]
    assert_true(
      py > bar_y + bar_height,
      msg="denominator must sit below fraction bar",
    )
  }
  let double = layout_object("a=-\\frac{x+1}{(y-1)^2}", 64.0, fixture_glyph)
  near(double.width, res.width * 2.0)
  near(double.height, res.height * 2.0)
  near(double.depth, res.depth * 2.0)
  // Nested fraction + script on fraction.
  let nested = layout_object("\\frac{1}{\\frac{a}{b}}^2", 24.0, fixture_glyph)
  assert_true(nested.height > 12.0 && nested.depth > 10.0)
  let (bx, by, bw, bh) = resources.object.bbox
  assert_true(bx <= 0.0 && by <= -res.height)
  assert_true(bx + bw >= bar_x + bar_width && by + bh >= res.depth)
  for placement in placements {
    let (path_idx, px, py) = placement
    guard resources.paths[path_idx] is @core.Inline(p) else {
      abort("expected inline formula path")
    }
    for i in 0..<(p.coordinates.length() / 2) {
      let vx = px + p.coordinates[i * 2]
      let vy = py + p.coordinates[i * 2 + 1]
      assert_true(vx >= bx && vx <= bx + bw && vy >= by && vy <= by + bh)
    }
  }
}
