///|
fn csv_table_entry(
  id : String,
  hash : String,
  view : String,
  page : Int32,
  rows~ : Int32 = 5,
) -> Json {
  Json::object({
    "id": Json::string(id),
    "title": Json::string("Data [set]"),
    "part": Json::string(hash),
    "rows": Json::number(rows.to_double()),
    "columns": Json::array([
      Json::object({
        "name": Json::string("Value"),
        "type": Json::string("string"),
      }),
    ]),
    "view": Json::string(view),
    "page": Json::number(page.to_double()),
  })
}

///|
fn csv_related_part(writer : @core.DocumentWriter) -> String raise {
  let table : @parquet.Table = {
    columns: [{ name: "Value", kind: StringColumn, }],
    rows: [
      [StringValue("one, two")],
      [StringValue("quote \" and\r\nnext")],
      [StringValue("\u{0085}space")],
      [StringValue("\\.")],
      [Null],
    ],
  }
  writer.add_part("table", @parquet.encode(table))
}

///|
fn csv_data_figure(
  body : @core.ObjectBuilder,
  id : String,
  alt : String,
) -> Unit {
  body.mark(@core.MARK_FIGURE, alt)
  body.mark(@core.MARK_DATA, id)
  body.mark(@core.MARK_END, "")
}

///|
test "files mode writes related CSV once and places the link at each figure" {
  let writer = @core.DocumentWriter::new()
  let part = csv_related_part(writer)
  writer.add_table(csv_table_entry("data", part, "test", 1))
  writer.add_table(csv_table_entry("unused", part, "test", 1))
  let body = markdown_code_object()
  csv_data_figure(body, "data", "Data *figure*")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Between", 10, 30, 30)
  csv_data_figure(body, "data", "Second")
  // Go keeps a DATA figure only if it has alternative text, runs or images.
  csv_data_figure(body, "unused", "")
  let object = writer.add_part("obj", body.encode())
  let data = figure_alt_document(writer, [object])
  let result = write_bytes(data, { ..MarkdownOptions::new(), tables: "files", })
  let link = "[Data \\[set\\]: 5 rows × 1 columns](data.csv)"
  assert_eq(
    result.markdown,
    "*Data \\*figure\\**\n\n" +
    link +
    "\n\nBetween\n\n*Second*\n\n" +
    link +
    "\n",
  )
  assert_eq(result.tables, 1)
  assert_eq(result.files.length(), 1)
  assert_eq(result.files[0].name, "data.csv")
  assert_eq(
    result.files[0].bytes,
    @utf8.encode(
      "Value\n\"one, two\"\n\"quote \"\" and\r\nnext\"\n\"\u{0085}space\"\n\"\\.\"\n\n",
    ),
  )
  assert_eq(result.warnings, [])
  for mode in ["", "inline", "none"] {
    let result = write_bytes(data, { ..MarkdownOptions::new(), tables: mode, })
    assert_true(result.files.is_empty())
  }
}

///|
test "sheet CSV names are safe and unique and table diagnostics are scoped" {
  let writer = @core.DocumentWriter::new()
  let part = csv_related_part(writer)
  let invalid = writer.add_part("table", b"not parquet")
  let ids = [
    "TABLE", "table", "../escape](https://example.invalid/)", "NUL", "missing", "invalid",
  ]
  for id in ids {
    let hash = match id {
      "invalid" => invalid
      "missing" => "00000000000000000000000000000000"
      _ => part
    }
    writer.add_table(csv_table_entry(id, hash, "sheet", 0))
  }
  writer.add_table(csv_table_entry("other-view", invalid, "other", 0))
  writer.add_table(csv_table_entry("paged", invalid, "sheet", 1))
  writer.add_view(
    Json::object({ "id": Json::string("sheet"), "kind": Json::string("sheet") }),
  )
  let data = writer.write_single()
  let result = write_bytes(data, { ..MarkdownOptions::new(), tables: "files", })
  assert_eq(result.tables, 4)
  assert_eq(result.files.length(), 4)
  assert_eq(result.files[0].name, "TABLE.csv")
  let used : Map[String, Bool] = Map([])
  for file in result.files {
    let name = file.name.to_lower()
    assert_false(used.contains(name))
    used[name] = true
    assert_true(name.has_suffix(".csv"))
    assert_false(name.contains("/"))
    assert_false(name.contains("\\"))
    assert_false(name == "nul.csv")
    assert_true(result.markdown.contains("](" + file.name + ")"))
    assert_eq(file.bytes, result.files[0].bytes)
  }
  assert_eq(result.warnings, [
    "table missing: its part is missing", "table invalid: parquet: not a Parquet file",
  ])
  let none = write_bytes(data, { ..MarkdownOptions::new(), tables: "none", })
  assert_eq(none.tables, 0)
  assert_eq(none.files.length(), 0)
  assert_eq(none.warnings, [])
}

