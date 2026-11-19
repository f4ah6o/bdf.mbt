///|
test "explicit root list uses its independent drawn markers exactly once" {
  for (kind, markers, expected) in [
    ("ordered", ["4.", "5."], "4. First topic\n5. Second topic\n"),
    ("bullet", ["•", "•"], "- First topic\n- Second topic\n"),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_LIST, kind)
    for i, topic in ["First topic", "Second topic"] {
      let y : Float = 20 + Float::from_int(i) * 20
      body.mark(@core.MARK_LIST_ITEM, "")
      body.fill_text(markers[i], 12, y, 12)
      body.mark(@core.MARK_LINE, "")
      body.fill_text(topic, 40, y, 60)
    }
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [hash]),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, expected)
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
}

///|
test "unproven root list markers retain literal numbers and punctuation" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_LIST, "ordered")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("3", 10, 30, 8)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("participants", 42, 30, 51)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("6. begins this sentence", 10, 50, 92)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("7.", 10, 70, 10)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("different painted line", 42, 80, 71)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("8.", 10, 100, 10)
  body.link(10, 89, 15, 16, "https://example.com/numeral")
  body.mark(@core.MARK_LINE, "")
  body.fill_text("linked numeral", 42, 100, 71)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "1. 3 participants\n\n1. 6. begins this sentence\n\n1. 7. different painted line\n\n" +
    "1. [8.](https://example.com/numeral) linked numeral\n",
  )
}

///|
test "a marked root list preserves linked emphasis, continuations and nested items" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  let italic = body.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 1,
  })
  body.mark(@core.MARK_LIST, "ordered")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("9)", 10, 20, 12)
  body.mark(@core.MARK_LINE, "")
  body.font(italic, 10)
  body.fill_text("Read this", 35, 20, 36)
  body.link(35, 9, 40, 16, "https://example.com/topic")
  body.mark(@core.MARK_LINE, "")
  body.font(0, 10)
  body.fill_text("carefully", 35, 38, 40)
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Continuation", 35, 55, 60)
  body.mark(@core.MARK_LIST, "bullet")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("•", 34, 75, 8)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("Nested", 50, 75, 27)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("10.", 10, 96, 14)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("Next", 35, 96, 20)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "9. [*Read this*](https://example.com/topic) carefully\n\n" +
    "   Continuation\n   - Nested\n10. Next\n",
  )
}

///|
test "a structured list keeps marker-like item text and a linked numeral" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_LIST, "ordered")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("4.", 12, 20, 12)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("First topic", 42, 20, 60)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("2026.\tReport title", 12, 40, 75)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("6.", 12, 60, 12)
  body.mark(@core.MARK_WRAP, "")
  body.fill_text(" without a marker boundary", 42, 60, 82)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("7.", 12, 80, 12)
  body.link(11, 70, 17, 16, "https://example.com/a)b%7Cc")
  body.mark(@core.MARK_LINE, "")
  body.fill_text("is linked prose", 42, 80, 67)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "4. First topic\n5. 2026\\.\tReport title\n6. 6\\. without a marker boundary\n" +
    "7. [7.](<https://example.com/a)b%7Cc>) is linked prose\n",
  )
}

///|
test "root lists retain authored gaps, restarts and out-of-range markers" {
  for (markers, empty_middle, expected) in [
    (["4.", "8.", "9."], false, "1. 4. First\n\n1. 8. Middle\n\n1. 9. Last\n"),
    (["7.", "1.", "2."], false, "1. 7. First\n\n1. 1. Middle\n\n1. 2. Last\n"),
    (["4.", "", "6."], true, "1. 4. First\n\n1. 6. Last\n"),
    (["4.", "2026.", "6."], false, "1. 4. First\n\n1. 2026. Middle\n\n1. 6. Last\n"),
    (["9999.", "10000.", ""], false, "1. 9999. First\n\n1. 10000. Middle\n\n1. Last\n"),
    (["000000004.", "5.", "6."], false, "1. 000000004. First\n\n1. 5. Middle\n\n1. 6. Last\n"),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_LIST, "ordered")
    for i, label in ["First", "Middle", "Last"] {
      let y : Float = 20 + Float::from_int(i) * 23
      body.mark(@core.MARK_LIST_ITEM, "")
      if i == 1 && empty_middle {
        continue
      }
      if markers[i] != "" {
        body.fill_text(markers[i], 12, y, 28)
        body.mark(@core.MARK_LINE, "")
      }
      body.fill_text(label, 55, y, 55)
    }
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [hash]),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, expected)
  }
}

