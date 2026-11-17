///|
// Fixed upstream a5e4d7a converter/internal/fontset/fontset.go:267-293.
// These values describe fallback only, not loaded-font glyph metrics.
test "DOCX special-space fallback advances match fixed upstream" {
  for size in [0.0, 10.0, 24.0] {
    assert_eq(docx_char_width('\u00a0', size), size * 0.25)
    assert_eq(docx_char_width('\u200b', size), 0.0)
    assert_eq(docx_char_width('\ufeff', size), 0.0)
    assert_eq(docx_text_width("A\u00a0B\u200bC\ufeff", size), ((size * 0.55 + size * 0.25) + size * 0.55) + size * 0.55)
  }
}

///|
test "DOCX ordinary fallback widths remain unchanged" {
  for size in [10.0, 24.0] {
    assert_eq(docx_char_width(' ', size), size * 0.25)
    assert_eq(docx_char_width('A', size), size * 0.55)
    assert_eq(docx_char_width('漢', size), size)
    assert_eq(docx_char_width('\u3000', size), size)
  }
}

///|
test "DOCX special-space layout retains text and explicit family" {
  for family in ["", "<rFonts ascii=\"Example Font\" hAnsi=\"Example Font\"/>"] {
    let walker = docx_mark_walker("<styles/>", "<body><p><r><rPr><sz val=\"20\"/>" + family + "</rPr><t>A\u00a0B\u200bC\ufeff</t></r></p></body>")
    let p = walker.paragraphs[0]
    let layout = docx_layout_paragraph(p.items, p.props, 20.0, 0.0, docx_indent_mark_size(p), false)
    assert_eq(layout.lines.length(), 1)
    let runs = docx_merge_line_items(layout.lines[0].items)
    let text = runs.map(fn(r) { r.text }).join("")
    assert_eq(text, "A\u00a0B\u200bC\ufeff")
    let last = runs[runs.length() - 1]
    assert_eq(last.x + last.advance, 19.0)
    if family != "" {
      assert_true(runs.all(fn(r) { r.font == @fontdb.css_family("Example Font") }))
    }
  }
}

///|
test "DOCX pages and scroll emit corrected fallback widths without deleting text" {
  let source = "A\u00a0B\u200bC\ufeff"
  let blocks = "<w:p><w:r><w:rPr><w:sz w:val=\"20\"/></w:rPr><w:t>" + source + "</w:t></w:r></w:p>"
  let result = convert(docx_test_docx(blocks, "", []))
  for view in ["pages", "scroll"] {
    let commands = docx_test_page_commands(result, view, 0, "body")
    let drawn : Array[(String, Double)] = []
    for command in commands {
      if command is @render.FillText(text, _, _, width) { drawn.push((text, width)) }
    }
    assert_eq(drawn, [(source, 19.0)])
  }
}
