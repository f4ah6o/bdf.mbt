///|
fn leaf_test_data(
  shapes : String,
  viewport~ : String = "width='12' height='12'",
) -> Bytes {
  @utf8.encode(
    "<svg xmlns='http://www.w3.org/2000/svg' " +
    viewport +
    ">" +
    shapes +
    "</svg>",
  )
}

///|
fn leaf_test_draw(data : Bytes, mode : Int32) -> PdfResult raise {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let image = object.add_image(writer.add_part("img", data))
  if mode == 1 || mode == 3 {
    object.image_sub(image, 0.0F, 0.0F, 2.0F, 2.0F, 80.0F, 80.0F, 24.0F, 24.0F)
  }
  if mode == 4 || mode == 6 || mode == 7 {
    object.save()
    object.transform(0.0F, 1.0F, -1.0F, 0.0F, 118.0F, 0.0F)
    if mode < 7 {
      object.image(image, 80.0F, 80.0F, 24.0F, 24.0F)
    }
    object.restore()
  }
  if mode != 3 && mode != 6 {
    object.image(image, 0.0F, 0.0F, 24.0F, 24.0F)
  }
  if mode == 2 {
    object.image_sub(image, 0.0F, 0.0F, 2.0F, 2.0F, 80.0F, 80.0F, 24.0F, 24.0F)
  }
  if mode == 5 || mode == 8 {
    object.save()
    object.transform(0.0F, 1.0F, -1.0F, 0.0F, 118.0F, 0.0F)
    if mode < 7 {
      object.image(image, 80.0F, 80.0F, 24.0F, 24.0F)
    }
    object.restore()
  }
  object.fill_color(0x102030ffU)
  object.fill_rect(110.0F, 110.0F, 3.0F, 3.0F)
  write_bytes(conic_test_bytes(object, writer~), PdfOptions::new())
}

///|
test "leaf SVG accepts root declared default namespace and preserves shape order and transparency" {
  let data = leaf_test_data(
    "<rect x='-2' y='2' width='7' height='6' fill='#FF0000'></rect>\n<circle cx='5' cy='5' r='2' fill='#0010FF'/>",
  )
  let shape = parse_leaf_svg(data).unwrap()
  assert_eq(shape.shapes.length(), 2)
  let tile = leaf_svg_pixels(shape, 48, 48)
  let alpha = tile.alpha.unwrap()
  let clip_left = 20 * 48
  let overlap = 20 * 48 + 17
  assert_eq(alpha[0], 0)
  assert_eq(alpha[clip_left], 255)
  assert_eq(alpha[overlap], 255)
  assert_eq(tile.samples[clip_left * 3], 255)
  assert_eq(tile.samples[overlap * 3 + 2], 255)
  let r = leaf_test_draw(data, 0)
  let body = @utf8.decode_lossy(r.bytes)
  assert_eq(r.warnings, [])
  assert_true(body.contains("/Width 48 /Height 48"))
  assert_true(body.contains("/Svg0 Do"))
  assert_true(body.contains("/SMask"))
  assert_eq(r.warnings.length(), 0)
}

///|
test "unsupported direct and IMAGE_SUB never reuse supported cached SVG in either order" {
  let data = leaf_test_data("<circle cx='4' cy='4' r='3' fill='#104080'/>")
  let warning = "image " +
    @core.sha256_hex(data).unsafe_substring(start=0, end=32) +
    " is omitted: only JPEG images are supported"
  for (mode, control) in [(1, 0), (2, 0), (4, 7), (5, 8)] {
    let r = leaf_test_draw(data, mode)
    let plain = leaf_test_draw(data, control)
    assert_eq(r.bytes, plain.bytes)
    assert_eq(r.warnings, [warning])
  }
  for mode in [3, 6] {
    let r = leaf_test_draw(data, mode)
    assert_false(@utf8.decode_lossy(r.bytes).contains("/Svg"))
    assert_eq(r.warnings, [warning])
  }
}

///|
test "unsupported SVG elements attributes and viewports retain the old omitted-image result" {
  let good = "<rect width='8' height='8' fill='#AABBCC'/>"
  for
    data in [
      leaf_test_data(""),
      leaf_test_data("<ellipse rx='3' ry='2' fill='#AABBCC'/>"),
      leaf_test_data("<g>" + good + "</g>"),
      leaf_test_data("<rect width='8' height='8' fill='red'/>"),
      leaf_test_data("<rect width='8' height='8' rx='1' fill='#AABBCC'/>"),
      leaf_test_data(
        "<rect xmlns='urn:neutral' width='8' height='8' fill='#AABBCC'/>",
      ),
      leaf_test_data(good, viewport="width='12' height='8' viewBox='0 0 8 8'"),
      leaf_test_data(good, viewport="width='12px' height='12'"),
      leaf_test_data(good, viewport="width='129' height='128'"),
      leaf_test_data(good, viewport="width='12' height='12' viewBox='0 0 12 0'"),
      @utf8.encode(
        "<svg xmlns='urn:example' width='12' height='12'>" + good + "</svg>",
      ),
    ] {
    assert_true(parse_leaf_svg(data) is None)
    let r = leaf_test_draw(data, 0)
    assert_false(@utf8.decode_lossy(r.bytes).contains("/Svg"))
    assert_eq(r.warnings.length(), 1)
    assert_true(
      r.warnings[0].has_suffix("is omitted: only JPEG images are supported"),
    )
  }
}