///|
test "root bullet lists retain checklist state and literal numeric signs" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_LIST, "bullet")
  for i, (marker, label) in [
    ("•", "Overview"),
    ("☐", "Pending"),
    ("☑", "Done"),
    ("✓", "Checked"),
    ("–", "14 °C"),
  ] {
    let y : Float = 20 + Float::from_int(i) * 20
    body.mark(@core.MARK_LIST_ITEM, "")
    body.fill_text(marker, 12, y, 12)
    body.mark(@core.MARK_LINE, "")
    body.fill_text(label, 42, y, 45)
  }
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "- Overview\n- ☐ Pending\n- ☑ Done\n- ✓ Checked\n- – 14 °C\n",
  )
}

///|
test "a nested ordered list starting above one survives a preceding paragraph" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_LIST, "ordered")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("4.", 12, 20, 10)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("Outer", 40, 20, 35)
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Continuation", 40, 40, 62)
  body.mark(@core.MARK_LIST, "ordered")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("8.", 38, 60, 12)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("Nested", 65, 60, 45)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Tail", 40, 80, 34)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("5.", 12, 100, 10)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("Sibling", 40, 100, 45)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "4. Outer\n\n   Continuation\n\n   8. Nested\n\n   Tail\n5. Sibling\n",
  )
}

///|
test "different drawn bullet glyphs remain distinct within one list" {
  for (marks, expected) in [
    (["○", "●"], "- ○ First\n\n- ● Second\n"),
    (["■", "□"], "- ■ First\n\n- □ Second\n"),
    (["•", "◦"], "- • First\n\n- ◦ Second\n"),
    (["●", "●"], "- ● First\n- ● Second\n"),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_LIST, "bullet")
    for index, label in ["First", "Second"] {
      let y : Float = 20 + Float::from_int(index) * 22
      body.mark(@core.MARK_LIST_ITEM, "")
      body.fill_text(marks[index], 12, y, 10)
      body.mark(@core.MARK_LINE, "")
      body.fill_text(label, 40, y, 35)
    }
    body.mark(@core.MARK_END, "")
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [object]),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, expected)
  }
}

///|
test "adjacent ordered sublists keep independently drawn restart numbers" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_LIST, "ordered")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("4.", 12, 20, 10)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("Outer", 40, 20, 35)
  for index, (number, label) in [("8.", "Eight"), ("3.", "Restart")] {
    let y : Float = 42 + Float::from_int(index) * 25
    body.mark(@core.MARK_LIST, "ordered")
    body.mark(@core.MARK_LIST_ITEM, "")
    body.fill_text(number, 38, y, 10)
    body.mark(@core.MARK_LINE, "")
    body.fill_text(label, 65, y, 35)
    body.mark(@core.MARK_END, "")
  }
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "1. 4. Outer 8. Eight 3. Restart\n")
}

///|
test "adjacent root lists retain their own numbers and glyphs" {
  for (kind, markers, expected) in [
    ("ordered", ["8.", "3."], "1. 8. First\n\n1. 3. Second\n"),
    ("bullet", ["○", "●"], "- ○ First\n\n- ● Second\n"),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    for i, label in ["First", "Second"] {
      let y : Float = 20 + Float::from_int(i) * 27
      body.mark(@core.MARK_LIST, kind)
      body.mark(@core.MARK_LIST_ITEM, "")
      body.fill_text(markers[i], 12, y, 14)
      body.mark(@core.MARK_LINE, "")
      body.fill_text(label, 40, y, 38)
      body.mark(@core.MARK_END, "")
    }
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [object]),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, expected)
  }
}

