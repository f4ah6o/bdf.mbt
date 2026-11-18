///|
test "PS Type3 banks are defined in setup and reused across selected pages" {
  let b = @core.ObjectBuilder::new()
  b.fill_text("AB A", 10, 30, 0)
  let r = write_bytes(ps_test_doc(b), options={
    ..PostScriptOptions::new(),
    fallback_font: Some(ps_text_test_font()),
    pages: Some([0, 0]),
  })
  let text = @utf8.decode(r.bytes)
  let pieces = text.split("%%EndSetup").to_array()
  assert_eq(pieces.length(), 2)
  assert_true(pieces[0].contains("/FontType 3"))
  assert_true(!pieces[1].contains("/FontType 3"))
  assert_true(pieces[1].contains("xshow"))
  assert_eq(r.pages, 2)
  assert_eq(r.fonts, 1)
  assert_eq(r.warnings.length(), 0)
}

///|
test "PS stroke and gradient text retain paths without Type3 resources" {
  let b = @core.ObjectBuilder::new()
  b.stroke_text("AB", 10, 20, 0)
  let gradient = b.add_paint(
    @core.Gradient(0, [0, 0, 80, 0], [
      { offset: 0, color: 0xff0000ffU.reinterpret_as_int(), },
      { offset: 1, color: 0x0000ffff, },
    ]),
  )
  b.fill_paint(gradient)
  b.fill_text("AB", 10, 40, 0)
  let r = write_bytes(ps_test_doc(b), options={
    ..PostScriptOptions::new(),
    fallback_font: Some(ps_text_test_font()),
  })
  let text = @utf8.decode(r.bytes)
  assert_true(!text.contains("/FontType 3"))
  assert_true(!text.contains("xshow"))
  assert_true(text.contains("shfill"))
  assert_eq(r.fonts, 1)
}

///|
test "PS Type3 definitions count against total byte budget" {
  let b = @core.ObjectBuilder::new()
  b.fill_text("AB", 10, 20, 0)
  let data = ps_test_doc(b)
  let options = {
    ..PostScriptOptions::new(),
    fallback_font: Some(ps_text_test_font()),
  }
  let r = write_bytes(data, options~)
  assert_true(
    try {
      ignore(
        write_bytes(data, options={
          ..options,
          max_output_bytes: r.bytes.length() - 1,
        }),
      )
      false
    } catch {
      Limit(message) => message == "PostScript output bytes"
      _ => false
    },
  )
  let exact = write_bytes(data, options={
    ..options,
    max_output_bytes: r.bytes.length(),
  })
  assert_eq(exact.bytes, r.bytes)
}

///|
test "PS failed omitted fill run does not register partial Type3 fonts" {
  let b = @core.ObjectBuilder::new()
  b.fill_text("AZ", 10, 20, 0)
  let r = write_bytes(ps_test_doc(b), options={
    ..PostScriptOptions::new(),
    fallback_font: Some(ps_text_test_font()),
    unsupported: OmitWithWarnings,
  })
  assert_eq(r.fonts, 0)
  assert_eq(r.warnings.length(), 1)
  assert_true(!@utf8.decode(r.bytes).contains("/FontType 3"))
}

///|
test "PS magnified Type3 text keeps subdecimal glyph displacements" {
  let b = @core.ObjectBuilder::new()
  b.scale(1000000, 1)
  b.fill_text("AA", 0, 20, 0.00008)
  let result = write_bytes(ps_test_doc(b), options={
    ..PostScriptOptions::new(),
    fallback_font: Some(ps_text_test_font()),
  })
  let ps = @utf8.decode(result.bytes)
  assert_false(ps.contains("[0 0] xshow"))
  assert_true(ps.contains("xshow"))
}
