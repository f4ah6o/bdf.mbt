///|
fn justify_words_line(body : String, width : Double, alignment~ : String = "both") -> DocxParaLine raise {
  let walker = docx_mark_walker("<styles/>", "<body><p><pPr><jc val=\"" + alignment + "\"/></pPr>" + body + "</p></body>")
  let p = walker.paragraphs[0]
  let layout = docx_layout_paragraph(p.items, p.props, width, 0.0, docx_indent_mark_size(p), false)
  assert_true(layout.lines.length() > 1)
  layout.lines[0]
}

///|
test "DOCX ASCII justification retains word widths and excludes trailing spaces" {
  let line = justify_words_line("<r><t>one two three four five six</t></r>", 94.0)
  let adjusted = docx_justify_ascii(line, 94.0).unwrap()
  let runs = docx_merge_line_items(adjusted)
  let words = runs.filter(fn(r) { r.kind == "text" })
  assert_eq(words.map(fn(r) { r.text }), ["one", "two", "three", "four"])
  for word in words {
    assert_eq(word.advance, docx_text_width(word.text, word.size))
  }
  let last = words[words.length() - 1]
  assert_true((last.x + last.advance - 94.0).abs() < 0.0001)
  assert_eq(runs.filter(fn(r) { r.kind == "justify-space" }).length(), 3)
}

///|
test "DOCX justification expands only gaps following the last tab" {
  let line = justify_words_line("<r><t>a b</t><tab/><t>one two three four five</t></r>", 90.0)
  assert_true(line.justify_from > 0)
  let adjusted = docx_justify_ascii(line, 90.0).unwrap()
  for i in 0..<line.justify_from {
    assert_eq(adjusted[i].x, line.items[i].x)
    assert_eq(adjusted[i].advance, line.items[i].advance)
    assert_eq(adjusted[i].kind, line.items[i].kind)
  }
  assert_true(adjusted.any(fn(r) { r.kind == "justify-space" }))
}

///|
test "DOCX justification preserves mixed style and hyperlink metadata" {
  let line = justify_words_line("<hyperlink anchor=\"target\"><r><rPr><b/><u val=\"single\"/></rPr><t>one two </t></r></hyperlink><r><t>three four five six</t></r>", 90.0)
  let adjusted = docx_justify_ascii(line, 90.0).unwrap()
  for i, item in adjusted {
    assert_eq(item.link, line.items[i].link)
    assert_eq(item.weight, line.items[i].weight)
    assert_eq(item.underline, line.items[i].underline)
  }
}

///|
test "DOCX nonjustified CJK and distributed paths keep prior behavior" {
  for alignment in ["left", "distribute"] {
    let line = justify_words_line("<r><t>one two three four five six</t></r>", 90.0, alignment~)
    assert_true(docx_justify_ascii(line, 90.0) is None)
  }
  let line = justify_words_line("<r><t>漢字 one two three four five six</t></r>", 90.0)
  assert_true(docx_justify_ascii(line, 90.0) is None)
}

///|
test "DOCX justified page emits natural word runs and preserves extraction" {
  let section = "<w:sectPr><w:pgSz w:w=\"3320\" w:h=\"15840\"/><w:pgMar w:top=\"720\" w:right=\"720\" w:bottom=\"720\" w:left=\"720\"/></w:sectPr>"
  let blocks = "<w:p><w:pPr><w:jc w:val=\"both\"/></w:pPr><w:r><w:t>one two three four five six</w:t></w:r></w:p>"
  let result = convert(docx_test_docx(blocks, section, []))
  let commands = docx_test_page_commands(result, "pages", 0, "body")
  let words : Array[(String, Double)] = []
  for command in commands {
    if command is @render.FillText(text, _, _, width) { words.push((text, width)) }
  }
  assert_eq(words, [("one", 16.5), ("two", 16.5), ("three", 27.5), ("four", 22.0), ("five six", 41.0)])
  let opened = @core.open_single(result.bdf)
  let manifest = @core.parse_manifest(@utf8.decode(@core.single_to_split(result.bdf).manifest))
  for view in manifest.views {
    if view.id == "pages" {
      let runs = @core.decode_text_index(opened.part(view.text_index.unwrap()))
      assert_eq(runs.map(fn(r) { r.text }), ["one", "two", "three", "four", "five six"])
      assert_eq(runs.map(fn(r) { r.separator }), [2, 1, 1, 1, 1])
    }
  }
}
///|
test "DOCX no tab pending spaces remain eligible" {
 let blocks = "<w:p><w:pPr><w:jc w:val=\"both\"/></w:pPr>" + docx_test_float("distT=\"0\" distB=\"0\" distL=\"0\" distR=\"114300\" behindDoc=\"0\" relativeHeight=\"1\"",docx_test_float_in_column(),"<wp:wrapSquare wrapText=\"right\"/>","cx=\"914400\" cy=\"152400\"") + "<w:r><w:t xml:space=\"preserve\">"+docx_test_repeat("one ",24)+"</w:t><br/><t>two three</t><br/><t>last</t></w:r></w:p>"
 let commands = docx_test_page_commands(convert(docx_test_float_docx(blocks)),"pages",0,"body")
 for command in commands { if command is @render.FillText(text,_,y,_) { if y > 82.1 && y < 100.0 { assert_false(text.contains("one one"),msg=text) } } }
}
