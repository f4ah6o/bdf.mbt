///|
test "pdfme places fields from the top left on portrait and landscape A4" {
  let fields =
    #|[[{"name":"check","type":"checkbox","position":{"x":110,"y":65},"width":6,"height":8},{"name":"label","type":"text","position":{"x":20,"y":65},"width":60,"height":8,"fontSize":12}],[]]
  for (width, height) in [(210, 297), (297, 210)] {
    let page_size = "{\"width\":\{width},\"height\":\{height}}"
    let blank = fill(
      @utf8.encode("{\"basePdf\":\{page_size},\"schemas\":[[],[]]}"),
      @utf8.encode("{}"),
    )
    let pdf = @pdf_export.write_bytes(blank.bdf, @pdf_export.PdfOptions::new())
    assert_eq(pdf.warnings, [])
    let encoded = @base64.encode(pdf.bytes[:])
    for (base, layers) in [
      (page_size, 1),
      ("\"data:application/pdf;base64,\{encoded}\"", 2),
    ] {
      for checked in [true, false] {
        let result = fill(
          @utf8.encode("{\"basePdf\":\{base},\"schemas\":\{fields}}"),
          @utf8.encode("{\"check\":\{checked},\"label\":\"Sample\"}"),
          strict=true,
        )
        assert_eq(result.warnings, [])
        let document = @core.open_single(result.bdf)
        let pages = document.manifest.views[0].pages
        assert_eq(pages.length(), 2)
        for page in pages {
          assert_true((page.width - width.to_double() * 72.0 / 25.4).abs() < 0.001)
          assert_true((page.height - height.to_double() * 72.0 / 25.4).abs() < 0.001)
          assert_eq(page.layers.length(), layers)
        }
        let commands = @render.decode_commands(
          document.part(pages[0].layers[layers - 1].object),
        )
        let rects = commands.filter(fn(command) {
          command is @render.StrokeRect(_, _, _, _)
        })
        guard rects is [@render.StrokeRect(x, y, w, h)] else {
          fail("expected one checkbox border")
        }
        for (actual, mm) in [(x, 110.0), (y, 65.0), (w, 6.0), (h, 8.0)] {
          assert_true((actual - mm * 72.0 / 25.4).abs() < 0.001)
        }
        assert_eq(
          commands.filter(fn(command) { command is @render.StrokePath(_) }).length(),
          if checked { 2 } else { 0 },
        )
        assert_true(commands.any(fn(command) {
          match command {
            @render.FillText("Sample", x, y, _) =>
              (x - 20.0 * 72.0 / 25.4).abs() < 0.001 &&
              (y - (65.0 * 72.0 / 25.4 + 12.0)).abs() < 0.001
            _ => false
          }
        }))
        let untouched = @render.decode_commands(
          document.part(pages[1].layers[layers - 1].object),
        )
        assert_false(untouched.any(fn(command) {
          command is @render.StrokeRect(_, _, _, _) ||
          command is @render.FillText(_, _, _, _)
        }))
      }
    }
  }
}
