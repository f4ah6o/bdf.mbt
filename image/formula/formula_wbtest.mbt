///|
fn fixture_glyph(ch : Char) -> Glyph? {
  if !is_glyph(ch) && ch != '+' {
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
  ignore(layout_object(String::make(256, 'x'), 256.0, fixture_glyph))
}

///|
test "glyph path bounds and malformed outlines are rejected" {
  let valid = fixture_glyph('x').unwrap()
  for advance in [0.0, 4.001, 0.0 / 0.0, 1.0 / 0.0] {
    rejects("x", 12.0, _ => Some({ ..valid, advance, }))
  }
  let paths : Array[@core.Path] = [
    { ..valid.outline, verbs: Bytes::make(129, 0), },
    { ..valid.outline, verbs: b"\x00\x01\x01\x01", },
    { ..valid.outline, verbs: b"\x00\x01\x04", },
    { ..valid.outline, verbs: b"\x00\x01\x01\x02\x04", },
    { ..valid.outline, coordinates: [0.0], },
    { ..valid.outline, coordinates: [0.0, 0.0, 1.0, 1.0, 2.0, 2.0, 3.0, 3.0], },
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
  ]
  for path in paths {
    rejects("x", 12.0, _ => Some({ ..valid, outline: path, }))
  }
}