///|
test "related CSV uses Go scalar formatting and keeps attachment bytes" {
  let writer = @core.DocumentWriter::new()
  let table : @parquet.Table = {
    columns: [
      { name: "Numeric", kind: NumberColumn, },
      { name: "Boolean", kind: BooleanColumn, },
      { name: "Day", kind: DateColumn, },
      { name: "Timestamp", kind: DateTimeColumn, },
    ],
    rows: [
      [
        NumberValue(1000000),
        BooleanValue(true),
        DateValue(-1L),
        DateTimeValue(-120L),
      ],
      [
        NumberValue(0.0001),
        BooleanValue(false),
        DateValue(0L),
        DateTimeValue(1L),
      ],
      [NumberValue(0.00001), Null, Null, Null],
    ],
  }
  let part = writer.add_part("table", @parquet.encode(table))
  writer.add_table(csv_table_entry("typed", part, "test", 1))
  let body = markdown_code_object()
  csv_data_figure(body, "typed", "Numbers")
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(figure_alt_document(writer, [object]), {
    ..MarkdownOptions::new(),
    tables: "files",
  })
  assert_eq(result.files.length(), 1)
  assert_eq(result.files[0].name, "typed.csv")
  assert_eq(
    result.files[0].bytes,
    @utf8.encode(
      "Numeric,Boolean,Day,Timestamp\n1e+06,true,1969-12-31,1969-12-31T23:59:59.88Z\n0.0001,false,1970-01-01,1970-01-01T00:00:00.001Z\n1e-05,,,\n",
    ),
  )
  assert_eq(result.warnings, [])
}

///|
test "inline DATA shows up to 100 rows and attaches overflow CSV once" {
  for
    (count, id) in [
      (0, "data"),
      (100, "data"),
      (101, "data"),
      (101, "../unsafe"),
    ] {
    let writer = @core.DocumentWriter::new()
    let table : @parquet.Table = {
      columns: [{ name: "Value | label", kind: StringColumn, }],
      rows: [
        for index in 0..<count => {
          [StringValue("row-" + index.to_string() + "\nnext\r\nlast")]
        }
      ],
    }
    let part = writer.add_part("table", @parquet.encode(table))
    writer.add_table(csv_table_entry(id, part, "test", 1, rows=count))
    let body = markdown_code_object()
    csv_data_figure(body, id, "First")
    csv_data_figure(body, id, "Second")
    let hash = writer.add_part("obj", body.encode())
    let input = figure_alt_document(writer, [hash])
    for mode in ["", "inline"] {
      let result = write_bytes(input, {
        ..MarkdownOptions::new(),
        tables: mode,
      })
      assert_true(result.markdown.contains("| Value \\| label |\n|---|"))
      assert_false(result.markdown.contains("row-100"))
      if count > 0 {
        assert_true(result.markdown.contains("row-99<br>next<br>last"))
      }
      assert_eq(result.tables, if count > 100 { 3 } else { 2 })
      assert_eq(result.files.length(), if count > 100 { 1 } else { 0 })
      if count > 100 {
        let name = result.files[0].name
        if id == "data" {
          assert_eq(name, "data.csv")
        } else {
          assert_true(name.has_prefix("table-"))
          assert_true(name.has_suffix(".csv"))
          assert_false(name.contains("/"))
        }
        assert_true(
          @utf8.decode(result.files[0].bytes).contains("row-100\nnext\r\nlast"),
        )
        assert_eq(
          result.markdown.split("](" + name + ")").to_array().length(),
          3,
        )
      }
      assert_true(result.warnings.is_empty())
    }
  }
}

