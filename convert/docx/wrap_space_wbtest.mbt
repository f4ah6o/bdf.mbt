///|
fn wrap_space_lines(body : String, width : Double) -> Array[String] raise {
  let walker = docx_mark_walker("<styles/>", "<body><p>" + body + "</p></body>")
  let p = walker.paragraphs[0]
  let layout = docx_layout_paragraph(
    p.items,
    p.props,
    width,
    0.0,
    docx_indent_mark_size(p),
    false,
  )
  layout.lines.map(fn(line) {
    let text = StringBuilder()
    for item in line.items {
      text.write_string(item.text)
    }
    text.to_string()
  })
}

///|
test "DOCX overflow space commits the current word instead of concatenating" {
  // 'end at' = 30pt; the following 2.5pt space overflows.
  for gap in [" ", "  ", "     "] {
    assert_eq(wrap_space_lines("<r><t>end at" + gap + "the</t></r>", 31.0), [
      "end at", "the",
    ])
  }
  assert_eq(wrap_space_lines("<r><t>end at </t></r><r><t>the</t></r>", 31.0), [
    "end at", "the",
  ])
  assert_eq(wrap_space_lines("<r><t>end at </t></r>", 31.0), ["end at"])
  assert_eq(wrap_space_lines("<r><t>end at </t><br/><t>the</t></r>", 31.0), [
    "end at", "the",
  ])
  assert_eq(
    wrap_space_lines(
      "<pPr><ind firstLine=\"200\"/></pPr><r><t>end at the</t></r>", 41.0,
    ),
    ["end at", "the"],
  )
}

///|
test "DOCX fitting spaces and nonbreaking spaces retain existing treatment" {
  assert_eq(wrap_space_lines("<r><t>end at the</t></r>", 100.0), ["end at the"])
  assert_eq(wrap_space_lines("<r><t>end  at</t></r>", 100.0), ["end  at"])
  assert_eq(wrap_space_lines("<r><t>end at&#160;the</t></r>", 100.0), [
    "end at\u00a0the",
  ])
}

///|
test "DOCX overflow whitespace survives pages and scroll semantic marks" {
  let section = "<w:sectPr><w:pgSz w:w=\"2160\" w:h=\"15840\"/><w:pgMar w:top=\"720\" w:right=\"720\" w:bottom=\"720\" w:left=\"720\"/></w:sectPr>"
  for text in ["end and the", "a漢字漢 the"] {
    let document = convert(
      docx_test_docx(
        "<w:p><w:r><w:t xml:space=\"preserve\">" + text + "</w:t></w:r></w:p>",
        section,
        [],
      ),
    )
    for view in ["pages", "scroll"] {
      let commands = docx_test_page_commands(document, view, 0, "body")
      let words : Array[String] = []
      let marks : Array[Int32] = []
      for command in commands {
        match command {
          @render.FillText(value, _, _, _) => words.push(value)
          @render.Mark(kind, _) => marks.push(kind)
          _ => ()
        }
      }
      assert_eq(
        words,
        if text == "end and the" {
          ["end and", "the"]
        } else {
          ["a漢字漢", "the"]
        },
      )
      if view == "pages" {
        assert_true(marks.contains(@core.MARK_LINE.to_int()))
        assert_false(marks.contains(@core.MARK_WRAP.to_int()))
      }
      let opened = @core.open_single(document.bdf)
      let manifest = @core.parse_manifest(@utf8.decode(@core.single_to_split(document.bdf).manifest))
      for v in manifest.views {
        if v.id == view {
          let runs = @core.decode_text_index(opened.part(v.text_index.unwrap()))
          assert_eq(runs.length(), 2)
          assert_eq(runs[1].text, "the")
          assert_eq(runs[1].separator, 1)
        }
      }
    }
  }
}
///|
test "DOCX float reflow preserves an overflowing source space" {
  let blocks = "<w:p>" +
    docx_test_float(
      "distT=\"0\" distB=\"0\" distL=\"0\" distR=\"114300\" behindDoc=\"0\" relativeHeight=\"1\"",
      docx_test_float_in_column(),
      "<wp:wrapSquare wrapText=\"right\"/>",
      "cx=\"914400\" cy=\"914400\"",
    ) + "<w:r><w:t xml:space=\"preserve\">" +
    docx_test_repeat("a", 83) + "at the</w:t></w:r></w:p>"
  let result = convert(docx_test_float_docx(blocks))
  let commands = docx_test_page_commands(result, "pages", 0, "body")
  for command in commands {
    if command is @render.FillText(value, _, _, _) {
      assert_false(value.contains("atthe"), msg=value)
    }
  }
  assert_eq(docx_test_commands_text(commands), docx_test_repeat("a", 83) + "atthe")
}

///|
test "DOCX deferred wrap lines retain paragraph decoration across repeated float splits" {
  let blocks = "<w:p><w:pPr><w:shd w:fill=\"123456\"/><w:pBdr><w:left w:val=\"single\" w:sz=\"4\" w:color=\"654321\"/></w:pBdr></w:pPr>" +
    docx_test_float(
      "distT=\"0\" distB=\"0\" distL=\"0\" distR=\"114300\" behindDoc=\"0\" relativeHeight=\"1\"",
      docx_test_float_in_column(),
      "<wp:wrapSquare wrapText=\"right\"/>",
      "cx=\"3810000\" cy=\"914400\"",
    ) + "<w:r><w:t xml:space=\"preserve\">" +
    docx_test_repeat("a", 83) + "at the</w:t></w:r></w:p>"
  let result = convert(docx_test_float_docx(blocks))
  let commands = docx_test_page_commands(result, "pages", 0, "body")
  let mut shade = false
  let mut borders = 0
  let mut backgrounds = 0
  let mut texts = 0
  for command in commands {
    match command {
      @render.FillColor(value) => shade = value == 0x123456ff
      @render.FillRect(_, _, _, _) => if shade { backgrounds += 1 }
      @render.StrokePath(_) => borders += 1
      @render.FillText(value, _, _, _) => {
        assert_false(value.contains("atthe"), msg=value)
        texts += 1
      }
      _ => ()
    }
  }
  assert_true(texts >= 4)
  // Paragraph shading and its inherited run shading each cover every line.
  assert_eq(backgrounds, texts * 2)
  assert_eq(borders, texts)
  assert_eq(docx_test_commands_text(commands), docx_test_repeat("a", 83) + "atthe")
}
