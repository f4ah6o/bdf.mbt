///|
test "PS review opaque group preserves fixed Go unclipped bounds" {
  let b = @core.ObjectBuilder::new()
  b.fill_color(0xff0000ffU)
  b.group_begin(1, 0, 10, 10, 20, 20)
  b.fill_rect(0, 0, 80, 60)
  b.group_end()
  let ps = @utf8.decode(write_bytes(ps_test_doc(b)).bytes)
  // Fixed Go preserves the group state scope but does not clip opaque bounds.
  assert_true(ps.contains("q [] 0 d 0 J 0 j 10 M"))
  assert_false(ps.contains("10 10 20 20 re W"))
  assert_true(ps.contains("0 0 80 60 re"))
}

///|
test "PS review negative image extents preserve fixed Go signed transforms" {
  let image : PsImage = {
    width: 2,
    height: 1,
    components: 3,
    data: b"\xff\x00\x00\x00\x00\xff",
    jpeg: false,
    transform: None,
  }
  // These signed crop/transform commands match the pinned Go exporter.
  assert_true(image.draw(0, 0, 2, 1, 50, 20, -40, 10, false).contains(
    "50 20 -40 10 re W n\n-40 0 0 10 50 20 cm",
  ))
  assert_true(image.draw(2, 0, -2, 1, 10, 20, 40, 10, false).contains(
    "10 20 40 10 re W n\n-40 0 0 10 50 20 cm",
  ))
  assert_true(image.draw(0, 1, 2, -1, 10, 30, 40, -10, false).contains(
    "10 30 40 -10 re W n\n40 0 0 10 10 20 cm",
  ))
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