///|
test "nested related FIGURE uses outer content unless its alt hides it" {
  for outer_alt in ["", "Outer alt"] {
    let writer = @core.DocumentWriter::new()
    let part = csv_related_part(writer)
    writer.add_table(csv_table_entry("data", part, "test", 1))
    let body = markdown_code_object()
    body.mark(@core.MARK_FIGURE, outer_alt)
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("Outer text", 10, 20, 40)
    csv_data_figure(body, "data", "Inner figure")
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("After", 10, 50, 30)
    let hash = writer.add_part("obj", body.encode())
    let input = figure_alt_document(writer, [hash])
    let result = write_bytes(input, MarkdownOptions::new())
    if outer_alt == "" {
      assert_true(
        result.markdown.has_prefix(
          "Outer text\n\n*Inner figure*\n\n| Value |\n",
        ),
      )
      assert_eq(result.tables, 1)
    } else {
      assert_eq(result.markdown, "*Outer alt*\n\nAfter\n")
      assert_eq(result.tables, 0)
    }
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
}

///|
test "files DATA leaves unrelated drawn figure prose in place" {
  let writer = @core.DocumentWriter::new()
  let part = csv_related_part(writer)
  writer.add_table(csv_table_entry("data", part, "test", 1))
  let body = markdown_code_object()
  body.mark(@core.MARK_FIGURE, "")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Unrelated drawn prose", 10, 20, 45)
  body.mark(@core.MARK_END, "")
  csv_data_figure(body, "data", "Related")
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(figure_alt_document(writer, [object]), {
    ..MarkdownOptions::new(),
    tables: "files",
  })
  assert_eq(
    result.markdown,
    "Unrelated drawn prose\n\n*Related*\n\n[Data \\[set\\]: 5 rows × 1 columns](data.csv)\n",
  )
}

///|
test "files DATA places image and CSV together before later prose" {
  let writer = @core.DocumentWriter::new()
  let part = csv_related_part(writer)
  writer.add_table(csv_table_entry("data", part, "test", 1))
  let image_hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let body = markdown_code_object()
  let image = body.add_image(image_hash)
  body.mark(@core.MARK_FIGURE, "Chart alt")
  body.mark(@core.MARK_DATA, "data")
  body.image(image, 10, 10, 30, 30)
  body.image(image, 40, 10, 30, 30)
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Chart labels", 12, 44, 30)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Following paragraph", 16, 60, 45)
  let object = writer.add_part("obj", body.encode())
  let input = figure_alt_document(writer, [object])
  let link = "[Data \\[set\\]: 5 rows × 1 columns](data.csv)"
  for images in ["zip", "embed", "none"] {
    let result = write_bytes(input, {
      ..MarkdownOptions::new(),
      tables: "files",
      images,
    })
    let path = match images {
      "zip" => "images/" + image_hash[:16].to_owned() + ".png"
      "embed" => "data:image/png;base64,iVBORw0KGgo="
      _ => ""
    }
    let figure = if path == "" {
      "*Chart alt*"
    } else {
      "![Chart alt](" + path + ")\n\n![](" + path + ")"
    }
    assert_eq(
      result.markdown,
      figure + "\n\n" + link + "\n\nFollowing paragraph\n",
    )
    assert_eq(result.tables, 1)
    assert_eq(result.files.length(), if images == "zip" { 2 } else { 1 })
  }
}

///|
test "inline overflow keeps preview when CSV budget is exhausted" {
  let writer = @core.DocumentWriter::new()
  let table : @parquet.Table = {
    columns: [{ name: "Value", kind: IntegerColumn, }],
    rows: [
      for index in 0..<101 => [IntegerValue(index.to_int64())]
    ],
  }
  let part = writer.add_part("table", @parquet.encode(table))
  writer.add_table(csv_table_entry("data", part, "test", 1, rows=101))
  let files : Array[MarkdownFile] = []
  let warnings : Array[String] = []
  let state = RelatedTables::new(
    @core.open_single(writer.write_single()),
    files,
    warnings,
    false,
  )
  state.remaining = 0
  let blocks = state.blocks("data")
  assert_eq(blocks.length(), 2)
  assert_true(blocks[0].has_suffix("| 99 |"))
  assert_eq(blocks[1], "(100 of 101 rows)")
  assert_true(files.is_empty())
  assert_eq(warnings, ["table data: CSV output exceeds the byte limit"])
  assert_eq(state.count, 1)
}

