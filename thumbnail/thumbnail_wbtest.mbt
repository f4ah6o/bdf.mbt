///|
fn sample_view(
  kind : String,
  width : Double,
  height : Double,
) -> @core.View raise {
  let writer = @core.DocumentWriter::new()
  writer.add_view({
    "id": "main",
    "kind": Json::string(kind),
    "pages": [
      { "w": Json::number(width), "h": Json::number(height), "layers": [] },
    ],
  })
  @core.open_single(writer.write_single()).manifest.views[0]
}

///|
test "auto crops a portrait PDF and fits a landscape slide at four sizes" {
  let portrait = sample_view("fixed", 240.0, 320.0)
  let slide = sample_view("fixed", 320.0, 240.0)
  for size in [96, 160, 256, 480] {
    let crop = plan(portrait, "pdf", size~)
    assert_eq((crop.mode, crop.width, crop.height), ("crop", 240.0, 240.0))
    assert_eq((crop.pixel_width, crop.pixel_height), (size, size))
    let fit = plan(slide, "pptx", size~)
    assert_eq((fit.mode, fit.width, fit.height), ("fit", 320.0, 240.0))
    assert_eq((fit.pixel_width, fit.pixel_height), (size, size * 3 / 4))
  }
  let forced = plan(slide, "pptx", size=96, mode="crop")
  assert_eq((forced.width, forced.height), (240.0, 240.0))
}

///|
test "fit on a long scroll view limits the thumbnail to three widths" {
  let view = sample_view("scroll", 100.0, 800.0)
  let fit = plan(view, "markdown", size=96, mode="fit")
  assert_eq((fit.width, fit.height), (100.0, 300.0))
  assert_eq((fit.pixel_width, fit.pixel_height), (32, 96))
}

///|
test "host raster gets the top-left region and the PNG uses the requested dimensions" {
  let view = sample_view("fixed", 4.0, 8.0)
  let region = plan(view, "pdf", size=2)
  let png = make_png(region, actual => {
    assert_eq((actual.width, actual.height), (4.0, 4.0))
    assert_eq((actual.pixel_width, actual.pixel_height), (2, 2))
    Bytes::make(16, b'\xff')
  })
  assert_eq(png[:8].to_owned(), b"\x89PNG\r\n\x1a\n")
  assert_eq(png[16:24].to_owned(), b"\x00\x00\x00\x02\x00\x00\x00\x02")
}