///|
test "an empty rendered block does not separate root lists with different starts" {
  for separator in ["paragraph", "heading", "figure", "list"] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    for i, (number, text) in [("8.", "Eight"), ("3.", "Three")] {
      if i == 1 {
        match separator {
          "paragraph" => {
            body.mark(@core.MARK_PARAGRAPH, "")
            body.fill_text(" ", 40, 48, 0)
          }
          "heading" => {
            body.mark(@core.MARK_HEADING, "2")
            body.fill_text("", 40, 48, 0)
          }
          "figure" => {
            body.mark(@core.MARK_FIGURE, "")
            body.mark(@core.MARK_END, "")
          }
          _ => {
            body.mark(@core.MARK_LIST, "bullet")
            body.mark(@core.MARK_LIST_ITEM, "")
            body.mark(@core.MARK_END, "")
          }
        }
      }
      let y : Float = 20 + Float::from_int(i) * 58
      body.mark(@core.MARK_LIST, "ordered")
      body.mark(@core.MARK_LIST_ITEM, "")
      body.fill_text(number, 12, y, 12)
      body.mark(@core.MARK_LINE, "")
      body.fill_text(text, 40, y, 40)
      body.mark(@core.MARK_END, "")
    }
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [object]), MarkdownOptions::new())
    assert_eq(result.markdown, "1. 8. Eight\n\n1. 3. Three\n")
  }
}

///|
test "protected drawn markers still distinguish mixed bullet glyphs" {
  for linked in [true, false] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    let italic = body.add_font({
      hash: None, family: "sans-serif", weight: 400, style: 1,
    })
    body.mark(@core.MARK_LIST, "bullet")
    body.mark(@core.MARK_LIST_ITEM, "")
    if !linked { body.font(italic, 10) }
    body.fill_text("○", 12, 20, 10)
    if linked { body.link(11, 10, 14, 15, "https://example.com/pending") }
    body.font(0, 10)
    body.mark(@core.MARK_LINE, "")
    body.fill_text("Pending", 40, 20, 58)
    body.mark(@core.MARK_LIST_ITEM, "")
    body.fill_text("●", 12, 43, 10)
    body.mark(@core.MARK_LINE, "")
    body.fill_text("Done", 40, 43, 35)
    body.mark(@core.MARK_END, "")
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [object]), MarkdownOptions::new())
    let pending = if linked { "[○](https://example.com/pending)" } else { "*○*" }
    assert_eq(result.markdown, "- " + pending + " Pending\n\n- ● Done\n")
  }
}

///|
test "a page or layer boundary does not erase an adjacent list restart" {
  for (separate_page, middle_text, bullet, expected) in [
    (false, "", false, "1. 8. Eight\n\n1. 3. Three\n"),
    (true, "", false, "1. 8. Eight\n\n1. 3. Three\n"),
    (false, "Between", false, "8. Eight\n\nBetween\n\n3. Three\n"),
    (false, "", true, "- ○ Pending\n\n- ● Done\n"),
    (true, "", true, "- ○ Pending\n\n- ● Done\n"),
    (false, "1.", false, "8. Eight\n\n1\\.\n\n3. Three\n"),
    (true, "1.\t", false, "8. Eight\n\n1\\.\n\n3. Three\n"),
    (false, "-", true, "- ○ Pending\n\n\\-\n\n- ● Done\n"),
    (true, "+", true, "- ○ Pending\n\n\\+\n\n- ● Done\n"),
  ] {
    let writer = @core.DocumentWriter::new()
    let hashes : Array[String] = []
    for (ordered_label, ordered_text, bullet_label, bullet_text) in [
      ("8.", "Eight", "○", "Pending"),
      ("3.", "Three", "●", "Done"),
    ] {
      let body = markdown_code_object()
      body.mark(@core.MARK_LIST, if bullet { "bullet" } else { "ordered" })
      body.mark(@core.MARK_LIST_ITEM, "")
      body.fill_text(if bullet { bullet_label } else { ordered_label }, 12, 45, 10)
      body.mark(@core.MARK_LINE, "")
      body.fill_text(if bullet { bullet_text } else { ordered_text }, 42, 45, 55)
      body.mark(@core.MARK_END, "")
      hashes.push(writer.add_part("obj", body.encode()))
    }
    let separator = markdown_code_object()
    separator.mark(@core.MARK_PARAGRAPH, "")
    separator.fill_text(middle_text, 24, 75, 45)
    separator.mark(@core.MARK_END, "")
    let middle = writer.add_part("obj", separator.encode())
    let page = fn(parts : Array[String]) {
      Json::object({
        "w": Json::number(210),
        "h": Json::number(180),
        "layers": Json::array(parts.map(hash => Json::object({
          "role": Json::string("body"),
          "obj": Json::string(hash),
        }))),
      })
    }
    let pages = if separate_page {
      [page([hashes[0]]), page([middle, hashes[1]])]
    } else {
      [page([hashes[0], middle, hashes[1]])]
    }
    writer.add_view(Json::object({
      "id": Json::string("main"),
      "kind": Json::string("fixed"),
      "pages": Json::array(pages),
    }))
    let result = write_bytes(writer.write_single(), MarkdownOptions::new())
    assert_eq(result.markdown, expected)
  }
}