///|
test "files DATA keeps drawn text through multiple unrelated FIGURE ancestors" {
  let writer = @core.DocumentWriter::new()
  let part = csv_related_part(writer)
  writer.add_table(csv_table_entry("data", part, "test", 1))
  let body = markdown_code_object()
  for _ in 0..<3 {
    body.mark(@core.MARK_FIGURE, "")
  }
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Unrelated drawn prose", 10, 20, 45)
  for _ in 0..<3 {
    body.mark(@core.MARK_END, "")
  }
  csv_data_figure(body, "data", "Related")
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(figure_alt_document(writer, [object]), {
    ..MarkdownOptions::new(),
    tables: "files",
  })
  assert_eq(
    result.markdown,
    "Unrelated drawn prose\n\n*Related*\n\n[Data \\[set\\]: 5 rows × 1 columns](data.csv)\n",
  )
}

///|
test "files DATA keeps nested images in order and hides them behind outer alt" {
  for outer_alt in ["", "Outer alt"] {
    let writer = @core.DocumentWriter::new()
    let part = csv_related_part(writer)
    writer.add_table(csv_table_entry("data", part, "test", 1))
    let image_hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
    let body = markdown_code_object()
    let image = body.add_image(image_hash)
    body.mark(@core.MARK_FIGURE, outer_alt)
    body.mark(@core.MARK_FIGURE, "Child alt")
    body.image(image, 15, 30, 20, 20)
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_END, "")
    csv_data_figure(body, "data", "Related")
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [object]), {
      ..MarkdownOptions::new(),
      tables: "files",
    })
    let first = if outer_alt == "" {
      "![Child alt](images/" + image_hash[:16].to_owned() + ".png)"
    } else {
      "*Outer alt*"
    }
    assert_eq(
      result.markdown,
      first +
      "\n\n*Related*\n\n[Data \\[set\\]: 5 rows × 1 columns](data.csv)\n",
    )
    assert_eq(result.images, if outer_alt == "" { 1 } else { 0 })
    assert_eq(result.files.length(), if outer_alt == "" { 2 } else { 1 })
  }
}

///|
test "files DATA uses Go whitespace to decide whether parent alt hides children" {
  let whitespace = [
    "", " ", "\t\n\u{000b}\u{000c}\r", "\u{0085}", "\u{00a0}", "\u{1680}", "\u{2000}",
    "\u{2001}", "\u{2002}", "\u{2003}", "\u{2004}", "\u{2005}", "\u{2006}", "\u{2007}",
    "\u{2008}", "\u{2009}", "\u{200a}", "\u{2028}", "\u{2029}", "\u{202f}", "\u{205f}",
    "\u{3000}",
  ]
  let alternatives = [
    // The BDF writer strips a leading BOM. Retain one after a space.
    (" \u{feff} ", "\u{feff}"),
    ("\u{200b}", "\u{200b}"),
    ("\u{180e}", "\u{180e}"),
    (" \u{0085}Outer alt\u{00a0} ", "Outer alt"),
  ]
  let cases = whitespace.map(raw => (raw, ""))
  cases.append(alternatives)
  for (outer_alt, expected) in cases {
    let writer = @core.DocumentWriter::new()
    let part = csv_related_part(writer)
    writer.add_table(csv_table_entry("child", part, "test", 1))
    writer.add_table(csv_table_entry("outer", part, "test", 1))
    let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
    let body = markdown_code_object()
    let image = body.add_image(hash)
    body.mark(@core.MARK_FIGURE, outer_alt)
    body.mark(@core.MARK_DATA, "outer")
    body.mark(@core.MARK_FIGURE, "")
    body.mark(@core.MARK_DATA, "child")
    body.image(image, 10, 20, 20, 20)
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("Child drawn text", 10, 45, 35)
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_END, "")
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [object]), {
      ..MarkdownOptions::new(),
      tables: "files",
    })
    let link_label = "[Data \\[set\\]: 5 rows × 1 columns]"
    let outer_link = link_label + "(outer.csv)"
    if expected == "" {
      assert_eq(
        result.markdown,
        "![](images/" +
        hash[:16].to_owned() +
        ".png)\n\nChild drawn text\n\n" +
        link_label +
        "(child.csv)\n\n" +
        outer_link +
        "\n",
        msg=outer_alt,
      )
      assert_eq(result.images, 1)
      assert_eq(result.tables, 2)
      assert_eq(result.files.length(), 3)
    } else {
      assert_eq(
        result.markdown,
        "*" + expected + "*\n\n" + outer_link + "\n",
        msg=outer_alt,
      )
      assert_eq(result.images, 0)
      assert_eq(result.tables, 1)
      assert_eq(result.files.length(), 1)
    }
  }
}

