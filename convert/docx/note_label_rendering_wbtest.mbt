///|
// Test-only paragraph projection for inspecting note items; production retains table geometry.
fn docx_note_test_layout(
  document : DocxTextDocument,
  kind : String,
  id : String,
  width : Double,
) -> Array[DocxParaLine] {
  let lines : Array[DocxParaLine] = []
  fn collect(blocks : Array[DocxBlock]) -> Unit {
    for block in blocks {
      match block {
        DocxParaBlock(paragraph) => {
          let mark_size = if paragraph.mark.size > 0.0 {
            paragraph.mark.size
          } else {
            8.5
          }
          let layout = docx_layout_paragraph(
            paragraph.items,
            paragraph.props,
            width,
            0.0,
            mark_size,
            false,
          )
          for line in layout.lines {
            lines.push(line)
          }
        }
        DocxTableBlock(table) =>
          for row in table.rows {
            for cell in row.cells {
              collect(cell.blocks)
            }
          }
      }
    }
  }
  collect(docx_note_blocks(document, kind, id))
  lines
}

///|
fn docx_note_label_paragraph(text : String, properties : String) -> String {
  "<w:p><w:pPr>" +
  properties +
  "<w:rPr><w:sz w:val=\"20\"/></w:rPr></w:pPr><w:r><w:t>" +
  text +
  "</w:t></w:r></w:p>"
}

///|
fn docx_note_label_fixture(
  size : Int32,
  markers~ : Bool = false,
  padding~ : Int32 = 0,
  short_page~ : Bool = false,
) -> Bytes raise {
  let ns = " xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
  let direct = "<w:numPr><w:numId w:val=\"1\"/></w:numPr>"
  let inherited = "<w:pStyle w:val=\"NoteList\"/>"
  let disabled = inherited + "<w:numPr><w:numId w:val=\"0\"/></w:numPr>"
  let original = docx_note_label_paragraph("FOOT", direct)
  let paragraph = if markers {
    original.replace(
      old="<w:r><w:t>",
      new="<w:r><w:footnoteRef/></w:r><w:r><w:t>",
    )
  } else {
    original
  }
  let table = "<w:tbl><w:tblGrid><w:gridCol w:w=\"4000\"/></w:tblGrid><w:tr><w:tc>" +
    docx_note_label_paragraph("TABLE", inherited) +
    "</w:tc></w:tr></w:tbl>"
  let original_end = docx_note_label_paragraph("END", inherited)
  let endnote = if markers {
    original_end.replace(
      old="<w:r><w:t>",
      new="<w:r><w:endnoteRef/></w:r><w:r><w:t>",
    )
  } else {
    original_end
  }
  let numbering = "<w:numbering" +
    ns +
    "<w:abstractNum w:abstractNumId=\"0\"><w:lvl w:ilvl=\"0\"><w:start w:val=\"1\"/><w:numFmt w:val=\"decimal\"/><w:lvlText w:val=\"(%1)\"/><w:rPr><w:rFonts w:ascii=\"Arial\"/><w:sz w:val=\"" +
    size.to_string() +
    "\"/><w:b/><w:i/><w:color w:val=\"AABBCC\"/></w:rPr></w:lvl></w:abstractNum><w:num w:numId=\"1\"><w:abstractNumId w:val=\"0\"/></w:num></w:numbering>"
  let styles = "<w:styles" +
    ns +
    "<w:style w:type=\"paragraph\" w:styleId=\"NoteList\"><w:pPr>" +
    direct +
    "</w:pPr></w:style></w:styles>"
  let rels = "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" +
    "<Relationship Id=\"n\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering\" Target=\"numbering.xml\"/>" +
    "<Relationship Id=\"s\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>" +
    "<Relationship Id=\"f\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/footnotes\" Target=\"footnotes.xml\"/>" +
    "<Relationship Id=\"e\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/endnotes\" Target=\"endnotes.xml\"/></Relationships>"
  let fill = StringBuilder()
  for _ in 0..<padding {
    fill.write_string(docx_note_label_paragraph("PADDING", ""))
  }
  let body = docx_note_label_paragraph("BODY", direct) +
    fill.to_string() +
    "<w:p><w:r><w:t>REFERENCE</w:t><w:footnoteReference w:id=\"1\"/><w:endnoteReference w:id=\"1\"/></w:r></w:p>"
  let section = if short_page {
    "<w:sectPr><w:pgSz w:w=\"8640\" w:h=\"5760\"/><w:pgMar w:top=\"360\" w:bottom=\"360\" w:left=\"360\" w:right=\"360\"/></w:sectPr>"
  } else {
    DOCX_TEST_SECTION
  }
  docx_test_docx(body, section, [
    ("word/_rels/document.xml.rels", @utf8.encode(rels)),
    ("word/styles.xml", @utf8.encode(styles)),
    ("word/numbering.xml", @utf8.encode(numbering)),
    (
      "word/footnotes.xml",
      @utf8.encode(
        "<w:footnotes" +
        ns +
        "<w:footnote w:id=\"1\">" +
        paragraph +
        table +
        docx_note_label_paragraph("DISABLED", disabled) +
        "</w:footnote></w:footnotes>",
      ),
    ),
    (
      "word/endnotes.xml",
      @utf8.encode(
        "<w:endnotes" +
        ns +
        "<w:endnote w:id=\"1\">" +
        endnote +
        "</w:endnote></w:endnotes>",
      ),
    ),
  ])
}

