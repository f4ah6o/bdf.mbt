///|
fn justify_text_line(text : String, alignment : String, width : Double) -> DocxParaLine raise {
  let walker = docx_mark_walker("<styles/>", "<body><p><pPr><jc val=\"" + alignment + "\"/></pPr><r><rPr><sz val=\"20\"/></rPr><t>" + text + "</t></r></p></body>")
  let p = walker.paragraphs[0]
  docx_layout_paragraph(p.items, p.props, width, 0.0, 10.0, false).lines[0]
}

///|
test "DOCX distributed final line uses intercharacter spacing and no final gap" {
  let line = justify_text_line("漢字。", "distribute", 90.0)
  assert_false(line.justify) // final-line tracking is applied only by the new emitter path.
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
    assert_eq(adjusted.length(), 4)
    assert_eq(adjusted[1].kind, "tracking-space")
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

///|
fn text_parity_index(result : DocxResult) -> String raise {
  let opened = @core.open_single(result.bdf)
  let manifest = @core.parse_manifest(@utf8.decode(@core.single_to_split(result.bdf).manifest))
  let out = StringBuilder()
  for view in manifest.views {
    if view.id == "pages" {
      let runs = @core.decode_text_index(opened.part(view.text_index.unwrap()))
      for i, run in runs {
        if i > 0 && run.separator == 1 { out.write_string(" ") }
        out.write_string(run.text)
      }
    }
  }
  out.to_string()
}

///|
test "DOCX tracked runs preserve mixed script and original break spaces in extraction" {
  for (alignment, text, width) in [("both", "AB漢字漢字", "2240"), ("distribute", "漢\u3000\u2009字", "3440")] {
    let blocks = "<w:p><w:pPr><w:jc w:val=\"" + alignment + "\"/></w:pPr><w:r><w:rPr><w:sz w:val=\"20\"/></w:rPr><w:t>" + text + "</w:t></w:r></w:p>"
    let section = "<w:sectPr><w:pgSz w:w=\"" + width + "\" w:h=\"15840\"/><w:pgMar w:top=\"720\" w:right=\"720\" w:bottom=\"720\" w:left=\"720\"/></w:sectPr>"
    assert_eq(text_parity_index(convert(docx_test_docx(blocks, section, []))), text)
  }
}

///|
test "DOCX distributed leading tab is not allocated twice" {
  let walker = docx_mark_walker("<styles/>", "<body><p><pPr><jc val=\"distribute\"/></pPr><r><tab/><t>漢字</t></r></p></body>")
  let p = walker.paragraphs[0]
  let line = docx_layout_paragraph(p.items, p.props, 100.0, 0.0, 10.0, false).lines[0]
  let adjusted = docx_justify_text(line, 100.0).unwrap()
  assert_eq(adjusted[0].x, 36.0)
  let last = adjusted[adjusted.length() - 1]
  assert_eq(last.x + last.advance, 100.0)
}

///|
test "DOCX scaled ASCII keeps legacy word splitting through new dispatch" {
  let walker = docx_mark_walker("<styles/>", "<body><p><pPr><jc val=\"both\"/></pPr><r><rPr><w val=\"50\"/></rPr><t>ab cd</t></r></p></body>")
  let p = walker.paragraphs[0]
  let line = docx_layout_paragraph(p.items, p.props, 100.0, 0.0, 10.0, false).lines[0]
  let runs = docx_merge_line_items(docx_justify_text({ ..line, justify: true }, 100.0).unwrap())
  assert_eq(runs.filter(fn(i) { i.kind == "text" }).map(fn(i) { (i.text, i.advance) }), [("ab", 5.5), ("cd", 5.5)])
}

///|
test "DOCX tracked underline and language boundaries survive merging" {
  let walker = docx_mark_walker("<styles/>", "<body><p><pPr><jc val=\"distribute\"/></pPr><r><rPr><u val=\"single\"/></rPr><t>漢</t></r><r><t>字文</t></r></p></body>")
  let p = walker.paragraphs[0]
  let line = docx_layout_paragraph(p.items, p.props, 100.0, 0.0, 10.0, false).lines[0]
  let runs = docx_merge_line_items(docx_justify_text(line, 100.0).unwrap())
  assert_eq(runs.map(fn(i) { i.text }), ["漢", "字", "文"])
  assert_eq(runs.map(fn(i) { i.underline }), ["single", "none", "none"])
}

///|
test "DOCX source spaced distributed lines stay outside new tracking slice" {
  let walker = docx_mark_walker("<styles/>", "<body><p><pPr><jc val=\"distribute\"/></pPr><r><rPr><spacing val=\"400\"/></rPr><t>漢字</t></r></p></body>")
  let p = walker.paragraphs[0]
  let line = docx_layout_paragraph(p.items, p.props, 100.0, 0.0, 10.0, false).lines[0]
  assert_false(line.justify)
  assert_true(docx_justify_text(line, 100.0) is None)
}

///|
test "DOCX expanded tracking spaces do not draw emphasis marks" {
  let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/></w:pPr><w:r><w:rPr><w:sz w:val=\"20\"/><w:em w:val=\"dot\"/></w:rPr><w:t>漢 字</w:t></w:r></w:p>"
  let commands = docx_test_page_commands(convert(docx_test_docx(body, DOCX_TEST_SECTION, [])), "pages", 0, "body")
  let mut marks = 0
  for command in commands {
    if command is @render.FillRect(_, _, _, _) { marks += 1 }
  }
  assert_eq(marks, 2)
}

///|
test "DOCX vertical sections retain legacy emission without new tracking splits" {
  let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/></w:pPr><w:r><w:t>漢字。</w:t></w:r></w:p>"
  let section = "<w:sectPr><w:textDirection w:val=\"tbRl\"/><w:pgSz w:w=\"12240\" w:h=\"15840\"/><w:pgMar w:top=\"1440\" w:right=\"1440\" w:bottom=\"1440\" w:left=\"1440\"/></w:sectPr>"
  let result = convert(docx_test_docx(body, section, []))
  let commands = docx_test_page_commands(result, "pages", 0, "body")
  let mut tracking = false
  for command in commands {
    if command is @render.TextStyle(_, _, _, spacing) { if spacing != 0.0 { tracking = true } }
  }
  assert_false(tracking)
  assert_eq(text_parity_index(result), "漢字。")
}

///|
test "DOCX tracking preserves tabs and exact trailing Unicode spaces" {
  for (xml, expected) in [("漢<w:tab/>字文", "漢 字文"), ("漢字文\u3000\u2009", "漢字文\u3000\u2009")] {
    let content = if xml.contains("<w:tab/>") { "<w:t>漢</w:t><w:tab/><w:t>字文</w:t>" } else { "<w:t>" + xml + "</w:t>" }
    let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/></w:pPr><w:r>" + content + "</w:r></w:p>"
    assert_eq(text_parity_index(convert(docx_test_docx(body, DOCX_TEST_SECTION, []))), expected)
  }
}

///|
test "DOCX tracked line respects right paragraph indent" {
  let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/><w:ind w:right=\"480\"/></w:pPr><w:r><w:t>漢字文</w:t></w:r></w:p>"
  let section = "<w:sectPr><w:pgSz w:w=\"3440\" w:h=\"15840\"/><w:pgMar w:top=\"720\" w:right=\"720\" w:bottom=\"720\" w:left=\"720\"/></w:sectPr>"
  let commands = docx_test_page_commands(convert(docx_test_docx(body, section, [])), "pages", 0, "body")
  let mut end = 0.0
  for command in commands {
    if command is @render.FillText(_, x, _, advance) { end = x + advance }
  }
  assert_eq(end, 112.0)
}

///|
test "DOCX new tracking excludes nonCJK distributed and shadowed lines" {
  for (text, props, expected) in [("ab cd", "", "ab cd"), ("漢字文", "<w:shadow/>", "漢字文漢字文")] {
    let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/></w:pPr><w:r><w:rPr>" + props + "</w:rPr><w:t>" + text + "</w:t></w:r></w:p>"
    let result = convert(docx_test_docx(body, DOCX_TEST_SECTION, []))
    assert_eq(text_parity_index(result), expected)
    for command in docx_test_page_commands(result, "pages", 0, "body") {
      if command is @render.TextStyle(_, _, _, value) { assert_eq(value, 0.0) }
    }
  }
}

///|
test "DOCX floating image reflow does not activate final distributed tracking" {
  let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/></w:pPr>" + docx_test_float("distT=\"0\" distB=\"0\" distL=\"0\" distR=\"114300\" behindDoc=\"0\" relativeHeight=\"1\"", docx_test_float_in_column(), "<wp:wrapSquare wrapText=\"right\"/>", "cx=\"914400\" cy=\"152400\"") + "<w:r><w:t>漢字文</w:t></w:r></w:p>"
  let commands = docx_test_page_commands(convert(docx_test_float_docx(body)), "pages", 0, "body")
  let widths : Array[Double] = []
  for command in commands {
    if command is @render.FillText("漢字文", _, _, width) { widths.push(width) }
    if command is @render.TextStyle(_, _, _, value) { assert_eq(value, 0.0) }
  }
  assert_eq(widths, [30.0])
}

