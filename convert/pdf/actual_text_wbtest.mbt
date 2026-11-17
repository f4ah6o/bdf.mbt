///|
fn actual_test_graphics(content : Bytes) -> PdfGraphics raise {
  let graphics = PdfGraphics::new(200, 200, (1, 0, 0, -1, 0, 200))
  graphics.run(content)
  graphics
}

///|
fn actual_test_marks(graphics : PdfGraphics) -> Array[String] raise {
  let marks : Array[String] = []
  for
    op in @render.compile_object(@core.decode_object(graphics.object.encode())) {
    match op {
      Mark(4, text) => marks.push(text)
      _ => ()
    }
  }
  marks
}

///|
fn actual_test_draws(
  graphics : PdfGraphics,
) -> Array[(String, Double, Double, Double)] raise {
  let draws : Array[(String, Double, Double, Double)] = []
  for
    op in @render.compile_object(@core.decode_object(graphics.object.encode())) {
    match op {
      FillText(t, x, y, w) => draws.push((t, x, y, w))
      _ => ()
    }
  }
  draws
}

///|
test "PDF ActualText replacement consumes once across runs without changing glyphs" {
  let marked = actual_test_graphics(
    b"BT /F1 12 Tf /Span << /ActualText (replacement) >> BDC (a) Tj 2 Tc (b) Tj EMC (c) Tj ET",
  )
  let plain = actual_test_graphics(b"BT /F1 12 Tf (a) Tj 2 Tc (b) Tj (c) Tj ET")
  assert_eq(actual_test_marks(marked), ["replacement", "c"])
  assert_eq(actual_test_draws(marked), actual_test_draws(plain))
}

///|
test "PDF ActualText nested frames restore shared consumption and empty override" {
  let graphics = actual_test_graphics(
    b"BT /F1 12 Tf /Span << /ActualText (outer) >> BDC /Span BMC (a) Tj EMC /Span << /ActualText () >> BDC (b) Tj EMC (c) Tj EMC (d) Tj ET",
  )
  assert_eq(actual_test_marks(graphics), ["outer", "d"])
  let before = actual_test_graphics(
    b"BT /F1 12 Tf /Span << /ActualText (outer) >> BDC /Span << /ActualText (inner) >> BDC (a) Tj EMC (b) Tj EMC ET",
  )
  assert_eq(actual_test_marks(before), ["innerouter"])
  let empty = actual_test_graphics(
    b"BT /Span << /ActualText () >> BDC (abc) Tj EMC ET",
  )
  assert_eq(actual_test_marks(empty), [""])
}

///|
test "PDF ActualText inline strings unescape once and decode PDF text encodings" {
  let graphics = actual_test_graphics(
    b"BT /Span << /ActualText (a\\\\b) >> BDC (x) Tj EMC /Span << /ActualText <FEFF00660301> >> BDC (y) Tj EMC /Span << /ActualText <8093A0> >> BDC (z) Tj EMC ET",
  )
  assert_eq(actual_test_marks(graphics), ["a\\b", "f\u{0301}", "•ﬁ€"])
}

///|
test "PDF ActualText named properties decode once and nested hidden frames do not reveal text" {
  let file = pdf_open_file(pdf_type3_test_document())
  let resources = PdfDict([
    (
      b"Properties",
      PdfDict([
        (b"Replacement", PdfDict([(b"ActualText", PdfString(b"a\\b"))])),
        (b"Hidden", PdfDict([(b"OC", PdfRef(99L, 0L))])),
      ]),
    ),
  ])
  let graphics = PdfGraphics::new(
    200,
    200,
    (1, 0, 0, -1, 0, 200),
    file=Some(file),
    resources=Some(resources),
    optional_content=Map([(99L, false)]),
  )
  graphics.run(
    b"BT /Span /Replacement BDC /OC /Hidden BDC /Span BMC EMC (hidden) Tj EMC (x) Tj EMC ET",
  )
  assert_eq(actual_test_marks(graphics), ["a\\b"])
  assert_eq(actual_test_draws(graphics).map(x => x.0), ["x"])
  assert_eq(graphics.hidden, 0)
  assert_eq(graphics.marked_content.length(), 0)
}