///|
test "DOCX note labels retain level style and document shared counters" {
  let document = docx_document_text(docx_note_label_fixture(48))
  assert_eq(document.paragraphs[0].items[0].text, "(1)")
  let foot = docx_note_test_layout(document, "footnote", "1", 451.0)
  let end = docx_note_test_layout(document, "endnote", "1", 451.0)
  let foot_text = StringBuilder()
  let end_text = StringBuilder()
  let mut styled_label = false
  for line in foot {
    for item in line.items {
      foot_text.write_string(item.text)
      if item.text.contains("2") && item.size == 24.0 {
        assert_true(item.font.contains("Arial"))
        assert_eq(item.weight, 700)
        assert_true(item.style != 0)
        assert_eq(item.color, 0xaabbccffU)
        styled_label = true
      }
    }
  }
  for line in end {
    for item in line.items {
      end_text.write_string(item.text)
    }
  }
  assert_true(styled_label)
  assert_true(foot_text.to_string().contains("(3)"))
  assert_true(foot_text.to_string().contains("(2)"))
  assert_false(foot_text.to_string().contains("(4)"))
  assert_true(foot_text.to_string().contains("DISABLED"))
  assert_true(end_text.to_string().contains("(4)"))
  assert_true(end_text.to_string().contains("END"))
}

///|
test "DOCX numbered notes appear in actual page and scroll output" {
  let result = convert(docx_note_label_fixture(48), views="both")
  let document = @core.open_single(result.bdf)
  for view in document.manifest.views {
    let text = StringBuilder()
    let hash = view.text_index.unwrap()
    for run in @core.decode_text_index(document.part(hash)) {
      text.write_string(run.text)
    }
    for
      required in [
        "BODY", "FOOT", "END", "TABLE", "DISABLED", "(1)", "(2)", "(3)", "(4)",
      ] {
      assert_true(
        text.to_string().contains(required),
        msg=view.id + ": " + required,
      )
    }
    let mut styled_number = false
    for page in view.pages {
      for layer in page.layers {
        let resources = @core.decode_object_resources(
          document.part(layer.object),
        )
        let commands = @render.compile_object(resources.object)
        let mut size = 0.0
        let mut color = 0x000000ffU
        for command in commands {
          match command {
            @render.Font(_, value) => size = value
            @render.FillColor(value) => color = value.to_uint()
            @render.FillText(value, _, _, _) =>
              if value.contains("3") && size == 24.0 {
                assert_eq(
                  color,
                  0xaabbccffU,
                  msg=view.id + ": rendered table label color",
                )
                styled_number = true
              }
            _ => ()
          }
        }
      }
    }
    // Number 3 exists only in the note's table, not the numbered body.
    assert_true(styled_number, msg=view.id + ": rendered table label size")
  }
  assert_false(
    result.warnings.contains("DOCX footnote list labels are not rendered"),
  )
  assert_false(
    result.warnings.contains("DOCX endnote list labels are not rendered"),
  )
}

