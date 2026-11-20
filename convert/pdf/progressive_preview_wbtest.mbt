///|
test "PDF outline and repeated page requests leave later content untouched" {
  let input = pdf_test_pdf([
    b"<</Type /Catalog /Pages 2 0 R>>",
    b"<</Type /Pages /Count 2 /Kids [3 0 R 5 0 R] /MediaBox [0 0 200 200]>>",
    b"<</Type /Page /Parent 2 0 R /Contents 4 0 R>>",
    pdf_test_stream("", b"1 0 0 rg 0 0 100 100 re f"),
    b"<</Type /Page /Parent 2 0 R /Contents 6 0 R>>",
    pdf_test_stream("", b"0 0 1 rg 0 0 100 100 re f"),
  ])
  let session = open_session(input)
  let outline = @core.open_single(session.outline()).manifest.views[0]
  assert_eq(outline.pages.length(), 2)
  assert_true(outline.pages.iter().all(page => page.layers.is_empty()))
  assert_true(session.parts.is_empty())
  let first = session.page(0)
  assert_eq(session.parts.length(), 1)
  assert_false(session.parts.contains(1))
  assert_eq(session.page(0), first)
  assert_eq(session.parts.length(), 1)
  assert_eq(session.finish().bdf, convert(input).bdf)
  assert_true(session.parts.is_empty())
}
