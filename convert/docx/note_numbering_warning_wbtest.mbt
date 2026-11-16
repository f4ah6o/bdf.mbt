///|
fn docx_note_warning_document(footnote : String, endnote : String) -> Bytes raise {
  let rels = "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" +
    "<Relationship Id=\"f\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/footnotes\" Target=\"footnotes.xml\"/>" +
    "<Relationship Id=\"e\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/endnotes\" Target=\"endnotes.xml\"/>" +
    "<Relationship Id=\"s\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/></Relationships>"
  let styles = "<w:styles xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">" +
    "<w:style w:type=\"paragraph\" w:styleId=\"List\"><w:pPr><w:numPr><w:numId w:val=\"7\"/></w:numPr></w:pPr></w:style>" +
    "<w:style w:type=\"paragraph\" w:styleId=\"Child\"><w:basedOn w:val=\"List\"/></w:style></w:styles>"
  let ns = " xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
  docx_test_docx("<w:p><w:r><w:t>Body</w:t></w:r><w:r><w:footnoteReference w:id=\"1\"/></w:r></w:p>", "", [
    ("word/_rels/document.xml.rels", @utf8.encode(rels)),
    ("word/styles.xml", @utf8.encode(styles)),
    ("word/footnotes.xml", @utf8.encode("<w:footnotes" + ns + "<w:footnote w:id=\"1\">" + footnote + "</w:footnote></w:footnotes>")),
    ("word/endnotes.xml", @utf8.encode("<w:endnotes" + ns + "<w:endnote w:id=\"2\">" + endnote + "</w:endnote></w:endnotes>")),
  ])
}

///|
test "DOCX note list warnings preserve text and reach conversion results" {
  let direct = "<w:p><w:pPr><w:numPr><w:numId w:val=\"1\"/></w:numPr></w:pPr><w:r><w:t>Direct</w:t></w:r></w:p>"
  let inherited = "<w:p><w:pPr><w:pStyle w:val=\"Child\"/></w:pPr><w:r><w:t>Inherited</w:t></w:r></w:p>"
  let data = docx_note_warning_document(direct + direct, inherited)
  let document = docx_document_text(data)
  assert_eq(document.footnotes["1"], ["Direct", "Direct"])
  assert_eq(document.endnotes["2"], ["Inherited"])
  let result = convert(data)
  for warning in ["DOCX footnote list labels are not rendered", "DOCX endnote list labels are not rendered"] {
    assert_eq(result.warnings.iter().filter(x => x == warning).count(), 1)
  }
}

///|
test "DOCX ordinary notes and disabled numbering do not warn" {
  let plain = "<w:p><w:r><w:t>Plain</w:t></w:r></w:p>"
  let disabled = "<w:p><w:pPr><w:pStyle w:val=\"Child\"/><w:numPr><w:numId w:val=\"0\"/></w:numPr></w:pPr><w:r><w:t>Disabled</w:t></w:r></w:p>"
  let result = convert(docx_note_warning_document(plain, disabled))
  assert_false(result.warnings.contains("DOCX footnote list labels are not rendered"))
  assert_false(result.warnings.contains("DOCX endnote list labels are not rendered"))
}

///|
test "DOCX nested note lists warn once without changing extracted text" {
  let direct = "<w:p><w:pPr><w:numPr><w:numId w:val=\"7\"/></w:numPr></w:pPr><w:r><w:t>Nested direct</w:t></w:r></w:p>"
  let inherited = "<w:p><w:pPr><w:pStyle w:val=\"Child\"/></w:pPr><w:r><w:t>Nested inherited</w:t></w:r></w:p>"
  let plain = "<w:p><w:r><w:t>Existing note text</w:t></w:r></w:p>"
  let direct_table = "<w:tbl><w:tr><w:tc>" + direct + direct + "</w:tc></w:tr></w:tbl>"
  let inherited_table = "<w:tbl><w:tr><w:tc>" + inherited + inherited + "</w:tc></w:tr></w:tbl>"
  let data = docx_note_warning_document(plain + direct_table, inherited_table + plain)
  let document = docx_document_text(data)
  // Nested text remains unsupported: this is a diagnostic, not a new renderer.
  assert_eq(document.footnotes["1"], ["Existing note text"])
  assert_eq(document.endnotes["2"], ["Existing note text"])
  let result = convert(data)
  for warning in ["DOCX footnote list labels are not rendered", "DOCX endnote list labels are not rendered"] {
    assert_eq(result.warnings.iter().filter(x => x == warning).count(), 1)
  }
}

///|
test "DOCX nested ordinary and disabled note lists do not warn" {
  let plain = "<w:p><w:r><w:t>Plain</w:t></w:r></w:p>"
  let disabled = "<w:p><w:pPr><w:pStyle w:val=\"Child\"/><w:numPr><w:numId w:val=\"0\"/></w:numPr></w:pPr><w:r><w:t>Disabled</w:t></w:r></w:p>"
  let nested = "<w:tbl><w:tr><w:tc>" + plain + disabled + "</w:tc></w:tr></w:tbl>"
  let result = convert(docx_note_warning_document(nested, nested))
  assert_false(result.warnings.contains("DOCX footnote list labels are not rendered"))
  assert_false(result.warnings.contains("DOCX endnote list labels are not rendered"))
}