///|
test "DOCX note layout height follows large numbered label" {
  let small = docx_document_text(docx_note_label_fixture(20))
  let large = docx_document_text(docx_note_label_fixture(96))
  let mut small_height = 0.0
  let mut large_height = 0.0
  for line in docx_note_test_layout(small, "footnote", "1", 180.0) {
    small_height += line.height
  }
  for line in docx_note_test_layout(large, "footnote", "1", 180.0) {
    large_height += line.height
  }
  assert_true(large_height > small_height)
}

///|
test "DOCX Word note reference markers are replaced once in page and scroll" {
  let data = docx_note_label_fixture(48, markers=true)
  let document = docx_document_text(data)
  for kind in ["footnote", "endnote"] {
    let lines = docx_note_test_layout(document, kind, "1", 451.0)
    let text = StringBuilder()
    for line in lines {
      for item in line.items {
        text.write_string(item.text)
      }
    }
    // A real note marker is an id, not a second generated fallback '1. '.
    assert_false(text.to_string().has_prefix("1. "))
    assert_true(
      text.to_string().contains(if kind == "footnote" { "(2)" } else { "(4)" }),
    )
  }
  let result = convert(data, views="both")
  let bdf = @core.open_single(result.bdf)
  for view in bdf.manifest.views {
    let text = StringBuilder()
    for run in @core.decode_text_index(bdf.part(view.text_index.unwrap())) {
      text.write_string(run.text)
    }
    assert_true(text.to_string().contains("FOOT"), msg=view.id)
    assert_true(text.to_string().contains("END"), msg=view.id)
  }
}

///|
test "DOCX large note labels reserve space before reference line" {
  let result = convert(
    docx_note_label_fixture(96, padding=7, short_page=true),
    views="pages",
  )
  assert_true(result.pages > 1)
  let bdf = @core.open_single(result.bdf)
  let mut checked = false
  for view in bdf.manifest.views {
    for page in view.pages {
      for layer in page.layers {
        if layer.role != "body" {
          continue
        }
        let resources = @core.decode_object_resources(bdf.part(layer.object))
        let commands = @render.compile_object(resources.object)
        let mut size = 0.0
        let mut reference_bottom = -1.0
        let mut note_top = 100000.0
        let mut has_foot = false
        for command in commands {
          match command {
            @render.Font(_, value) => size = value
            @render.FillText(value, _, y, _) => {
              if value.contains("REFERENCE") {
                reference_bottom = y + size * 0.2
              }
              if value.contains("FOOT") {
                has_foot = true
              }
              if reference_bottom >= 0.0 && size == 48.0 {
                note_top = Double::min(note_top, y - size)
              }
            }
            _ => ()
          }
        }
        if has_foot {
          assert_true(
            reference_bottom >= 0.0,
            msg="reference and note stay together",
          )
          assert_true(note_top < 100000.0, msg="large note label is drawn")
          assert_true(
            reference_bottom <= note_top,
            msg="body reference must not overlap note label",
          )
          checked = true
        }
      }
    }
  }
  assert_true(checked)
}

