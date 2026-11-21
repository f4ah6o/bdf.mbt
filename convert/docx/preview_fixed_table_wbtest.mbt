///|
fn docx_fixed_table_preview_fixture(body : String) -> Bytes raise {
  docx_test_docx(
    body,
    "<w:sectPr><w:pgSz w:w=\"8640\" w:h=\"8640\"/><w:pgMar w:top=\"720\" w:right=\"720\" w:bottom=\"720\" w:left=\"720\"/></w:sectPr>",
    [
      (
        "[Content_Types].xml", b"<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/></Types>",
      ),
      (
        "_rels/.rels", b"<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"r\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/></Relationships>",
      ),
    ],
  )
}

///|
const DOCX_FIXED_TABLE_HEAD : String = "<w:p><w:r><w:t>FirstPageInk</w:t></w:r></w:p>"

///|
const DOCX_FIXED_TABLE_BREAK : String = "<w:p><w:pPr><w:pageBreakBefore/></w:pPr><w:r><w:t>SecondPageLead</w:t></w:r></w:p>"

///|
const DOCX_FIXED_TABLE_XML : String = "<w:tbl><w:tblPr><w:tblW w:w=\"1800\" w:type=\"dxa\"/><w:tblLayout w:type=\"fixed\"/></w:tblPr><w:tblGrid><w:gridCol w:w=\"1800\"/></w:tblGrid><w:tr><w:trPr><w:cantSplit/><w:trHeight w:val=\"360\" w:hRule=\"exact\"/></w:trPr><w:tc><w:tcPr><w:tcW w:w=\"1800\" w:type=\"dxa\"/></w:tcPr><w:p><w:r><w:t>FixedCellInk</w:t></w:r></w:p></w:tc></w:tr></w:tbl>"

///|
test "worker-only both admits a later fixed table with canonical finish" {
  let tail = "<w:p><w:r><w:t>AfterTable</w:t></w:r></w:p>"
  let data = docx_fixed_table_preview_fixture(
    DOCX_FIXED_TABLE_HEAD + DOCX_FIXED_TABLE_BREAK + DOCX_FIXED_TABLE_XML + tail,
  )
  assert_true(open_docx_preview(data) is None)
  assert_true(open_docx_preview(data, pages="2") is None)
  guard open_docx_default_both_preview(data) is Some(session) else {
    fail("expected a bounded later table")
  }
  assert_eq(session.pages(), 2)
  let complete = convert(data)
  let early = session.finish_both()
  assert_eq(early.bdf, complete.bdf)
  assert_eq(early.warnings, complete.warnings)
  let second = session.page(1)
  let first = session.page(0)
  assert_eq(second, session.page(1))
  assert_eq(session.finish_both().bdf, early.bdf)
  let full_pages = docx_pages_view(complete, "pages").pages
  for i, part in [first, second] {
    let sliced = docx_pages_view({ ..complete, bdf: part, }, "pages").pages
    assert_eq(sliced.length(), 1)
    assert_eq(
      sliced[0].layers.map(layer => layer.object),
      full_pages[i].layers.map(layer => layer.object),
    )
  }
}

///|
test "uncertain or overflowing table keeps legacy route" {
  let head = DOCX_FIXED_TABLE_HEAD + DOCX_FIXED_TABLE_BREAK
  let table = DOCX_FIXED_TABLE_XML
  for
    changed in [
      table.replace(old="360", new="7200"),
      table.replace(old="360", new="180"),
      table.replace(old="exact", new="atLeast"),
      table.replace(old="<w:cantSplit/>", new="<w:cantSplit w:val=\"false\"/>"),
      table.replace(old="<w:cantSplit/>", new=""),
      table.replace(
        old="w:tblLayout w:type=\"fixed\"",
        new="w:tblLayout w:type=\"autofit\"",
      ),
      table.replace(
        old="<w:gridCol w:w=\"1800\"/>",
        new="<w:gridCol w:w=\"1700\"/>",
      ),
      table.replace(old="</w:tcPr>", new="<w:gridSpan w:val=\"2\"/></w:tcPr>"),
      table.replace(
        old="</w:tbl>",
        new="<w:tr><w:tc>" + DOCX_FIXED_TABLE_HEAD + "</w:tc></w:tr></w:tbl>",
      ),
      table.replace(old="FixedCellInk", new=docx_test_repeat("long cell ", 20)),
      table + table,
      table + docx_test_repeat(DOCX_FIXED_TABLE_HEAD, 80),
    ] {
    let fixture = docx_fixed_table_preview_fixture(head + changed)
    assert_true(open_docx_default_both_preview(fixture) is None)
  }
  assert_true(
    open_docx_default_both_preview(
      docx_fixed_table_preview_fixture(
        DOCX_FIXED_TABLE_HEAD + table + DOCX_FIXED_TABLE_BREAK,
      ),
    )
    is None,
  )
}
