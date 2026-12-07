///|
fn docx_paragraph_fallback_test_convert(
  direct : String,
  style? : String,
  ppr_uri? : String,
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
  let declaration = match ppr_uri {
    Some(uri) => " xmlns:w=\"\{uri}\""
    None => ""
  }
  let paragraph = "<w:p><w:pPr\{declaration}>\{selector}\{direct}</w:pPr>" +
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
  ppr_uri? : String,
  cell~ : Bool = false,
) -> String raise {
  try {
    ignore(
      docx_paragraph_fallback_test_convert(direct, style?, ppr_uri?, cell~),
    )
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
    docx_paragraph_fallback_test_convert(properties, style=properties).bdf,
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
test "DOCX Strict wordWrap uses Strict boolean values" {
  let strict = "http://purl.oclc.org/ooxml/wordprocessingml/main"
  let baseline = docx_paragraph_fallback_test_convert("", ppr_uri=strict).bdf
  assert_eq(
    docx_paragraph_fallback_test_convert("<w:wordWrap/>", ppr_uri=strict).bdf,
    baseline,
  )
  for value in ["0", "1", "false", "true"] {
    let properties = "<w:wordWrap w:val=\"\{value}\"/><w:textAlignment w:val=\"center\"/>"
    assert_eq(
      docx_paragraph_fallback_test_convert(properties, ppr_uri=strict).bdf,
      baseline,
    )
  }
  for value in ["on", "off"] {
    assert_eq(
      docx_paragraph_fallback_test_error(
        "<w:wordWrap w:val=\"\{value}\"/>",
        ppr_uri=strict,
      ),
      "unsupported DOCX content: wordWrap",
    )
  }
}

///|
test "DOCX layout fallback leaves share their paragraph property namespace" {
  let transitional = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
  let strict = "http://purl.oclc.org/ooxml/wordprocessingml/main"
  let baseline = docx_paragraph_fallback_test_convert("").bdf
  for (name, value) in [("wordWrap", "0"), ("textAlignment", "center")] {
    let leaf = "<x:\{name} xmlns:x=\"\{transitional}\" x:val=\"\{value}\"/>"
    assert_eq(docx_paragraph_fallback_test_convert(leaf).bdf, baseline)
    assert_eq(
      docx_paragraph_fallback_test_error(leaf, ppr_uri="urn:foreign"),
      "unsupported DOCX content: " + name,
    )
    assert_eq(
      docx_paragraph_fallback_test_error(
        "<x:\{name} xmlns:x=\"\{strict}\" x:val=\"\{value}\"/>",
      ),
      "unsupported DOCX content: " + name,
    )
  }
}

///|
test "DOCX layout fallback accepts explicit empty tags and rejects text and CDATA" {
  let baseline = docx_paragraph_fallback_test_convert("").bdf
  for (name, value) in [("wordWrap", "0"), ("textAlignment", "center")] {
    let start = "<w:\{name} w:val=\"\{value}\">"
    let end = "</w:\{name}>"
    assert_eq(docx_paragraph_fallback_test_convert(start + end).bdf, baseline)
    for content in [" ", "<![CDATA[\t]]>", "<![CDATA[]]>"] {
      assert_eq(
        docx_paragraph_fallback_test_error(start + content + end),
        "unsupported DOCX content: " + name,
        msg=content,
      )
    }
  }
}

///|
test "DOCX layout fallback rejects duplicate leaves in one paragraph property element" {
  for
    (name, first, second) in [
      ("wordWrap", "0", "1"),
      ("textAlignment", "center", "top"),
    ] {
    let duplicate = "<w:\{name} w:val=\"\{first}\"/><w:\{name} w:val=\"\{second}\"/>"
    assert_eq(
      docx_paragraph_fallback_test_error(duplicate),
      "unsupported DOCX content: duplicate " + name,
    )
    assert_eq(
      docx_paragraph_fallback_test_error("", style=duplicate),
      "unsupported DOCX content: duplicate " + name,
    )
  }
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