///|
test "DOCX CJK bookmark names do not enable tracking on Latin paragraphs" {
  for text in ["ab cd", "café au"] {
    let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/></w:pPr><w:bookmarkStart w:id=\"0\" w:name=\"漢\"/><w:r><w:t>" + text + "</w:t></w:r><w:bookmarkEnd w:id=\"0\"/></w:p>"
    let result = convert(docx_test_docx(body, DOCX_TEST_SECTION, []))
    for command in docx_test_page_commands(result, "pages", 0, "body") {
      if command is @render.TextStyle(_, _, _, value) { assert_eq(value, 0.0) }
    }
    assert_eq(text_parity_index(result), text)
  }
}

///|
test "DOCX pending float continuation retains legacy tracking below short float" {
  let text = docx_test_repeat("漢", 50)
  let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/></w:pPr>" + docx_test_float("distT=\"0\" distB=\"0\" distL=\"0\" distR=\"0\" behindDoc=\"0\" relativeHeight=\"1\"", docx_test_float_in_column(), "<wp:wrapSquare wrapText=\"right\"/>", "cx=\"3810000\" cy=\"127000\"") + "<w:r><w:t>" + text + "</w:t></w:r></w:p>"
  let commands = docx_test_page_commands(convert(docx_test_float_docx(body)), "pages", 0, "body")
  let mut total_width = 0.0
  let mut draws = 0
  for command in commands {
    if command is @render.TextStyle(_, _, _, value) { assert_eq(value, 0.0) }
    if command is @render.FillText(_, _, _, width) { total_width += width; draws += 1 }
  }
  assert_true(draws >= 2)
  assert_eq(total_width, 500.0)
}