///|
test "files DATA trims figure image alt with the same Go whitespace rules" {
  let writer = @core.DocumentWriter::new()
  let part = csv_related_part(writer)
  writer.add_table(csv_table_entry("data", part, "test", 1))
  let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let body = markdown_code_object()
  let image = body.add_image(hash)
  body.mark(@core.MARK_FIGURE, "\u{0085}\u{00a0}Image alt\u{00a0}\u{0085}")
  body.mark(@core.MARK_DATA, "data")
  body.image(image, 10, 20, 20, 20)
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(figure_alt_document(writer, [object]), {
    ..MarkdownOptions::new(),
    tables: "files",
  })
  assert_true(result.markdown.has_prefix("![Image alt](images/"))
  assert_eq(result.images, 1)
  assert_eq(result.tables, 1)
}

///|
test "related list figure keeps its data and image inside the owning item" {
  let writer = @core.DocumentWriter::new()
  let data : @parquet.Table = {
    columns: [{ name: "Value", kind: StringColumn, }],
    rows: [[StringValue("one")]],
  }
  let part = writer.add_part("table", @parquet.encode(data))
  writer.add_table(csv_table_entry("data", part, "test", 1, rows=1))
  let image_hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let body = markdown_code_object()
  body.mark(@core.MARK_LIST, "bullet")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("First item", 10, 12, 26)
  body.mark(@core.MARK_FIGURE, "Associated")
  body.mark(@core.MARK_DATA, "data")
  let image = body.add_image(image_hash)
  body.image(image, 20, 20, 25, 25)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("Second item", 15, 40, 30)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("After", 10, 65, 29)
  let object = writer.add_part("obj", body.encode())
  let input = figure_alt_document(writer, [object])
  for mode in ["inline", "files"] {
    let result = write_bytes(input, { ..MarkdownOptions::new(), tables: mode, })
    let figure = "![Associated](images/" + image_hash[:16].to_owned() + ".png)"
    let related = if mode == "inline" {
      "| Value |<br>|---|<br>| one |"
    } else {
      "[Data \\[set\\]: 1 rows × 1 columns](data.csv)"
    }
    assert_eq(
      result.markdown,
      "- First item\n\n  " +
      figure +
      "\n\n  " +
      related +
      "\n- Second item\n\nAfter\n",
    )
    assert_eq(result.tables, 1)
    assert_eq(result.images, 1)
    assert_eq(result.files.length(), if mode == "inline" { 1 } else { 2 })
  }
}

///|
test "related table preview keeps carriage returns inside cells and CSV values intact" {
  let writer = @core.DocumentWriter::new()
  let table : @parquet.Table = {
    columns: [{ name: "Value\rlabel", kind: StringColumn, }],
    rows: [[StringValue("one\rtwo\r\nthree\nfour")], [StringValue("next")]],
  }
  let part = writer.add_part("table", @parquet.encode(table))
  writer.add_table(csv_table_entry("data", part, "test", 1, rows=2))
  let body = markdown_code_object()
  csv_data_figure(body, "data", "Related")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("After", 20, 96, 30)
  let object = writer.add_part("obj", body.encode())
  let input = figure_alt_document(writer, [object])
  let result = write_bytes(input, MarkdownOptions::new())
  assert_eq(
    result.markdown,
    "*Related*\n\n| Value<br>label |\n|---|\n| one<br>two<br>three<br>four |\n| next |\n\nAfter\n",
  )
  assert_eq(result.tables, 1)
  assert_true(result.files.is_empty())
  assert_true(result.warnings.is_empty())
  let csv = write_bytes(input, { ..MarkdownOptions::new(), tables: "files" })
  assert_eq(csv.files.length(), 1)
  assert_eq(
    @utf8.decode(csv.files[0].bytes),
    "\"Value\rlabel\"\n\"one\rtwo\r\nthree\nfour\"\nnext\n",
  )
}