///|
test "non-cell sheet lists keep numbers and glyphs across tile boundaries" {
  for (bullet, middle_text, placement, expected) in [
    (false, "", "middle", "1. 8. Eight\n\n1. 3. Three\n"),
    (true, "", "middle", "- ○ Pending\n\n- ● Done\n"),
    (false, "Between", "middle", "8. Eight\n\nBetween\n\n3. Three\n"),
    (false, "1.", "middle", "8. Eight\n\n1\\.\n\n3. Three\n"),
    (false, "123456789)", "middle", "8. Eight\n\n123456789\\)\n\n3. Three\n"),
    (false, "1234567890.", "middle", "8. Eight\n\n1234567890.\n\n3. Three\n"),
    (true, "-", "middle", "- ○ Pending\n\n\\-\n\n- ● Done\n"),
    (true, "+", "middle", "- ○ Pending\n\n\\+\n\n- ● Done\n"),
    (true, "-", "left", "- ○ Pending\n\n\\-\n\n- ● Done\n"),
    (true, "-", "right", "- ○ Pending\n\n\\-\n\n- ● Done\n"),
    (false, "1.", "left", "8. Eight\n\n1\\.\n\n3. Three\n"),
    (false, "1.", "right", "8. Eight\n\n1\\.\n\n3. Three\n"),
  ] {
    let writer = @core.DocumentWriter::new()
    let tile_parts : Array[String] = []
    for i, (number, label, glyph, status) in [
      ("8.", "Eight", "○", "Pending"),
      ("3.", "Three", "●", "Done"),
    ] {
      let body = markdown_code_object()
      if i == 0 {
        body.mark(@core.MARK_CELL, "A1 col")
        body.fill_text("Grid header", 12, 23, 58)
        body.mark(@core.MARK_END, "")
      }
      if i == 1 && placement == "right" {
        body.mark(@core.MARK_PARAGRAPH, "")
        body.fill_text(middle_text, 34, 40, 41)
        body.mark(@core.MARK_END, "")
      }
      body.mark(@core.MARK_LIST, if bullet { "bullet" } else { "ordered" })
      body.mark(@core.MARK_LIST_ITEM, "")
      body.fill_text(if bullet { glyph } else { number }, 12, 60, 15)
      body.mark(@core.MARK_LINE, "")
      body.fill_text(if bullet { status } else { label }, 45, 60, 62)
      body.mark(@core.MARK_END, "")
      if i == 0 && placement == "left" {
        body.mark(@core.MARK_PARAGRAPH, "")
        body.fill_text(middle_text, 34, 100, 41)
        body.mark(@core.MARK_END, "")
      }
      tile_parts.push(writer.add_part("obj", body.encode()))
    }
    let middle = markdown_code_object()
    middle.mark(@core.MARK_PARAGRAPH, "")
    middle.fill_text(if placement == "middle" { middle_text } else { "" }, 34, 44, 41)
    middle.mark(@core.MARK_END, "")
    let mid_tile = writer.add_part("obj", middle.encode())
    writer.add_view(Json::object({
      "id": Json::string("sheet"),
      "kind": Json::string("sheet"),
      "tile": Json::number(200),
      "tiles": Json::object({
        "0,0": Json::string(tile_parts[0]),
        "1,0": Json::string(mid_tile),
        "2,0": Json::string(tile_parts[1]),
      }),
    }))
    let result = write_bytes(writer.write_single(), MarkdownOptions::new())
    assert_eq(result.markdown, "| Grid header |\n|---|\n\n" + expected)
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
}

///|
test "bare prose between lists in a single layer is a paragraph" {
  for (kind, left_label, left_text, separator, right_label, right_text, expected) in [
    ("ordered", "8.", "Eight", "1.", "3.", "Three", "8. Eight\n\n1\\.\n\n3. Three\n"),
    ("bullet", "○", "Same task", "-", "●", "Same task", "- ○ Same task\n\n\\-\n\n- ● Same task\n"),
    ("bullet", "○", "Same task", "Visible note", "●", "Same task", "- ○ Same task\n\nVisible note\n\n- ● Same task\n"),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    for i, (label, text) in [(left_label, left_text), (right_label, right_text)] {
      let y : Float = 40 + Float::from_int(i) * 60
      if i == 1 {
        body.mark(@core.MARK_PARAGRAPH, "")
        body.fill_text(separator, 24, 70, 10)
        body.mark(@core.MARK_END, "")
      }
      body.mark(@core.MARK_LIST, kind)
      body.mark(@core.MARK_LIST_ITEM, "")
      body.fill_text(label, 12, y, 10)
      body.mark(@core.MARK_LINE, "")
      body.fill_text(text, 42, y, 55)
      body.mark(@core.MARK_END, "")
    }
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [hash]), MarkdownOptions::new())
    assert_eq(result.markdown, expected)
  }
}