///|
test "DOCX trailing source whitespace keeps text but no decorations outside right indent" {
  let text = "漢字文\u3000\u2009"
  let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/><w:ind w:right=\"480\"/></w:pPr><w:r><w:rPr><w:u w:val=\"single\"/><w:strike/></w:rPr><w:t>" + text + "</w:t></w:r></w:p>"
  let section = "<w:sectPr><w:pgSz w:w=\"3440\" w:h=\"15840\"/><w:pgMar w:top=\"720\" w:right=\"720\" w:bottom=\"720\" w:left=\"720\"/></w:sectPr>"
  let result = convert(docx_test_docx(body, section, []))
  assert_eq(text_parity_index(result), text)
  for command in docx_test_page_commands(result, "pages", 0, "body") {
    if command is @render.FillRect(x, _, width, _) { assert_true(x + width <= 112.001) }
  }
}

///|
test "DOCX tracking retains original draw grouping for grapheme clusters" {
  for text in ["漢か\u3099", "漢葛\u{E0100}", "漢e\u0301", "漢\u1100\u1161", "漢\u2764\ufe0f", "漢\u{1f469}\u200d\u{1f4bb}", "漢\uff76\uff9e"] {
    let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/></w:pPr><w:r><w:t>" + text + "</w:t></w:r></w:p>"
    let result = convert(docx_test_docx(body, DOCX_TEST_SECTION, []))
    let draws : Array[String] = []
    for command in docx_test_page_commands(result, "pages", 0, "body") {
      if command is @render.TextStyle(_, _, _, value) { assert_eq(value, 0.0) }
      if command is @render.FillText(value, _, _, _) { draws.push(value) }
    }
    assert_eq(draws, [text])
    assert_eq(text_parity_index(result), text)
  }
  assert_true(docx_tracking_text_safe("漢字かなカナABC2026한글𠮷"))
}

///|
test "DOCX trailing linked whitespace keeps text without an out-of-indent hitbox" {
  let text = "漢字文\u3000\u2009"
  let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/><w:ind w:right=\"480\"/></w:pPr><w:hyperlink w:anchor=\"target\"><w:r><w:t>" + text + "</w:t></w:r></w:hyperlink></w:p><w:p><w:bookmarkStart w:id=\"0\" w:name=\"target\"/><w:r><w:t>target</w:t></w:r><w:bookmarkEnd w:id=\"0\"/></w:p>"
  let section = "<w:sectPr><w:pgSz w:w=\"3440\" w:h=\"15840\"/><w:pgMar w:top=\"720\" w:right=\"720\" w:bottom=\"720\" w:left=\"720\"/></w:sectPr>"
  let result = convert(docx_test_docx(body, section, []))
  let mut links = 0
  for command in docx_test_page_commands(result, "pages", 0, "body") {
    if command is @render.Link(x, _, width, _, _) { assert_true(x + width <= 112.001); links += 1 }
  }
  assert_true(links > 0)
  assert_true(text_parity_index(result).has_prefix(text))
}

///|
test "DOCX tracked emphasis anchors follow pinned upstream cell spacing" {
  // Upstream emit.go at a5e4d7a6 uses adv / rune-count for emphasis anchors,
  // including justification tracking. This is not glyph-center positioning.
  let body = "<w:p><w:pPr><w:jc w:val=\"distribute\"/></w:pPr><w:r><w:rPr><w:sz w:val=\"20\"/><w:em w:val=\"dot\"/></w:rPr><w:t>漢字文</w:t></w:r></w:p>"
  let section = "<w:sectPr><w:pgSz w:w=\"3240\" w:h=\"15840\"/><w:pgMar w:top=\"720\" w:right=\"720\" w:bottom=\"720\" w:left=\"720\"/></w:sectPr>"
  let commands = docx_test_page_commands(convert(docx_test_docx(body, section, [])), "pages", 0, "body")
  let anchors : Array[Double] = []
  for command in commands {
    if command is @render.FillRect(x, _, _, _) { anchors.push(x) }
  }
  assert_eq(anchors[0], 56.0)
  assert_eq(anchors[1], 96.0)
  // Final untracked mark retains existing square geometry, outside this slice.
  assert_eq(anchors.length(), 3)
}
