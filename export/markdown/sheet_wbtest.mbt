///|
fn markdown_sheet_fixture(
  reference~ : Bool = false,
  complete_label~ : String? = None,
  drawn_label~ : String = "docs",
) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let first = @core.ObjectBuilder::new()
  let font = first.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 0,
  })
  first.font(font, 10.0F)
  first.mark(@core.MARK_CELL, "A1 col")
  first.fill_text("Name", 10.0F, 20.0F, 30.0F)
  first.mark(@core.MARK_CELL, "A2")
  first.fill_text("Alice", 10.0F, 50.0F, 30.0F)
  first.mark(@core.MARK_END, "")
  first.mark(@core.MARK_PARAGRAPH, "")
  first.fill_text("Note outside", 10.0F, 80.0F, 60.0F)
  first.mark(@core.MARK_END, "")
  let a = writer.add_part("obj", first.encode())
  let second = @core.ObjectBuilder::new()
  let second_font = second.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 0,
  })
  second.font(second_font, 10.0F)
  second.mark(@core.MARK_CELL, "B1 col")
  second.fill_text("Site", 10.0F, 20.0F, 30.0F)
  second.mark(@core.MARK_CELL, "B2")
  if complete_label is Some(value) {
    second.cell_value(value)
  }
  second.fill_text(drawn_label, 10.0F, 50.0F, 30.0F)
  second.link(10.0F, 40.0F, 30.0F, 20.0F, "https://example.com/")
  second.mark(@core.MARK_CELL, "B3")
  second.fill_text("local", 10.0F, 75.0F, 30.0F)
  second.link(10.0F, 65.0F, 30.0F, 20.0F, "#page=2")
  // A duplicate outside the tile does not contribute its text.
  second.mark(@core.MARK_CELL, "A2")
  second.fill_text("ghost", 120.0F, 50.0F, 30.0F)
  second.mark(@core.MARK_END, "")
  let b = writer.add_part("obj", second.encode())
  let view : Map[String, Json] = {
    "id": Json::string("sheet"),
    "kind": Json::string("sheet"),
    "title": Json::string("Sales"),
    "tile": Json::number(100),
  }
  if reference {
    let index : Array[Byte] = []
    for (x, hash) in [(0, a), (1, b)] {
      index.push(x.to_byte())
      for _ in 0..<7 {
        index.push(b'\x00')
      }
      for i in 0..<16 {
        let value = @string.parse_int(hash[i * 2:i * 2 + 2].to_owned(), base=16)
        index.push(value.to_byte())
      }
    }
    view["tilesRef"] = Json::string(
      writer.add_part("tile", Bytes::from_array(index)),
    )
  } else {
    view["tiles"] = Json::object({
      "0,0": Json::string(a),
      "1,0": Json::string(b),
    })
  }
  writer.add_view(Json::object(view))
  writer.write_single()
}

///|
test "markdown sheet export combines tiles into a linked table" {
  let result = write_bytes(markdown_sheet_fixture(), MarkdownOptions::new())
  assert_eq(
    result.markdown,
    "| Name | Site |\n|---|---|\n| Alice | [docs](https://example.com/) |\n|  | local |\n\nNote outside\n",
  )
  assert_false(result.markdown.contains("ghost"))
  let reference = write_bytes(
    markdown_sheet_fixture(reference=true),
    MarkdownOptions::new(),
  )
  assert_eq(reference.markdown, result.markdown)
  let internal = write_bytes(markdown_sheet_fixture(), {
    ..MarkdownOptions::new(),
    internal_links: true,
  })
  assert_true(internal.markdown.contains("[local](#page=2)"))
}

///|
test "markdown sheet grid adds a header and bounds sparse output" {
  let data : Array[MarkdownSheetCell] = [
    { row: 10, col: 1, cols: 1, scope: None, text: "value", },
    { row: 30, col: 2, cols: 1, scope: None, text: "last", },
  ]
  assert_eq(
    markdown_sheet_grid(data),
    Some("| | |\n|---|---|\n| value |  |\n|  | last |"),
  )
  let wide : Array[MarkdownSheetCell] = [
    { row: 0, col: 0, cols: 20000, scope: None, text: "wide", },
  ]
  assert_true(markdown_sheet_grid(wide) is None)
  let many : Array[MarkdownSheetCell] = []
  for row in 0..<201 {
    many.push({ row, col: 0, cols: 10000, scope: None, text: "x", })
  }
  assert_true(markdown_sheet_grid(many) is None)
}

