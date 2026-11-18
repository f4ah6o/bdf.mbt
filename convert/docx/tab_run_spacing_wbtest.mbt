///|
// Fixed upstream model.go:919 includes spacing in each advance;
// inline.go:260-291 aligns tabs using those advances.
test "DOCX aligned tabs include positive negative and zero spacing" {
  for alignment in ["right", "center", "decimal"] {
    for spacing in ["40", "-20", "0"] {
      let walker = docx_mark_walker("<styles/>", "<body><p><pPr><tabs><tab val=\"" + alignment + "\" pos=\"1440\"/></tabs></pPr><r><tab/></r><r><rPr><sz val=\"20\"/><spacing val=\"" + spacing + "\"/></rPr><t>BB</t></r></p></body>")
      let p = walker.paragraphs[0]
      let layout = docx_layout_paragraph(p.items, p.props, 200.0, 0.0, docx_indent_mark_size(p), false)
      let runs = docx_merge_line_items(layout.lines[0].items)
      let run = runs[runs.length() - 1]
      let point = if alignment == "center" { run.x + run.advance / 2.0 } else { run.x + run.advance }
      assert_eq(point, 72.0)
    }
  }
}

///|
test "DOCX tab lookahead respects runs decimal prefixes and terminators" {
  let walker = docx_mark_walker("<styles/>", "<body><p><r><rPr><sz val=\"20\"/><spacing val=\"40\"/></rPr><t>AB</t></r><r><rPr><sz val=\"40\"/><spacing val=\"-20\"/></rPr><t>C.9</t></r><r><tab/><t>ignored</t></r></p></body>")
  let items = walker.paragraphs[0].items
  assert_eq(docx_tab_width(items, 0, true), 25.0)
  assert_eq(docx_tab_width(items, 0, false), 45.0)
  let broken = docx_mark_walker("<styles/>", "<body><p><r><rPr><spacing val=\"40\"/><sz val=\"20\"/></rPr><t>AB</t><br/><t>ignored</t></r></p></body>")
  assert_eq(docx_tab_width(broken.paragraphs[0].items, 0, false), 15.0)
}

///|
test "DOCX zero spacing tab widths preserve ASCII CJK and non-BMP" {
  let walker = docx_mark_walker("<styles/>", "<body><p><r><rPr><sz val=\"20\"/></rPr><t>A漢𠮷</t></r></p></body>")
  let items = walker.paragraphs[0].items
  assert_eq(docx_tab_width(items, 0, false), docx_text_width("A漢𠮷", 10.0))
}

///|
test "DOCX aligned tab spacing is reflected in pages and scroll" {
  let blocks = "<w:p><w:pPr><w:tabs><w:tab w:val=\"right\" w:pos=\"720\"/></w:tabs></w:pPr><w:r><w:t>A</w:t><w:tab/></w:r><w:r><w:rPr><w:spacing w:val=\"40\"/></w:rPr><w:t>BB</w:t></w:r></w:p>"
  let result = convert(docx_test_docx(blocks, DOCX_TEST_SECTION, []))
  for view in ["pages", "scroll"] {
    let commands = docx_test_page_commands(result, view, 0, "body")
    let mut right = -1.0
    for command in commands {
      match command {
        FillText("BB", x, _, width) => right = x + width
        _ => ()
      }
    }
    assert_eq(right, if view == "pages" { 108.0 } else { 72.0 })
  }
}

///|
test "DOCX decimal char prefix includes spacing but not suffix" {
  for spacing in ["40", "-20", "0"] {
    let walker = docx_mark_walker("<styles/>", "<body><p><pPr><tabs><tab val=\"decimal\" pos=\"1440\"/></tabs></pPr><r><tab/></r><r><rPr><sz val=\"20\"/><spacing val=\"" + spacing + "\"/></rPr><t>12.34</t></r></p></body>")
    let p = walker.paragraphs[0]
    let layout = docx_layout_paragraph(p.items, p.props, 200.0, 0.0, docx_indent_mark_size(p), false)
    let dot = layout.lines[0].items.filter(fn(i) { i.text == "." })
    assert_eq(dot.length(), 1)
    assert_eq(dot[0].x, 72.0)
  }
}

///|
test "DOCX non-tab spacing and field lookahead retain existing advances" {
  let walker = docx_mark_walker("<styles/>", "<body><p><r><rPr><sz val=\"20\"/><spacing val=\"40\"/></rPr><t>BB</t></r></p></body>")
  let p = walker.paragraphs[0]
  let layout = docx_layout_paragraph(p.items, p.props, 200.0, 0.0, docx_indent_mark_size(p), false)
  let runs = docx_merge_line_items(layout.lines[0].items)
  assert_eq(runs[0].x, 0.0)
  assert_eq(runs[0].advance, 15.0)
  let field = { ..p.items[0], kind: "field", text: "PAGE" }
  assert_eq(docx_tab_width([field], 0, false), docx_text_width("PAGE", 10.0))
}
