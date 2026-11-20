///|
fn sheet_data_list(
  object : @core.ObjectBuilder,
  label : String,
  text : String,
  y : Float,
) -> Unit {
  object.mark(@core.MARK_LIST, "ordered")
  object.mark(@core.MARK_LIST_ITEM, "")
  object.fill_text(label, 12, y, 10)
  object.mark(@core.MARK_LINE, "")
  object.fill_text(text, 42, y, 40)
  object.mark(@core.MARK_END, "")
}

///|
fn sheet_data_fixture(
  rows~ : Int32 = 1,
  grid~ : Bool = true,
  layout~ : String = "direct",
  reference~ : String = "data",
  table_view~ : String = "sheet",
  table_page~ : Int32 = 0,
  payload~ : String = "valid",
  figure_x~ : Float = 10.0F,
  repeat~ : Bool = false,
  nested~ : Bool = false,
  lists~ : Bool = false,
  draw~ : String = "text",
  prose~ : Bool = true,
  sibling~ : Bool = false,
  figure_label~ : String = "Existing figure",
  duplicate_mark~ : Bool = false,
) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let table : @parquet.Table = {
    columns: [{ name: "Preview", kind: StringColumn, }],
    rows: [
      for index in 0..<rows => [StringValue("datum " + index.to_string())]
    ],
  }
  let part = match payload {
    "missing" => @core.hash_of(b"missing")
    "invalid" => writer.add_part("table", b"invalid parquet")
    _ => writer.add_part("table", @parquet.encode(table))
  }
  writer.add_table(csv_table_entry("data", part, table_view, table_page, rows~))
  if payload == "duplicate" {
    writer.add_table(csv_table_entry("data", part, "other", 0, rows~))
  }
  let object = markdown_code_object()
  if grid {
    object.mark(@core.MARK_CELL, "A1 col")
    object.fill_text("Grid", 10.0F, 12.0F, 30.0F)
    object.mark(@core.MARK_END, "")
  }
  if prose {
    object.mark(@core.MARK_PARAGRAPH, "")
    object.fill_text("Before", 10.0F, 24.0F, 30.0F)
    object.mark(@core.MARK_END, "")
  }
  if lists {
    sheet_data_list(object, "8.", "Eight", 28.0F)
  }
  if nested {
    object.mark(@core.MARK_FIGURE, "Wrap")
  }
  for y in (if repeat { [37.0F, 48.0F] } else { [37.0F] }) {
    object.mark(@core.MARK_FIGURE, figure_label)
    if reference != "" {
      object.mark(@core.MARK_DATA, reference)
      if duplicate_mark {
        object.mark(@core.MARK_DATA, reference)
      }
    }
    if draw == "replacement" {
      object.mark(@core.MARK_ALT_TEXT, "Replacement")
    }
    if draw == "mask" {
      object.mask_begin(0, 0, b"")
    }
    object.fill_text("Drawn figure label", figure_x, y, 40.0F)
    if draw == "mask" {
      object.mask_end()
    }
    object.mark(@core.MARK_END, "")
  }
  if nested {
    object.mark(@core.MARK_END, "")
  }
  if sibling {
    object.mark(@core.MARK_FIGURE, "Non-DATA figure")
    object.fill_text("Sibling figure label", 10.0F, 75.0F, 40.0F)
    object.mark(@core.MARK_END, "")
  }
  if lists {
    sheet_data_list(object, "3.", "Three", 57.0F)
  }
  if prose {
    object.mark(@core.MARK_PARAGRAPH, "")
    object.fill_text("After", 10.0F, 68.0F, 30.0F)
    object.mark(@core.MARK_END, "")
  }
  let hash = writer.add_part("obj", object.encode())
  let view : Map[String, Json] = {
    "id": Json::string("sheet"),
    "kind": Json::string("sheet"),
    "tile": Json::number(100),
  }
  match layout {
    "reference" | "both" => {
      let bytes : Array[Byte] = Array::make(8, b'\x00')
      for i in 0..<16 {
        bytes.push(
          @string.parse_int(hash[i * 2:i * 2 + 2].to_owned(), base=16).to_byte(),
        )
      }
      view["tilesRef"] = Json::string(
        writer.add_part("tile", Bytes::from_array(bytes)),
      )
      if layout == "both" {
        view["tiles"] = Json::object({ "0,0": Json::string(hash) })
      }
    }
    "multiple" =>
      view["tiles"] = Json::object({
        "0,0": Json::string(hash),
        "1,0": Json::string(
          writer.add_part("obj", markdown_code_object().encode()),
        ),
      })
    _ => view["tiles"] = Json::object({ "0,0": Json::string(hash) })
  }
  writer.add_view(Json::object(view))
  writer.write_single()
}

