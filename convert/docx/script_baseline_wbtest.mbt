///|
// Fixed upstream a5e4d7a wordproc/model.go:902-911.
test "DOCX script offsets use base size and add explicit position" {
  for (size_xml, size) in [("20", 10.0), ("40", 20.0), ("48", 24.0)] {
    for (position_xml, position) in [("0", 0.0), ("4", 2.0), ("-6", -3.0)] {
      for (alignment, factor, scale) in [("superscript", 0.33, 0.65), ("subscript", -0.08, 0.65), ("baseline", 0.0, 1.0)] {
        let w = docx_mark_walker("<styles/>", "<body><p><r><rPr><sz val=\"" + size_xml + "\"/><vertAlign val=\"" + alignment + "\"/><position val=\"" + position_xml + "\"/></rPr><t>A</t></r></p></body>")
        let p = w.paragraphs[0]
        let l = docx_layout_paragraph(p.items, p.props, 200.0, 0.0, docx_indent_mark_size(p), false)
        let item = l.lines[0].items[0]
        assert_eq(item.rise, size * factor + position)
        assert_eq(item.size, size * scale)
        assert_eq(item.advance, docx_char_width('A', size * scale))
        assert_eq(item.x, 0.0)
        assert_eq(item.text, "A")
      }
    }
  }
}

///|
test "DOCX pages emit upstream script baseline offsets" {
  for (alignment, rise) in [("superscript", 3.3), ("subscript", -0.8)] {
    let blocks = "<w:p><w:r><w:rPr><w:sz w:val=\"20\"/></w:rPr><w:t>A</w:t></w:r><w:r><w:rPr><w:sz w:val=\"20\"/><w:vertAlign w:val=\"" + alignment + "\"/></w:rPr><w:t>2</w:t></w:r></w:p>"
    let result = convert(docx_test_docx(blocks, DOCX_TEST_SECTION, []))
    for view in ["pages"] {
      let commands = docx_test_page_commands(result, view, 0, "body")
      let mut normal_y = -1.0
      let mut script_y = -1.0
      let mut normal_width = 0.0
      let mut script_width = 0.0
      for command in commands {
        match command {
          FillText("A", _, y, width) => { normal_y = y; normal_width = width }
          FillText("2", _, y, width) => { script_y = y; script_width = width }
          _ => ()
        }
      }
      assert_true(normal_y >= 0.0 && script_y >= 0.0)
      assert_true((normal_y - script_y - rise).abs() < 0.0001)
      assert_true((normal_width - 5.5).abs() < 0.0001)
      assert_true((script_width - 3.575).abs() < 0.0001)
    }
  }
}