///|
test "PDF ActualText vertical child glyphs remain identical" {
  let marked = PdfGraphics::new(200, 200, (1, 0, 0, -1, 0, 200))
  let plain = PdfGraphics::new(200, 200, (1, 0, 0, -1, 0, 200))
  let font = pdf_default_simple_font()
  for graphics in [marked, plain] {
    graphics.state.font = Some(font)
    graphics.execute(b"BT", [])
    graphics.execute(b"Tf", [Name(b"F1"), Integer(12L)])
  }
  marked.begin_marked_content(
    Some(Dictionary([(b"ActualText", Literal(b"vertical"))])),
  )
  marked.show_vertical(font, b"ab")
  plain.show_vertical(font, b"ab")
  marked.finish_text()
  plain.finish_text()
  assert_eq(marked.children, plain.children)
  assert_eq(actual_test_marks(marked), ["vertical"])
}

///|
test "PDF ActualText does not override Type3 or inherit into Form per fixed upstream" {
  let file = pdf_open_file(pdf_type3_test_document())
  let resources = PdfDict([(b"Font", PdfDict([(b"F1", PdfRef(4L, 0L))]))])
  let render = fn(content : Bytes) -> PdfGraphics raise {
    let g = PdfGraphics::new(
      200,
      200,
      (1, 0, 0, -1, 0, 200),
      file=Some(file),
      resources=Some(resources),
    )
    g.run(content)
    g
  }
  let plain = render(b"BT /F1 20 Tf (A) Tj ET")
  let marked = render(
    b"BT /F1 20 Tf /Span << /ActualText (replacement) >> BDC (A) Tj EMC ET",
  )
  assert_eq(marked.object.encode(), plain.object.encode())
  let g = PdfGraphics::new(200, 200, (1, 0, 0, -1, 0, 200), file=Some(file))
  g.begin_marked_content(Some(Dictionary([(b"ActualText", Literal(b"outer"))])))
  g.draw_form_xobject(file, PdfDict([]), b"BT (child) Tj ET")
  assert_false(g.actual_text.unwrap().used)
  g.run_ops(b"BT (parent) Tj ET EMC")
  g.finish_text()
  assert_eq(actual_test_marks(g), ["outer"])
  assert_eq(actual_test_draws(g).map(x => x.0), ["child", "parent"])
}

///|
test "PDF ActualText Form context restores after unclosed child and errors" {
  let file = pdf_open_file(pdf_type3_test_document())
  let g = PdfGraphics::new(200, 200, (1, 0, 0, -1, 0, 200), file=Some(file))
  g.begin_marked_content(Some(Dictionary([(b"ActualText", Literal(b"outer"))])))
  let outer = g.actual_text.unwrap()
  // Direct invocation also restores the caller visibility depth.
  g.hidden = 1
  g.draw_form_xobject(file, PdfDict([]), b"/Span << /ActualText (child) >> BDC")
  assert_eq(g.marked_content.length(), 1)
  assert_eq(g.actual_text.unwrap().text, "outer")
  assert_false(outer.used)
  // An unsupported operator fails after entering the isolated child context.
  let mut failed = false
  g.draw_form_xobject(file, PdfDict([]), b"/Span BMC unsupportedActualTextTest") catch {
    InvalidStream(_) => failed = true
    error => raise error
  }
  assert_true(failed)
  assert_eq(g.marked_content.length(), 1)
  assert_eq(g.hidden, 1)
  assert_eq(g.form_depth, 0)
  assert_false(outer.used)
  g.form_depth = 16
  g.draw_form_xobject(file, PdfDict([]), b"") catch {
    InvalidStream(_) => ()
    error => raise error
  }
  assert_eq(g.actual_text.unwrap().text, "outer")
  assert_eq(g.marked_content.length(), 1)
}

///|
test "PDF ActualText Type3 leaves outer replacement unconsumed" {
  let file = pdf_open_file(pdf_type3_test_document())
  let resources = PdfDict([(b"Font", PdfDict([(b"F1", PdfRef(4L, 0L))]))])
  let g = PdfGraphics::new(
    200,
    200,
    (1, 0, 0, -1, 0, 200),
    file=Some(file),
    resources=Some(resources),
  )
  g.begin_marked_content(Some(Dictionary([(b"ActualText", Literal(b"outer"))])))
  g.run_ops(b"BT /F1 20 Tf (A) Tj ET")
  assert_false(g.actual_text.unwrap().used)
  assert_eq(g.marked_content.length(), 1)
}