///|
test "sheet DATA inline follows the explicit figure between visible blocks" {
  let bytes = sheet_data_fixture()
  for mode in ["", "inline"] {
    let result = write_bytes(bytes, { ..MarkdownOptions::new(), tables: mode, })
    assert_true(
      result.markdown.contains(
        "Before\n\n*Existing figure*\n\n| Preview |\n|---|\n| datum 0 |\n\nAfter",
      ),
    )
    assert_eq(result.tables, 1)
    assert_eq(result.images, 0)
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
  let disabled = write_bytes(bytes, {
    ..MarkdownOptions::new(),
    tables: "none",
  })
  let files = write_bytes(bytes, { ..MarkdownOptions::new(), tables: "files", })
  assert_false(disabled.markdown.contains("datum 0"))
  assert_false(files.markdown.contains("datum 0"))
  assert_true(files.markdown.contains("After\n\n[Data "))
  assert_eq(files.files.length(), 1)
}

///|
test "sheet DATA repeats previews but attaches overflow CSV once" {
  for rows in [99, 100, 101] {
    let result = write_bytes(
      sheet_data_fixture(rows~, repeat=true),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown.split("| Preview |").count(), 3)
    assert_true(
      result.markdown.contains(
        "| datum " + (Int32::min(rows, 100) - 1).to_string() + " |",
      ),
    )
    assert_false(result.markdown.contains("| datum 100 |"))
    assert_eq(result.tables, if rows == 101 { 3 } else { 2 })
    assert_eq(result.files.length(), if rows == 101 { 1 } else { 0 })
    if rows == 101 {
      assert_eq(result.files[0].name, "data.csv")
      assert_true(@utf8.decode(result.files[0].bytes).has_suffix("datum 100\n"))
      assert_eq(result.markdown.split("](data.csv)").count(), 3)
    }
  }
}

///|
test "sheet DATA requires an accepted direct sheet, visible figure and local manifest association" {
  let excluded = [
    sheet_data_fixture(reference=""),
    sheet_data_fixture(reference="absent"),
    sheet_data_fixture(table_view="other"),
    sheet_data_fixture(table_page=1),
    sheet_data_fixture(figure_x=110.0F),
    sheet_data_fixture(layout="multiple", payload="missing"),
    sheet_data_fixture(layout="both", payload="missing"),
    sheet_data_fixture(nested=true, payload="missing"),
    sheet_data_fixture(draw="replacement", payload="missing"),
    sheet_data_fixture(draw="mask", payload="missing"),
    sheet_data_fixture(layout="reference", payload="missing"),
    sheet_data_fixture(grid=false, payload="missing"),
    sheet_data_fixture(grid=false, rows=101),
  ]
  for bytes in excluded {
    let result = write_bytes(bytes, MarkdownOptions::new())
    let disabled = write_bytes(bytes, {
      ..MarkdownOptions::new(),
      tables: "none",
    })
    assert_eq(result.markdown, disabled.markdown)
    assert_eq(result.tables, 0)
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
  let duplicate = sheet_data_fixture(payload="duplicate")
  let rejected = Some(write_bytes(duplicate, MarkdownOptions::new())) catch {
    _ => None
  }
  assert_true(rejected is None)
}

///|
test "sheet DATA reports failed decoding only after acceptance" {
  for payload in ["missing", "invalid"] {
    let bytes = sheet_data_fixture(payload~, repeat=true)
    let result = write_bytes(bytes, MarkdownOptions::new())
    let disabled = write_bytes(bytes, {
      ..MarkdownOptions::new(),
      tables: "none",
    })
    assert_eq(result.markdown, disabled.markdown)
    assert_eq(result.tables, 0)
    assert_true(result.files.is_empty())
    assert_eq(result.warnings.length(), 1)
    assert_true(result.warnings[0].has_prefix("table data: "))
  }
}

///|
test "sheet DATA only separates lists when a block is emitted" {
  let good = write_bytes(sheet_data_fixture(lists=true), MarkdownOptions::new())
  assert_true(good.markdown.contains("8. Eight\n\n| Preview |"))
  assert_true(good.markdown.contains("| datum 0 |\n\n3. Three"))
  let bad = write_bytes(
    sheet_data_fixture(lists=true, payload="missing"),
    MarkdownOptions::new(),
  )
  assert_true(bad.markdown.contains("1. 8. Eight\n\n1. 3. Three"))
  assert_eq(bad.warnings, ["table data: its part is missing"])
}

///|
test "rejected sheet DATA does not change related-table state" {
  for payload in ["valid", "missing", "invalid"] {
    let document = @core.open_single(
      sheet_data_fixture(rows=101, grid=false, payload~),
    )
    let state = RelatedTables::new(document, [], [], false)
    let remaining = state.remaining
    let preview_remaining = state.preview_remaining
    let view = document.manifest.views[0]
    let result = markdown_sheet_blocks(
      document,
      view,
      MarkdownOptions::new(),
      object_resolver(document),
      Some(state),
    )
    assert_true(result is None)
    assert_eq(state.count, 0)
    assert_eq(state.remaining, remaining)
    assert_eq(state.preview_remaining, preview_remaining)
    assert_true(state.files.is_empty())
    assert_true(state.warnings.is_empty())
    assert_true(state.previews.is_empty())
    assert_true(state.links.is_empty())
    assert_true(state.names.is_empty())
  }
}

///|
test "sheet DATA rejects duplicate IDs in a caller-assembled document" {
  let document = @core.open_single(sheet_data_fixture())
  let table = document.manifest.tables[0]
  let document = {
    ..document,
    manifest: { ..document.manifest, tables: [table, table], },
  }
  let result = write_document(document, MarkdownOptions::new())
  assert_true(result.markdown.contains("Before\n\nAfter"))
  assert_eq(result.tables, 0)
  assert_true(result.files.is_empty())
  assert_true(result.warnings.is_empty())
}

///|
test "sheet DATA keeps guessed figure text when the grid alone was structured" {
  for sibling in [false, true] {
    for payload in ["valid", "missing", "invalid"] {
      let bytes = sheet_data_fixture(rows=101, prose=false, sibling~, payload~)
      let result = write_bytes(bytes, MarkdownOptions::new())
      let disabled = write_bytes(bytes, {
        ..MarkdownOptions::new(),
        tables: "none",
      })
      assert_true(disabled.markdown.contains("Drawn figure label"))
      assert_eq(disabled.markdown.contains("Sibling figure label"), sibling)
      assert_eq(result.markdown, disabled.markdown)
      assert_eq(result.tables, 0)
      assert_true(result.files.is_empty())
      assert_true(result.warnings.is_empty())
      let document = @core.open_single(bytes)
      let state = RelatedTables::new(document, [], [], false)
      state.remaining = 17
      state.preview_remaining = 31
      let sheet = markdown_sheet_blocks(
        document,
        document.manifest.views[0],
        MarkdownOptions::new(),
        object_resolver(document),
        Some(state),
      )
      assert_true(sheet is Some(_))
      assert_eq(state.remaining, 17)
      assert_eq(state.preview_remaining, 31)
      assert_eq(state.count, 0)
      assert_true(state.files.is_empty())
      assert_true(state.warnings.is_empty())
      assert_true(state.previews.is_empty())
      assert_true(state.links.is_empty())
      assert_true(state.names.is_empty())
    }
  }
}

///|
test "sheet DATA emits one literal caption immediately before its existing preview" {
  for rows in [100, 101] {
    let bytes = sheet_data_fixture(rows~, figure_label="Chart &copy;")
    for mode in ["", "inline", "files", "none"] {
      let result = write_bytes(bytes, { ..MarkdownOptions::new(), tables: mode, })
      if mode == "" || mode == "inline" {
        assert_true(result.markdown.contains("Before\n\n*Chart &amp;copy;*\n\n| Preview |"))
        assert_true(result.markdown.contains("| datum 99 |"))
        assert_false(result.markdown.contains("| datum 100 |"))
        if rows == 101 {
          assert_eq(result.files.length(), 1)
          assert_eq(result.files[0].name, "data.csv")
          assert_true(@utf8.decode(result.files[0].bytes).has_suffix("datum 100\n"))
          assert_true(result.markdown.contains("](data.csv)\n\nAfter"))
        } else {
          assert_true(result.files.is_empty())
          assert_true(result.markdown.contains("| datum 99 |\n\nAfter"))
        }
      } else {
        assert_false(result.markdown.contains("*Chart"))
      }
      assert_true(result.warnings.is_empty())
    }
  }
}

///|
test "sheet DATA with ambiguous marks, unsafe label or failed preview gains no caption" {
  for bytes in [
    sheet_data_fixture(figure_label="Chart", duplicate_mark=true),
    sheet_data_fixture(figure_label="Chart", repeat=true),
    sheet_data_fixture(figure_label="Chart", nested=true),
    sheet_data_fixture(figure_label="Chart", payload="missing"),
    sheet_data_fixture(figure_label="Chart", payload="invalid"),
    sheet_data_fixture(figure_label="Chart", table_view="other"),
    sheet_data_fixture(figure_label="Chart", lists=true),
    sheet_data_fixture(figure_label="Chart https://example.test"),
    sheet_data_fixture(figure_label="Chart\nsecond"),
  ] {
    let result = write_bytes(bytes, MarkdownOptions::new())
    assert_false(result.markdown.contains("*Chart"))
  }
  let repeated_mark = write_bytes(
    sheet_data_fixture(figure_label="Chart", duplicate_mark=true), MarkdownOptions::new(),
  )
  assert_true(repeated_mark.markdown.contains("Before\n\n| Preview |"))
  assert_eq(repeated_mark.tables, 1)
  assert_true(repeated_mark.warnings.is_empty())
}