///|
test "headings in and after a related list figure are bold continuations" {
  for inside in [true, false] {
    let writer = @core.DocumentWriter::new()
    let table : @parquet.Table = {
      columns: [{ name: "Value", kind: StringColumn, }],
      rows: [[StringValue("one")]],
    }
    let part = writer.add_part("table", @parquet.encode(table))
    writer.add_table(csv_table_entry("data", part, "test", 1, rows=1))
    let body = markdown_code_object()
    body.mark(@core.MARK_LIST, "bullet")
    body.mark(@core.MARK_LIST_ITEM, "")
    body.fill_text("First item", 10, 12, 32)
    body.mark(@core.MARK_FIGURE, "")
    body.mark(@core.MARK_DATA, "data")
    if inside {
      body.mark(@core.MARK_HEADING, "2")
      body.fill_text("Figure heading", 10, 30, 35)
    } else {
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("Figure text", 10, 30, 35)
    }
    body.mark(@core.MARK_END, "")
    if !inside {
      body.mark(@core.MARK_HEADING, "2")
      body.fill_text("Continuation heading", 10, 45, 35)
    }
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_HEADING, "2")
    body.fill_text("Outside heading", 10, 60, 35)
    let object = writer.add_part("obj", body.encode())
    let input = figure_alt_document(writer, [object])
    for mode in ["inline", "files"] {
      let result = write_bytes(input, {
        ..MarkdownOptions::new(),
        tables: mode,
      })
      let related = if mode == "inline" {
        "| Value |<br>|---|<br>| one |"
      } else {
        "[Data \\[set\\]: 1 rows × 1 columns](data.csv)"
      }
      let contents = if inside {
        "**Figure heading**\n\n  " + related
      } else {
        "Figure text\n\n  " + related + "\n\n  **Continuation heading**"
      }
      assert_eq(
        result.markdown,
        "- First item\n\n  " + contents + "\n\n## Outside heading\n",
      )
      assert_eq(result.tables, 1)
    }
  }
}

///|
/// DuckDB uncompressed dictionary BYTE_ARRAY fixtures. Source rows alternate
/// bytes 0..39 and the same bytes with the last byte changed to 0x28.
fn csv_dictionary_binary_fixture(rows : Int32) -> Bytes raise {
  let encoded = if rows == 100 {
    "UEFSMRUEFbABFbABTBUEFQAAACgAAAAAAQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyAhIiMkJSYnKAAAAAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZGhscHR4fICEiIyQlJigVABWSARWSASwVyAEVBBUGFQYAAAMAAADIAQECQUREREREREREREREREREREREREREREREREQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAVQBwcAAAcHAAAHBwAAABAAgAABAAIAAAAUAAIAAACAAAgAQCAABAAIIAAgAAAgBUCGSw1ABgNZHVja2RiX3NjaGVtYRUCABUMJQIYA2JpbgAWyAEZHBkcJgAcFQwZFQQZGANiaW4VABbIARaIAxaIAybWASYIHBgoAAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8gISIjJCUmKBgoAAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8gISIjJCUmJxYAFgQYKAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZGhscHR4fICEiIyQlJigYKAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZGhscHR4fICEiIyQlJicREQAmkAMVXgAAFogDFsgBJggWiAMAKChEdWNrREIgdmVyc2lvbiB2MS40LjMgKGJ1aWxkIGQxZGM4OGY5NTApADUBAABQQVIx"
  } else {
    "UEFSMRUEFbABFbABTBUEFQAAACgAAAAAAQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyAhIiMkJSYnKAAAAAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZGhscHR4fICEiIyQlJigVABWSARWSASwVygEVBBUGFQYAAAMAAADKAQECQUREREREREREREREREREREREREREREREREQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAVQBwcAAAcHAAAHBwAAABAAgAABAAIAAAAUAAIAAACAAAgAQCAABAAIIAAgAAAgBUCGSw1ABgNZHVja2RiX3NjaGVtYRUCABUMJQIYA2JpbgAWygEZHBkcJgAcFQwZFQQZGANiaW4VABbKARaIAxaIAybWASYIHBgoAAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8gISIjJCUmKBgoAAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8gISIjJCUmJxYAFgQYKAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZGhscHR4fICEiIyQlJigYKAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZGhscHR4fICEiIyQlJicREQAmkAMVXgAAFogDFsoBJggWiAMAKChEdWNrREIgdmVyc2lvbiB2MS40LjMgKGJ1aWxkIGQxZGM4OGY5NTApADUBAABQQVIx"
  }
  @base64.decode(encoded)
}

