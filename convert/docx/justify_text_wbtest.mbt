///|
fn justify_text_line(text : String, alignment : String, width : Double) -> DocxParaLine raise {
  let walker = docx_mark_walker("<styles/>", "<body><p><pPr><jc val=\"" + alignment + "\"/></pPr><r><rPr><sz val=\"20\"/></rPr><t>" + text + "</t></r></p></body>")
  let p = walker.paragraphs[0]
  docx_layout_paragraph(p.items, p.props, width, 0.0, 10.0, false).lines[0]
}

///|
test "DOCX distributed final line uses intercharacter spacing and no final gap" {
  let line = justify_text_line("漢字。", "distribute", 90.0)
  assert_true(line.justify)
  let adjusted = docx_justify_text(line, 90.0).unwrap()
  assert_eq(adjusted.map(fn(i) { i.x }), [0.0, 40.0, 80.0])
  assert_eq(adjusted.map(fn(i) { i.advance }), [40.0, 40.0, 10.0])
  assert_eq(adjusted.map(fn(i) { i.spacing }), [30.0, 30.0, 0.0])
  let runs = docx_merge_line_items(adjusted)
  assert_eq(runs.map(fn(i) { i.text }), ["漢字", "。"])
  assert_eq(runs[0].advance, 80.0)
}

///|
test "DOCX mixed justification keeps a Latin word natural before East Asian gap" {
  let base = justify_text_line("AB漢字", "left", 50.0)
  let line = { ..base, justify: true }
  let adjusted = docx_justify_text(line, 50.0).unwrap()
  let runs = docx_merge_line_items(adjusted)
  assert_eq(runs.map(fn(i) { i.text }), ["AB", "漢", "字"])
  assert_eq(runs[0].advance, 11.0)
  assert_eq(runs[0].spacing, 0.0)
  assert_eq(runs[0].gap_after, 9.5)
  assert_eq(runs[1].x, 20.5)
  assert_eq(runs[1].spacing, 9.5)
  assert_eq(runs[2].x, 40.0)
}

///|
test "DOCX justified text excludes trailing break spaces and distinguishes NBSP" {
  for space in [" ", "\u3000", "\u2009", "\u2002", "\u2003"] {
    let base = justify_text_line("漢" + space + "字" + space, "left", 100.0)
    let adjusted = docx_justify_text({ ..base, justify: true }, 100.0).unwrap()
    assert_eq(adjusted.length(), 3)
    assert_eq(adjusted[1].kind, "justify-space")
    assert_eq(adjusted[2].x + adjusted[2].advance, 100.0)
  }
  assert_false(docx_justify_space("\u00a0"))
}

///|
test "DOCX small positional gaps never merge into Latin glyph runs" {
  let base = justify_text_line("AB漢", "left", 100.0)
  let adjusted = docx_justify_text({ ..base, justify: true }, 21.005).unwrap()
  let runs = docx_merge_line_items(adjusted)
  assert_eq(runs.map(fn(i) { i.text }), ["AB", "漢"])
  assert_eq(runs[0].advance, 11.0)
}

///|
test "DOCX ordinary final both line and no extra width remain unchanged" {
  let final_line = justify_text_line("漢字", "both", 90.0)
  assert_false(final_line.justify)
  assert_true(docx_justify_text(final_line, 90.0) is None)
  let full = justify_text_line("漢字", "distribute", 20.0)
  let adjusted = docx_justify_text(full, 20.0).unwrap()
  assert_eq(adjusted.map(fn(i) { i.advance }), [10.0, 10.0])
  assert_eq(adjusted.map(fn(i) { i.spacing }), [0.0, 0.0])
}

///|
test "DOCX page TEXT_STYLE preserves distributed glyph spacing and resets before next run" {
  let blocks = "<w:p><w:pPr><w:jc w:val=\"distribute\"/></w:pPr><w:r><w:rPr><w:sz w:val=\"20\"/></w:rPr><w:t>漢字。</w:t></w:r></w:p><w:p><w:r><w:t>plain</w:t></w:r></w:p>"
  let section = "<w:sectPr><w:pgSz w:w=\"3240\" w:h=\"15840\"/><w:pgMar w:top=\"720\" w:right=\"720\" w:bottom=\"720\" w:left=\"720\"/></w:sectPr>"
  let commands = docx_test_page_commands(convert(docx_test_docx(blocks, section, [])), "pages", 0, "body")
  let mut spacing = 0.0
  let drawn : Array[(String, Double, Double)] = []
  for command in commands {
    match command {
      @render.TextStyle(_, _, _, value) => spacing = value
      @render.FillText(text, _, _, advance) => drawn.push((text, advance, spacing))
      _ => ()
    }
  }
  assert_eq(drawn[0], ("漢字", 80.0, 30.0))
  assert_eq(drawn[1], ("。", 10.0, 0.0))
  assert_eq(drawn[2].0, "plain")
  assert_eq(drawn[2].2, 0.0)
}

///|
test "DOCX CJK justification preserves pretab items and unsupported scaled line" {
  let base = justify_text_line("漢字漢字", "left", 100.0)
  let line = { ..base, justify: true, justify_from: 2 }
  let items = docx_justify_text(line, 100.0).unwrap()
  for i in 0..<2 {
    assert_eq(items[i].x, base.items[i].x)
    assert_eq(items[i].advance, base.items[i].advance)
    assert_eq(items[i].spacing, 0.0)
  }
  assert_eq(items[2].spacing, 60.0)
  let scaled = base.items.copy()
  scaled[0] = { ..scaled[0], scale: 0.5 }
  assert_true(docx_justify_text({ ..line, items: scaled }, 100.0) is None)
}

///|
test "DOCX distributed emphasis style does not bleed into following run" {
  let walker = docx_mark_walker("<styles/>", "<body><p><pPr><jc val=\"distribute\"/></pPr><r><rPr><em val=\"dot\"/></rPr><t>漢字</t></r><r><t>漢字。</t></r></p></body>")
  let p = walker.paragraphs[0]
  let line = docx_layout_paragraph(p.items, p.props, 100.0, 0.0, 10.0, false).lines[0]
  let runs = docx_merge_line_items(docx_justify_text(line, 100.0).unwrap())
  assert_eq(runs.map(fn(i) { i.text }), ["漢字", "漢字", "。"])
  assert_eq(runs.map(fn(i) { i.emphasis }), ["dot", "", ""])
}
