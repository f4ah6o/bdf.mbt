///|
test "PS review opaque group keeps transformed temporary-surface bounds" {
  let b = @core.ObjectBuilder::new()
  b.fill_color(0xff0000ffU)
  b.group_begin(1, 0, 10, 10, 20, 20)
  b.fill_rect(0, 0, 80, 60)
  b.group_end()
  let ps = @utf8.decode(write_bytes(ps_test_doc(b)).bytes)
  assert_true(ps.contains("10 50 20 20 re W n setmatrix"))
  // Shear/rotation require transformed AABB, not a local-rectangle clip.
  assert_true(
    ps_group_clip((1, 1, -1, 1, 0, 0), 0, 0, 10, 20).contains(
      "-20 0 30 30 re W n setmatrix",
    ),
  )
}

///|
test "PS review negative image extents preserve asymmetric pixel order" {
  let image : PsImage = {
    width: 2,
    height: 1,
    components: 3,
    data: b"\xff\x00\x00\x00\x00\xff",
    jpeg: false,
    transform: None,
  }
  let normal = image.draw(0, 0, 2, 1, 10, 20, 40, 10, false)
  assert_eq(image.draw(0, 0, 2, 1, 50, 20, -40, 10, false), normal)
  assert_eq(image.draw(2, 0, -2, 1, 10, 20, 40, 10, false), normal)
  assert_eq(image.draw(0, 1, 2, -1, 10, 30, 40, -10, false), normal)
}

///|
test "PS review omitted-only pattern text reports no written font programs" {
  let writer = @core.DocumentWriter::new()
  let font = writer.add_part("font", ps_text_test_font())
  let b = @core.ObjectBuilder::new()
  let f = b.add_font({
    hash: Some(font),
    family: "Synthetic",
    weight: 400,
    style: 0,
  })
  b.font(f, 10)
  let image = b.add_image(writer.add_part("img", b"unused-pattern-image"))
  let paint = b.add_paint(@core.Pattern(image, 0, [1, 0, 0, 1, 0, 0]))
  b.fill_paint(paint)
  b.fill_text("A", 10, 20, 6)
  ps_test_view(writer, writer.add_part("obj", b.encode()))
  let result = write_bytes(writer.write_single(), options={
    ..PostScriptOptions::new(),
    unsupported: OmitWithWarnings,
  })
  assert_eq(result.fonts, 0)
  assert_true(result.warnings.length() > 0)
}