///|
test "DOCX notes share abstract counters in first reference order and start override once" {
  let ns = " xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\">"
  let refs = "<w:r><w:footnoteReference w:id=\"1\"/></w:r>"
  let direct = "<w:numPr><w:numId w:val=\"1\"/></w:numPr>"
  let alias = "<w:numPr><w:numId w:val=\"2\"/></w:numPr>"
  let first = docx_note_label_paragraph("CONTAINER", direct).replace(
    old="</w:p>",
    new=refs + "</w:p>",
  )
  let second = docx_note_label_paragraph("REPEATED", alias).replace(
    old="</w:p>",
    new=refs + "</w:p>",
  )
  let third = docx_note_label_paragraph("NEXT", direct).replace(
    old="</w:p>",
    new="<w:r><w:footnoteReference w:id=\"2\"/></w:r></w:p>",
  )
  let numbering = "<w:numbering" +
    ns +
    "<w:abstractNum w:abstractNumId=\"0\"><w:lvl w:ilvl=\"0\"><w:start w:val=\"1\"/><w:numFmt w:val=\"decimal\"/><w:lvlText w:val=\"(%1)\"/></w:lvl></w:abstractNum><w:num w:numId=\"1\"><w:abstractNumId w:val=\"0\"/></w:num><w:num w:numId=\"2\"><w:abstractNumId w:val=\"0\"/><w:lvlOverride w:ilvl=\"0\"><w:startOverride w:val=\"7\"/></w:lvlOverride></w:num></w:numbering>"
  let notes = "<w:footnotes" +
    ns +
    "<w:footnote w:id=\"1\">" +
    docx_note_label_paragraph("FIRSTNOTE", alias) +
    "</w:footnote><w:footnote w:id=\"2\">" +
    docx_note_label_paragraph("SECONDNOTE", direct) +
    "</w:footnote></w:footnotes>"
  let rels = "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"n\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering\" Target=\"numbering.xml\"/><Relationship Id=\"f\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/footnotes\" Target=\"footnotes.xml\"/></Relationships>"
  let prelude = docx_note_label_paragraph("PRELUDE", direct)
  let data = docx_test_docx(
    prelude + first + second + third,
    DOCX_TEST_SECTION,
    [
      ("word/_rels/document.xml.rels", @utf8.encode(rels)),
      ("word/numbering.xml", @utf8.encode(numbering)),
      ("word/footnotes.xml", @utf8.encode(notes)),
    ],
  )
  let document = docx_document_text(data)
  assert_eq(document.note_order, [("footnote", "1"), ("footnote", "2")])
  assert_eq(document.paragraphs[0].items[0].text, "(1)")
  assert_eq(document.paragraphs[1].items[0].text, "(8)")
  assert_eq(document.paragraphs[2].items[0].text, "(9)")
  assert_eq(document.paragraphs[3].items[0].text, "(11)")
  let first_text = StringBuilder()
  for line in docx_note_test_layout(document, "footnote", "1", 451.0) {
    for item in line.items {
      first_text.write_string(item.text)
    }
  }
  assert_true(first_text.to_string().contains("(7)"))
  let second_text = StringBuilder()
  for line in docx_note_test_layout(document, "footnote", "2", 451.0) {
    for item in line.items {
      second_text.write_string(item.text)
    }
  }
  assert_true(second_text.to_string().contains("(10)"))
  let result = convert(data, views="both")
  let bdf = @core.open_single(result.bdf)
  for view in bdf.manifest.views {
    let text = StringBuilder()
    for run in @core.decode_text_index(bdf.part(view.text_index.unwrap())) {
      text.write_string(run.text)
    }
    for
      required in [
        "(7)", "(8)", "(9)", "(10)", "(11)", "FIRSTNOTE", "SECONDNOTE",
      ] {
      assert_true(
        text.to_string().contains(required),
        msg=view.id + ": " + required,
      )
    }
    assert_false(text.to_string().contains("(12)"))
  }
}

///|
test "note stays once on referring page across trailing page break" {
  let rels = "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"f\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/footnotes\" Target=\"footnotes.xml\"/></Relationships>"
  let notes = "<w:footnotes xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:footnote w:id=\"1\"><w:p><w:r><w:t>UNIQUEFOOT</w:t></w:r></w:p></w:footnote></w:footnotes>"
  let body = "<w:p><w:r><w:t>BODY</w:t><w:footnoteReference w:id=\"1\"/><w:br w:type=\"page\"/></w:r></w:p><w:p><w:r><w:t>SECOND</w:t></w:r></w:p>"
  let data = docx_test_docx(body, DOCX_TEST_SECTION, [
    ("word/_rels/document.xml.rels", @utf8.encode(rels)),
    ("word/footnotes.xml", @utf8.encode(notes)),
  ])
  let result = convert(data, views="pages")
  let bdf = @core.open_single(result.bdf)
  let mut count = 0
  let mut note_page = -1
  let mut body_page = -2
  let mut second_page = -3
  for view in bdf.manifest.views {
    for page_index, page in view.pages {
      for layer in page.layers {
        let resources = @core.decode_object_resources(bdf.part(layer.object))
        for command in @render.compile_object(resources.object) {
          match command {
            @render.FillText(text, _, _, _) => {
              if text.contains("UNIQUEFOOT") {
                count += 1
                note_page = page_index
              }
              if text.contains("BODY") { body_page = page_index }
              if text.contains("SECOND") { second_page = page_index }
            }
            _ => ()
          }
        }
      }
    }
  }
  assert_eq(count, 1)
  assert_eq(note_page, body_page)
  assert_true(second_page > note_page)
}

