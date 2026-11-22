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
      "x_1_2", "x^{+1}", "x^2\\unknown{y}", "α", "x^{x^{x^{x^{x^2}}}}}",
      "-", "--x", "x-", "x=", "=x", "x+-y", "()", "(x", "x)", "(x)^2^3",
      "\\frac", "\\frac{a}", "\\frac{}{b}", "\\frac{a}{}", "\\frac a b",
      "(((((x)))))", "\\frac{1}{\\frac{1}{\\frac{1}{\\frac{1}{\\frac{1}{2}}}}}",
      "\\sqrt", "\\sqrt{}", "\\sqrt[]{x}", "\\sqrt[3]", "\\left", "\\left(",
      "\\left(x)", "\\right)", "[", "[]", "(x]", "[x)", "\\cdot x", "x \\cdot",
      "x,", ",x", "1.", ".1", "x^{\\cdot}",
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

///|
fn ext_fixture_glyph(ch : Char) -> Glyph? {
  match ch {
    '[' | ']' | '|' | ',' | '.' | '<' | '>' | '\u2211' | '\u220f' | '\u222b' |
    '\u22c5' | '\u00d7' | '\u00b1' | '\u2264' | '\u2265' | '\u2260' |
    '\u2248' | '\u2192' | 'α' | 'β' | 'γ' | 'δ' | 'ε' | 'θ' | 'λ' | 'μ' |
    'π' | 'σ' | 'φ' | 'ω' | 'Δ' | 'Σ' | 'Ω' | '∞' | '∂' =>
      Some({
        advance: 0.625,
        outline: {
          verbs: b"\x00\x01\x01\x01\x04",
          coordinates: [0.0, -0.5, 0.5, -0.5, 0.5, 0.0, 0.0, 0.0],
        },
      })
    _ => fixture_glyph(ch)
  }
}

///|
test "radicals, stretchy delimiters, large operators, and symbol commands lay out cleanly" {
  // Radicals: simple, indexed, and containing a fraction.
  let sq_simple = layout_object("\\sqrt{x^2+y^2}", 32.0, ext_fixture_glyph)
  let sq_idx = layout_object("\\sqrt[3]{x+1}", 32.0, ext_fixture_glyph)
  let sq_frac = layout_object("\\sqrt{\\frac{a+b}{c}}", 32.0, ext_fixture_glyph)
  for sq in [sq_simple, sq_idx, sq_frac] {
    let resources = @core.decode_object_resources(sq.bytes)
    assert_true(
      resources.paths.any(entry => {
        entry is @core.Inline(p) && p.verbs.length() == 10
      }),
      msg="expected 10-verb radical polygon",
    )
    let (bx, by, bw, bh) = resources.object.bbox
    assert_true(bx <= 0.0 && by <= -sq.height && by + bh >= sq.depth)
    assert_true(bw > 0.0)
  }
  assert_true(sq_idx.width > layout_object("\\sqrt{x+1}", 32.0, ext_fixture_glyph).width)
  assert_true(
    sq_frac.height > layout_object("\\sqrt{x+1}", 32.0, ext_fixture_glyph).height,
  )
  assert_true(sq_frac.depth > sq_simple.depth)

  // Stretchy \left..\right delimiters scale taller than unstretched delimiters.
  let stretch = layout_object("\\left(\\frac{a}{b}\\right) + [x+1] + \\left|x\\right|", 32.0, ext_fixture_glyph)
  let stretch_res = @core.decode_object_resources(stretch.bytes)
  let plain_open = layout_object("(x)", 32.0, ext_fixture_glyph)
  let plain_open_h = {
    let mut h = 0.0
    for entry in @core.decode_object_resources(plain_open.bytes).paths {
      if entry is @core.Inline(p) {
        for i in 0..<(p.coordinates.length() / 2) {
          h = Double::max(h, -p.coordinates[i * 2 + 1])
        }
      }
    }
    h
  }
  let mut max_stretched_span = 0.0
  for entry in stretch_res.paths {
    if entry is @core.Inline(p) {
      let mut lo = 1.0e10
      let mut hi = -1.0e10
      for i in 0..<(p.coordinates.length() / 2) {
        let py = p.coordinates[i * 2 + 1]
        lo = Double::min(lo, py)
        hi = Double::max(hi, py)
      }
      max_stretched_span = Double::max(max_stretched_span, hi - lo)
    }
  }
  assert_true(max_stretched_span > plain_open_h * 1.4)

  // Large operators (\sum / \prod centered limits; \int side scripts).
  let sum_res = layout_object("\\sum_{i=1}^{n} x_i", 32.0, ext_fixture_glyph)
  let sum_placements = decode_formula_placements(
    @core.decode_object_resources(sum_res.bytes),
  )
  // Expect \sum glyph first, superscript centered above it, subscript centered below it.
  assert_true(sum_placements.length() >= 6)
  let (_, sum_x, sum_y) = sum_placements[0]
  let (_, sup_x, sup_y) = sum_placements[1]
  let (_, sub_x, sub_y) = sum_placements[2]
  assert_true(sup_y < sum_y, msg="sum upper limit must sit above operator")
  assert_true(sub_y > sum_y, msg="sum lower limit must sit below operator")
  assert_true((sup_x - sum_x).abs() < 32.0)
  assert_true((sub_x - sum_x).abs() < 32.0)

  let prod_int = layout_object("\\prod_{k=1}^{m} a_k + \\int_0^1 x", 32.0, ext_fixture_glyph)
  assert_true(prod_int.height > 20.0 && prod_int.depth > 5.0)

  // Greek & relational commands + scaling check.
  let rel = layout_object("\\alpha + \\beta \\le \\pi \\cdot x - 1.5, y", 32.0, ext_fixture_glyph)
  let rel2 = layout_object("\\alpha + \\beta \\le \\pi \\cdot x - 1.5, y", 64.0, ext_fixture_glyph)
  near(rel2.width, rel.width * 2.0)
  near(rel2.height, rel.height * 2.0)
  near(rel2.depth, rel.depth * 2.0)
}

///|
test "radical index and superscript at same depth do not share cached glyph scale" {
  let a = layout_object("\\sqrt[2]{x}+x^2", 32.0, ext_fixture_glyph)
  let b = layout_object("x^2+\\sqrt[2]{x}", 32.0, ext_fixture_glyph)
  assert_true((a.width - b.width).abs() < 1.0e-6)
  assert_eq(@core.decode_object_resources(a.bytes).paths.length(), 5)
  assert_eq(@core.decode_object_resources(b.bytes).paths.length(), 5)
}