///|
test "markdown exports the upstream XLSX sheet cells and links" {
  let input = @base64.decode(SHEET_UPSTREAM_BDF[:])
  let result = write_bytes(input, MarkdownOptions::new())
  assert_eq(result.views, 2)
  for
    text in [
      "# Sales", "# Big", "North ノース", "125,000", "131,250.50", "[example.com](https://example.com/)",
    ] {
    assert_true(SHEET_UPSTREAM_MARKDOWN.contains(text), msg="upstream " + text)
    assert_true(
      result.markdown.contains(text),
      msg="export " +
        text +
        "\n" +
        result.markdown[:Int32::min(1800, result.markdown.length())].to_owned(),
    )
  }
  let row = "| North ノース | 125,000 | 131,250.50 | 5.0% | 2026-03-31 | TRUE |"
  assert_true(SHEET_UPSTREAM_MARKDOWN.contains(row))
  assert_true(result.markdown.contains(row), msg=row)
  assert_eq(
    result.markdown.split("flows across the tile boundary").to_array().length(),
    2,
  )
}

///|
test "markdown sheet export falls back with a warning for excessive width" {
  let writer = @core.DocumentWriter::new()
  let obj = @core.ObjectBuilder::new()
  obj.mark(@core.MARK_CELL, "A1:ZZZZ1")
  obj.fill_text("wide value", 10.0F, 20.0F, 40.0F)
  obj.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", obj.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("sheet"),
      "kind": Json::string("sheet"),
      "tiles": Json::object({ "0,0": Json::string(hash) }),
    }),
  )
  let result = write_bytes(writer.write_single(), MarkdownOptions::new())
  assert_true(result.markdown.contains("wide value"))
  assert_true(result.warnings.contains("sheet table exceeds output limits"))
}

///|
test "markdown sheet without tile structure retains its text index" {
  let writer = @core.DocumentWriter::new()
  let encoded = @core.encode_text_index([
    { a: 0, b: 0, ordinal: 0, separator: 0, text: "plain index", },
  ])
  let hash = writer.add_part("idx", encoded)
  writer.add_view(
    Json::object({
      "id": Json::string("sheet"),
      "kind": Json::string("sheet"),
      "textIndex": Json::string(hash),
    }),
  )
  let result = write_bytes(writer.write_single(), MarkdownOptions::new())
  assert_eq(result.markdown, "plain index\n")
  assert_eq(result.warnings, [])
}

///|
test "markdown sheet complete matching label retains hyperlink" {
  let legacy = write_bytes(markdown_sheet_fixture(), MarkdownOptions::new())
  let complete = write_bytes(
    markdown_sheet_fixture(complete_label=Some("docs")),
    MarkdownOptions::new(),
  )
  assert_eq(complete.markdown, legacy.markdown)
  assert_true(complete.markdown.contains("[docs](https://example.com/)"))
}

///|
test "markdown sheet differing complete label cannot be replaced by hyperlink" {
  let complete = write_bytes(
    markdown_sheet_fixture(complete_label=Some("docs\ncomplete <value>")),
    MarkdownOptions::new(),
  )
  assert_false(complete.markdown.contains("[docs](https://example.com/)"))
  assert_true(complete.markdown.contains("docs<br>complete \\<value\\>"))
  let empty = write_bytes(
    markdown_sheet_fixture(complete_label=Some("")),
    MarkdownOptions::new(),
  )
  assert_false(empty.markdown.contains("docs"))
}

///|
fn unreadable_sheet_tile_fixture(
  missing : Bool,
  cached~ : Bool,
  reference~ : Bool = false,
) -> (Bytes, String) raise {
  let writer = @core.DocumentWriter::new()
  let object = if missing {
    "0123456789abcdef0123456789abcdef"
  } else {
    writer.add_part("obj", b"invalid object")
  }
  let view : Map[String, Json] = {
    "id": Json::string("sheet"),
    "kind": Json::string("sheet"),
  }
  if reference {
    let tile : Array[Byte] = [ for _ in 0..<8 => b'\x00' ]
    for i in 0..<16 {
      let value = @string.parse_int(object[i * 2:i * 2 + 2], radix=16)
      tile.push(value.to_byte())
    }
    view["tilesRef"] = Json::string(
      writer.add_part("tile", Bytes::from_array(tile)),
    )
  } else {
    view["tiles"] = Json::object({ "0,0": Json::string(object) })
  }
  if cached {
    let text = @core.encode_text_index([
      { a: 0, b: 0, ordinal: 0, separator: 0, text: "Cached partial text", },
    ])
    view["textIndex"] = Json::string(writer.add_part("idx", text))
  }
  writer.add_view(Json::object(view))
  (writer.write_single(), object)
}

