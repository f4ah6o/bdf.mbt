///|
fn docx_paragraph_fallback_test_convert(
  direct : String,
  style? : String,
  cell~ : Bool = false,
) -> DocxResult raise {
  let extra : Array[(String, Bytes)] = []
  let selector = match style {
    None => ""
    Some(property) => {
      let styles = "<w:styles xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">" +
        "<w:style w:type=\"paragraph\" w:styleId=\"Wrap\"><w:pPr>\{property}</w:pPr></w:style></w:styles>"
      let rels =
        #|<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        #|<Relationship Id="s" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
        #|</Relationships>
      extra.push(("word/styles.xml", @utf8.encode(styles)))
      extra.push(("word/_rels/document.xml.rels", @utf8.encode(rels)))
      "<w:pStyle w:val=\"Wrap\"/>"
    }
  }
  let paragraph = "<w:p><w:pPr>\{selector}\{direct}</w:pPr>" +
    "<w:r><w:t>one two three four five</w:t></w:r></w:p>"
  let block = if cell {
    "<w:tbl><w:tblGrid><w:gridCol w:w=\"1000\"/></w:tblGrid>" +
    "<w:tr><w:tc>\{paragraph}</w:tc></w:tr></w:tbl>"
  } else {
    paragraph
  }
  convert(docx_test_docx(block, DOCX_TEST_SECTION, extra))
}

///|
fn docx_paragraph_fallback_test_error(
  direct : String,
  style? : String,
  cell~ : Bool = false,
) -> String raise {
  try {
    ignore(docx_paragraph_fallback_test_convert(direct, style?, cell~))
    ""
  } catch {
    DocxInvalid(message) => message
    error => raise error
  }
}

///|
test "DOCX wordWrap and textAlignment keep the default layout" {
  let baseline = docx_paragraph_fallback_test_convert("").bdf
  assert_eq(docx_paragraph_fallback_test_convert("<w:wordWrap/>").bdf, baseline)
  for value in ["0", "1", "false", "true", "off", "on"] {
    let direct = "<w:wordWrap w:val=\"\{value}\"/>"
    assert_eq(docx_paragraph_fallback_test_convert(direct).bdf, baseline)
  }
  for value in ["bottom", "center", "top", "baseline", "auto"] {
    let direct = "<w:textAlignment w:val=\"\{value}\"/>"
    assert_eq(docx_paragraph_fallback_test_convert(direct).bdf, baseline)
  }
}

///|
test "DOCX paragraph layout fallback rejects malformed and foreign properties" {
  for (name, value) in [("wordWrap", "0"), ("textAlignment", "center")] {
    for
      direct in [
        "<w:\{name} w:val=\"invalid\"/>",
        "<w:\{name} w:val=\" \{value} \"/>",
        "<w:\{name} r:val=\"\{value}\"/>",
        "<a:\{name} a:val=\"\{value}\"/>",
        "<w:\{name} w:val=\"\{value}\" r:id=\"other\"/>",
        "<w:\{name} w:val=\"\{value}\"><w:unknown/></w:\{name}>",
        "<w:\{name} w:val=\"\{value}\">unexpected</w:\{name}>",
      ] {
      assert_eq(
        docx_paragraph_fallback_test_error(direct),
        "unsupported DOCX content: " + name,
        msg=direct,
      )
    }
  }
  assert_eq(
    docx_paragraph_fallback_test_error("<w:textAlignment/>"),
    "unsupported DOCX content: textAlignment",
  )
  assert_eq(
    docx_paragraph_fallback_test_error("<w:wordWrap/><w:unknown/>"),
    "unsupported DOCX content: unknown",
  )
}

///|
test "DOCX paragraph layout fallback validates each paragraph style layer" {
  let properties = "<w:wordWrap w:val=\"off\"/><w:textAlignment w:val=\"center\"/>"
  let baseline = docx_paragraph_fallback_test_convert("", style="").bdf
  assert_eq(
    docx_paragraph_fallback_test_convert("", style=properties).bdf,
    baseline,
  )
  assert_eq(
    docx_paragraph_fallback_test_error(
      properties,
      style="<w:wordWrap w:val=\"invalid\"/>",
    ),
    "unsupported DOCX content: wordWrap",
  )
}

///|
test "DOCX cell paragraphs validate layout fallback properties" {
  let properties = "<w:wordWrap w:val=\"0\"/><w:textAlignment w:val=\"center\"/>"
  let baseline = docx_paragraph_fallback_test_convert("", cell=true).bdf
  assert_eq(
    docx_paragraph_fallback_test_convert(properties, cell=true).bdf,
    baseline,
  )
  assert_eq(
    docx_paragraph_fallback_test_error("<w:textAlignment/>", cell=true),
    "unsupported DOCX content: textAlignment",
  )
}