///|
test "review note reference after internal page break" {
  let rels = "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"f\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/footnotes\" Target=\"footnotes.xml\"/></Relationships>"
  let notes = "<w:footnotes xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:footnote w:id=\"1\"><w:p><w:r><w:t>UNIQUEFOOT</w:t></w:r></w:p></w:footnote></w:footnotes>"
  let body = "<w:p><w:r><w:t>FIRST</w:t><w:br w:type=\"page\"/><w:t>BODY</w:t><w:footnoteReference w:id=\"1\"/></w:r></w:p><w:p><w:r><w:t>SECOND</w:t></w:r></w:p>"
  let data = docx_test_docx(body, DOCX_TEST_SECTION, [
    ("word/_rels/document.xml.rels", @utf8.encode(rels)),
    ("word/footnotes.xml", @utf8.encode(notes)),
  ])
  let result = convert(data, views="pages")
  let bdf = @core.open_single(result.bdf)
  let mut count = 0
  let mut note_page = -1
  let mut body_page = -2
  let mut second_page = -3
  for view in bdf.manifest.views {
    for page_index, page in view.pages {
      for layer in page.layers {
        let resources = @core.decode_object_resources(bdf.part(layer.object))
        for command in @render.compile_object(resources.object) {
          match command {
            @render.FillText(text, _, _, _) => {
              if text.contains("UNIQUEFOOT") {
                count += 1
                note_page = page_index
              }
              if text.contains("BODY") { body_page = page_index }
              if text.contains("SECOND") { second_page = page_index }
            }
            _ => ()
          }
        }
      }
    }
  }
  assert_eq(count, 1)
  assert_eq(note_page, body_page)
  assert_true(second_page >= body_page)
}

///|
test "note reference follows natural pagination within one paragraph" {
  let rels = "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"f\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/footnotes\" Target=\"footnotes.xml\"/></Relationships>"
  let notes = "<w:footnotes xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:footnote w:id=\"1\"><w:p><w:r><w:t>UNIQUEFOOT</w:t></w:r></w:p></w:footnote></w:footnotes>"
  let body_xml = StringBuilder()
  body_xml.write_string("<w:p><w:r>")
  for _ in 0..<100 {
    body_xml.write_string("<w:t>FILLER</w:t><w:br/>")
  }
  body_xml.write_string("<w:t>BODY</w:t><w:footnoteReference w:id=\"1\"/></w:r></w:p><w:p><w:r><w:t>SECOND</w:t></w:r></w:p>")
  let body = body_xml.to_string()
  let data = docx_test_docx(body, DOCX_TEST_SECTION, [
    ("word/_rels/document.xml.rels", @utf8.encode(rels)),
    ("word/footnotes.xml", @utf8.encode(notes)),
  ])
  let result = convert(data, views="pages")
  let bdf = @core.open_single(result.bdf)
  let mut count = 0
  let mut note_page = -1
  let mut body_page = -2
  let mut second_page = -3
  for view in bdf.manifest.views {
    for page_index, page in view.pages {
      for layer in page.layers {
        let resources = @core.decode_object_resources(bdf.part(layer.object))
        for command in @render.compile_object(resources.object) {
          match command {
            @render.FillText(text, _, _, _) => {
              if text.contains("UNIQUEFOOT") {
                count += 1
                note_page = page_index
              }
              if text.contains("BODY") { body_page = page_index }
              if text.contains("SECOND") { second_page = page_index }
            }
            _ => ()
          }
        }
      }
    }
  }
  assert_true(body_page > 0)
  assert_eq(count, 1)
  assert_eq(note_page, body_page)
  assert_true(second_page >= body_page)
}