///|
test "missing or invalid inline sheet tiles fail even with a text index" {
  for missing in [true, false] {
    for cached in [true, false] {
      let (data, object) = unreadable_sheet_tile_fixture(missing, cached~)
      let diagnostic = try {
        ignore(write_bytes(data, MarkdownOptions::new()))
        None
      } catch {
        MarkdownError(message) => Some(message)
        error => Some(error.to_string())
      }
      assert_eq(
        diagnostic,
        Some("markdownbdf: object " + object + " missing or invalid"),
        msg="missing=\{missing}, cached=\{cached}",
      )
    }
  }
}

///|
test "a referenced sheet tile still uses the text index fallback" {
  for missing in [true, false] {
    let (data, _) = unreadable_sheet_tile_fixture(
      missing,
      cached=true,
      reference=true,
    )
    let result = write_bytes(data, MarkdownOptions::new())
    assert_eq(result.markdown, "Cached partial text\n")
    assert_eq(result.warnings, ["sheet tile object could not be read"])
  }
}

///|
test "worksheet grid cells keep literal text, links and complete values" {
  for complete in [None, Some("!SameSame\n8. Step | text\n● Done"), Some("Canonical | &#33;\r\nNext"), Some("")] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_CELL, "A1 col")
    body.fill_text("Names", 20, 30, 34)
    body.mark(@core.MARK_CELL, "B1 col")
    body.fill_text("Status", 140, 30, 34)
    body.mark(@core.MARK_CELL, "A2")
    if complete is Some(value) {
      body.cell_value(value)
    }
    body.fill_text("!", 20, 63, 5)
    body.mark(@core.MARK_WRAP, "")
    body.fill_text("Same", 30, 63, 35)
    body.link(29, 54, 35, 16, "https://example.com/a)b|c")
    body.mark(@core.MARK_WRAP, "")
    body.fill_text("Same", 76, 63, 35)
    body.link(75, 54, 35, 16, "https://example.com/a\\(b?q=&copy;")
    body.mark(@core.MARK_WRAP, "")
    body.fill_text("\n8. Step | text\n● Done", 113, 63, 20)
    body.mark(@core.MARK_CELL, "B2")
    body.fill_text("Ready", 140, 63, 40)
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("After", 20, 128, 30)
    let object = writer.add_part("obj", body.encode())
    writer.add_view(Json::object({
      "id": Json::string("sheet"),
      "kind": Json::string("sheet"),
      "tiles": Json::object({ "0,0": Json::string(object) }),
    }))
    let result = write_bytes(writer.write_single(), MarkdownOptions::new())
    let cell = match complete {
      Some("") => ""
      Some("Canonical | &#33;\r\nNext") => "Canonical \\| &amp;#33;<br>Next"
      _ =>
        "&#33;[Same](<https://example.com/a)b%7Cc>)[Same](<https://example.com/a%5C(b?q=&amp;copy;>)" +
        "<br>8. Step \\| text<br>● Done"
    }
    assert_eq(
      result.markdown,
      "| Names | Status |\n|---|---|\n| " + cell + " | Ready |\n\nAfter\n",
    )
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
}

///|
test "worksheet complete label with outer whitespace keeps its matching link" {
  for (leading, trailing) in [(" ", ""), ("", " "), (" ", " "), ("\t", "\t")] {
    let label = leading + "docs" + trailing
    for reference in [false, true] {
      let input = markdown_sheet_fixture(
        reference~,
        complete_label=Some(label),
        drawn_label=label,
      )
      let result = write_bytes(input, MarkdownOptions::new())
      let cell = leading + "[docs](https://example.com/)" + trailing
      assert_true(result.markdown.contains("| Alice | " + cell + " |"))
      let mismatch = write_bytes(
        markdown_sheet_fixture(reference~, complete_label=Some(label)),
        MarkdownOptions::new(),
      )
      assert_false(mismatch.markdown.contains("[docs](https://example.com/)"))
    }
  }
}
