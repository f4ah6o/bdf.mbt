///|
test "explicit page intervals measure every paragraph before accepting" {
  let extra = [
    (
      "[Content_Types].xml", b"<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/></Types>",
    ),
    (
      "_rels/.rels", b"<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"r\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/></Relationships>",
    ),
  ]
  let para = "<w:p><w:r><w:t>Text</w:t></w:r></w:p>"
  let boundary = "<w:p><w:pPr><w:pageBreakBefore/></w:pPr><w:r><w:t>Next</w:t></w:r></w:p>"
  let data = docx_test_docx(
    para + para + boundary + para,
    DOCX_TEST_SECTION,
    extra,
  )
  guard open_docx_preview(data) is Some(session) else {
    fail("expected explicit pages")
  }
  assert_eq(session.pages(), 2)
  assert_eq(session.finish_both().bdf, convert(data).bdf)
  assert_eq(session.finish().bdf, convert(data, views="pages").bdf)
  for spec in ["2", "2-", "2,2,9", "2,1,2", " , "] {
    guard open_docx_preview(data, pages=spec) is Some(selected) else {
      fail("expected an in-range page for " + spec)
    }
    let batch = convert(data, views="pages", pages=spec)
    assert_eq(selected.pages(), batch.pages)
    if batch.pages == 1 {
      assert_eq(selected.page(0), session.page(1))
    } else {
      assert_eq(selected.page(0), session.page(0))
      assert_eq(selected.page(1), session.page(1))
    }
    assert_eq(selected.finish().bdf, batch.bdf)
    assert_eq(selected.finish_both().bdf, convert(data, pages=spec).bdf)
  }
  assert_true(open_docx_preview(data, pages="9-") is None)
  for
    blocks in [
      para + boundary + docx_test_repeat(para, 100),
      para +
      boundary +
      "<w:p><w:r><w:t>" +
      docx_test_repeat("wrap ", 200) +
      "</w:t></w:r></w:p>",
      para +
      "<w:p><w:pPr><w:keepNext/></w:pPr><w:r><w:t>K</w:t></w:r></w:p>" +
      boundary,
      para +
      "<w:p><w:pPr><w:widowControl/></w:pPr><w:r><w:t>W</w:t></w:r></w:p>" +
      boundary,
      para + boundary + "<w:p><w:fldSimple w:instr=\"NUMPAGES\"/></w:p>",
      para + boundary + "<w:tbl><w:tr><w:tc>" + para + "</w:tc></w:tr></w:tbl>",
      para + DOCX_TEST_SECTION + boundary,
    ] {
    assert_true(
      open_docx_preview(docx_test_docx(blocks, DOCX_TEST_SECTION, extra))
      is None,
    )
  }
}

///|
test "natural wrapping preserves page objects across keeps, spaces and run sizes" {
  let extra = [
    ("[Content_Types].xml", b"<Types/>"),
    (
      "_rels/.rels", b"<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"r\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/></Relationships>",
    ),
  ]
  let phrase = "<w:r><w:t>English  日本語 phrase </w:t></w:r><w:r><w:rPr><w:sz w:val=\"32\"/></w:rPr><w:t>larger Unicode 🌙 text </w:t></w:r>"
  for keep in ["", "<w:keepNext/>", "<w:widowControl/>", "<w:keepLines/>"] {
    let p = "<w:p><w:pPr>" +
      keep +
      "<w:ind w:left=\"240\" w:firstLine=\"300\"/><w:spacing w:before=\"100\" w:after=\"240\"/></w:pPr>" +
      docx_test_repeat(phrase, 3) +
      "</w:p>"
    let data = docx_test_docx(
      docx_test_repeat(p, 38) +
      "<w:p/>" +
      "<w:p>" +
      docx_test_repeat(phrase, 160) +
      "</w:p>",
      DOCX_TEST_SECTION,
      extra,
    )
    guard open_docx_preview(data) is Some(session) else {
      fail("expected natural pages")
    }
    let batch = convert(data, views="pages")
    assert_eq(session.pages(), batch.pages)
    for i in 0..<session.pages() {
      let preview = { ..batch, bdf: session.page(i), }
      let partial = docx_pages_view(preview, "pages").pages[0]
      let complete = docx_pages_view(batch, "pages").pages[i]
      assert_eq(
        partial.layers.map(l => l.object),
        complete.layers.map(l => l.object),
      )
    }
    assert_eq(session.finish().bdf, batch.bdf)
    assert_eq(session.finish_both().bdf, convert(data).bdf)
    let last = session.pages() - 1
    let spec = session.pages().to_string()
    guard open_docx_preview(data, pages=spec) is Some(selected) else {
      fail("expected the last natural page")
    }
    assert_eq(selected.pages(), 1)
    assert_eq(selected.page(0), session.page(last))
    assert_eq(selected.finish().bdf, convert(data, views="pages", pages=spec).bdf)
    assert_eq(selected.finish_both().bdf, convert(data, pages=spec).bdf)
  }
}