///|
test "list items preserve a literal bang and adjacent same-label links" {
  for marked in [false, true] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    let italic = body.add_font({
      hash: None, family: "sans-serif", weight: 400, style: 1,
    })
    body.mark(@core.MARK_LIST, "ordered")
    body.mark(@core.MARK_LIST_ITEM, "")
    if marked {
      body.fill_text("8.", 12, 40, 12)
      body.mark(@core.MARK_LINE, "")
    }
    body.fill_text("!", 35, 40, 5)
    body.mark(@core.MARK_WRAP, "")
    body.font(italic, 10)
    body.fill_text("", 42, 40, 0)
    body.mark(@core.MARK_WRAP, "")
    body.font(0, 10)
    body.fill_text("Same", 47, 40, 25)
    body.link(46, 30, 30, 18, "https://example.com/a)b%7Cc")
    body.mark(@core.MARK_WRAP, "")
    body.fill_text("Same", 80, 40, 25)
    body.link(79, 30, 30, 18, "https://example.com/b\\(c?q=&copy;")
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("After", 20, 78, 35)
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [object]), MarkdownOptions::new())
    let marker = if marked { "8. " } else { "1. " }
    assert_eq(
      result.markdown,
      marker + "&#33;[Same](<https://example.com/a)b%7Cc>)[Same](<https://example.com/b%5C(c?q=&amp;copy;>)\n\nAfter\n",
    )
  }
}

///|
test "a singly quoted list keeps literal bangs and distinct link destinations" {
  for (kind, marker, prefix) in [
    ("ordered", "8.", "> 1. 8. "),
    ("bullet", "☑", "> - ☑ "),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_PARAGRAPH, "quote")
    body.fill_text("Introduction", 18, 24, 63)
    body.mark(@core.MARK_LIST, kind + " quote")
    body.mark(@core.MARK_LIST_ITEM, "")
    body.fill_text(marker, 18, 65, 12)
    body.mark(@core.MARK_LINE, "")
    body.fill_text("!", 42, 65, 6)
    body.mark(@core.MARK_WRAP, "")
    body.fill_text("Same", 53, 65, 27)
    body.link(52, 55, 28, 18, "https://example.com/a)b%7Cc")
    body.mark(@core.MARK_WRAP, "")
    body.fill_text("Same", 100, 65, 27)
    body.link(99, 55, 29, 18, "https://example.com/b\\(c?q=&copy;")
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("After", 18, 124, 33)
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [object]), MarkdownOptions::new())
    assert_eq(
      result.markdown,
      "> Introduction\n>\n" + prefix +
      "&#33;[Same](<https://example.com/a)b%7Cc>)[Same](<https://example.com/b%5C(c?q=&amp;copy;>)\n\nAfter\n",
    )
  }
}