///|
test "SVG resource aggregate gates charge before raster and terminal misses cannot block a later low-cost candidate" {
  let resources = PdfResources::new(PdfWriter::new())
  let photo = parse_leaf_svg(
    leaf_test_data(
      "<rect width='100' height='100' fill='#AABBCC'/>",
      viewport="width='128' height='128'",
    ),
  ).unwrap()
  // Check the exact budget boundary cheaply using the existing accounting
  // and one tiny actual raster, without allocating rejected probe surfaces.
  resources.leaf_svg_sources["large"] = LeafParsed(photo)
  resources.leaf_svg_pixels = 1048576 - 4
  resources.leaf_svg_work = 8388608 - 80
  assert_true(
    resources.leaf_svg_image_of("large", Some((96.0, 96.0)), true) is None,
  )
  assert_true(resources.leaf_svg_sources.get("large") is Some(LeafRejected))
  resources.leaf_svg_pixels = 0
  assert_true(
    resources.leaf_svg_image_of("large", Some((96.0, 96.0)), true) is None,
  )
  resources.leaf_svg_sources["same-cost"] = LeafParsed(photo)
  assert_true(
    resources.leaf_svg_image_of("same-cost", Some((96.0, 96.0)), false) is None,
  )
  assert_true(resources.leaf_svg_sources.get("same-cost") is Some(LeafRejected))
  let small = parse_leaf_svg(
    leaf_test_data(
      "<rect width='1' height='1' fill='#AABBCC'/>",
      viewport="width='1' height='1'",
    ),
  ).unwrap()
  resources.leaf_svg_sources["small"] = LeafParsed(small)
  assert_true(
    resources.leaf_svg_image_of("small", Some((1.0, 1.0)), false) is Some(_),
  )
  assert_eq(resources.leaf_svg_work, 8388592)
  assert_eq(resources.leaf_svg_pixels, 16)
  assert_eq(resources.leaf_svg_images.length(), 1)
}

///|
test "distinct candidate limit leaves the seventeenth SVG out without changing old RGB PNG output" {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  for i in 0..<17 {
    let data = leaf_test_data(
      "<rect width='1' height='1' x='0." + i.to_string() + "' fill='#ABCDEF'/>",
      viewport="width='1' height='1'",
    )
    let id = object.add_image(writer.add_part("img", data))
    object.image(id, 4.0F, 4.0F, 4.0F, 4.0F)
  }
  let png = object.add_image(writer.add_part("img", tile_test_png()))
  object.image(png, 20.0F, 20.0F, 8.0F, 8.0F)
  let r = write_bytes(conic_test_bytes(object, writer~), PdfOptions::new())
  let body = @utf8.decode_lossy(r.bytes)
  assert_true(body.contains("/Svg15 Do"))
  assert_false(body.contains("/Svg16"))
  assert_true(body.contains("/Im0 Do"))
  assert_eq(r.warnings.length(), 1)
  assert_true(
    r.warnings[0].has_suffix("is omitted: only JPEG images are supported"),
  )
}

///|
test "regular SVG data represented by a compressed BDF part remains in legacy fallback" {
  let spaces = StringBuilder()
  for _ in 0..<512 {
    spaces.write_char(' ')
  }
  let data = leaf_test_data(
    "<rect width='4' height='4' fill='#AACCEE'/>" + spaces.to_string(),
  )
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let hash = writer.add_part("img", data)
  let id = object.add_image(hash)
  object.image(id, 4.0F, 4.0F, 12.0F, 12.0F)
  let bdf = conic_test_bytes(object, writer~)
  let doc = @core.open_single(bdf)
  assert_true(
    doc.manifest.parts
    .iter()
    .any(p => p.hash == hash && p.encoding == "deflate-raw"),
  )
  assert_true(parse_leaf_svg(data) is Some(_))
  let p = write_bytes(bdf, PdfOptions::new())
  assert_false(@utf8.decode_lossy(p.bytes).contains("/Svg0"))
  assert_eq(p.warnings, [
    "image " + hash + " is omitted: only JPEG images are supported",
  ])
}

///|
test "leaf SVG rejects use image style external URLs entities DOCTYPE and non-UTF-8 declarations" {
  for
    data in [
      leaf_test_data("<use id='a' href='#a'/>"),
      leaf_test_data(
        "<image href='https://example.com/x.png' width='4' height='4'/>",
      ),
      leaf_test_data(
        "<style>rect{fill:#ff0000}</style><rect width='4' height='4' fill='#00ff00'/>",
      ),
      @utf8.encode(
        "<!DOCTYPE svg><svg xmlns='http://www.w3.org/2000/svg' width='12' height='12'><rect width='4' height='4' fill='#00ff00'/></svg>",
      ),
      leaf_test_data(
        "<!-- comment --><rect width='4' height='4' fill='#00ff00'/>",
      ),
      @utf8.encode(
        "<?xml version='1.0' encoding='ISO-8859-1'?><svg xmlns='http://www.w3.org/2000/svg' width='12' height='12'><rect width='4' height='4' fill='#00ff00'/></svg>",
      ),
      leaf_test_data("<rect id='a&amp;b' width='4' height='4' fill='#00ff00'/>"),
    ] {
    assert_true(parse_leaf_svg(data) is None)
    let r = leaf_test_draw(data, 0)
    assert_false(@utf8.decode_lossy(r.bytes).contains("/Svg"))
    assert_eq(r.warnings.length(), 1)
    assert_true(
      r.warnings[0].has_suffix("is omitted: only JPEG images are supported"),
    )
  }
}