///|
fn csv_dictionary_binary_expected(rows : Int32) -> Bytes {
  let prefix = "0x000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20212223242526"
  let text = StringBuilder()
  text.write_string("bin\n")
  for row in 0..<rows {
    text.write_string(prefix + (if row % 2 == 0 { "27\n" } else { "28\n" }))
  }
  @utf8.encode(text.to_string())
}

///|
test "dictionary related CSV attachment charges actual occurrences and preserves later files" {
  let writer = @core.DocumentWriter::new()
  let part = writer.add_part("table", csv_dictionary_binary_fixture(101))
  writer.add_table(csv_table_entry("data", part, "test", 1, rows=101))
  let small : @parquet.Table = {
    columns: [{ name: "k", kind: StringColumn, }],
    rows: [[StringValue("x")]],
  }
  let small_part = writer.add_part("table", @parquet.encode(small))
  writer.add_table(csv_table_entry("later", small_part, "test", 1, rows=1))
  let doc = @core.open_single(writer.write_single())
  let expected = csv_dictionary_binary_expected(101)
  assert_eq(expected.length(), 8387)
  for delta in [-1, 0, 3, 4] {
    let files : Array[MarkdownFile] = []
    let warnings : Array[String] = []
    let state = RelatedTables::new(doc, files, warnings, true)
    state.remaining = expected.length() + delta
    let data = state.blocks("data")
    assert_eq(state.blocks("data"), data)
    let later = state.blocks("later")
    assert_eq(state.blocks("later"), later)
    if delta < 0 {
      assert_true(data.is_empty())
      assert_false(later.is_empty())
      assert_eq(files.length(), 1)
      assert_eq(files[0].name, "later.csv")
      assert_eq(files[0].bytes, b"k\nx\n")
      assert_eq(warnings, ["table data: CSV output exceeds the byte limit"])
      assert_eq(state.remaining, expected.length() + delta - 4)
    } else {
      assert_false(data.is_empty())
      assert_eq(files[0].name, "data.csv")
      assert_eq(files[0].bytes, expected)
      if delta < 4 {
        assert_true(later.is_empty())
        assert_eq(files.length(), 1)
        assert_eq(warnings, ["table later: CSV output exceeds the byte limit"])
        assert_eq(state.remaining, delta)
      } else {
        assert_false(later.is_empty())
        assert_eq(files.length(), 2)
        assert_eq(files[1].bytes, b"k\nx\n")
        assert_true(warnings.is_empty())
        assert_eq(state.remaining, 0)
      }
    }
    assert_eq(state.count, files.length())
  }
}

///|
test "100 and 101 dictionary rows retain the abbreviated preview and only attach full bytes when allowed" {
  for rows in [100, 101] {
    let writer = @core.DocumentWriter::new()
    let part = writer.add_part("table", csv_dictionary_binary_fixture(rows))
    writer.add_table(csv_table_entry("data", part, "test", 1, rows~))
    let doc = @core.open_single(writer.write_single())
    let expected = csv_dictionary_binary_expected(rows)
    for excess in [-1, 0] {
      let files : Array[MarkdownFile] = []
      let warnings : Array[String] = []
      let state = RelatedTables::new(doc, files, warnings, false)
      state.remaining = expected.length() + excess
      let blocks = state.blocks("data")
      assert_eq(blocks[0].split("\n").collect().length(), 102)
      assert_true(blocks[0].contains("… (40 bytes)"))
      assert_false(blocks[0].contains("2021222324252627"))
      if rows == 100 {
        assert_eq(blocks.length(), 1)
        assert_true(files.is_empty())
        assert_true(warnings.is_empty())
      } else if excess == -1 {
        assert_eq(blocks[1], "(100 of 101 rows)")
        assert_true(files.is_empty())
        assert_eq(warnings, ["table data: CSV output exceeds the byte limit"])
      } else {
        assert_true(blocks[1].ends_with("(data.csv)"))
        assert_eq(files[0].bytes, expected)
        assert_true(warnings.is_empty())
      }
    }
  }
}
