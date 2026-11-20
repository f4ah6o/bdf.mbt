///|
fn sheet_note_fixture(
  mode~ : String = "",
  label~ : String = "Note &copy;",
) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  if mode != "gridless" {
    body.mark(@core.MARK_CELL, "A1 col")
    body.fill_text("Grid", 10, 12, 30)
    body.mark(@core.MARK_END, "")
  }
  markdown_code_paragraph(body, "Before", 22, mark="")
  if mode == "list" {
    sheet_data_list(body, "8.", "Eight", 28)
  }
  if mode == "actual" {
    body.mark(@core.MARK_ALT_TEXT, "Replacement")
    body.fill_text("Other", 10, 29, 12)
  }
  let picture = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let picture = if mode == "missing" { @core.hash_of(b"missing image") } else { picture }
  let image = body.add_image(picture)
  if mode != "unowned" {
    body.mark(@core.MARK_FIGURE, "Picture")
  }
  if mode == "mask" {
    body.mask_begin(0, 0, b"")
  }
  body.image(image, 10, 30, if mode == "zero" { 0 } else { 6 }, 6)
  if mode == "mask" {
    body.mask_end()
  }
  if mode != "unowned" {
    body.mark(@core.MARK_END, "")
  }
  if mode == "list" {
    sheet_data_list(body, "3.", "Three", 35)
  }
  markdown_code_paragraph(body, "After", 68, mark="")
  let note = markdown_code_object()
  note.mark(@core.MARK_FIGURE, label)
  if mode == "data" {
    note.mark(@core.MARK_DATA, "another table")
  }
  if mode == "child-prose" {
    markdown_code_paragraph(note, "Figure prose", 51, mark="")
  }
  if mode == "local-image" || mode == "local-zero" {
    let id = note.add_image(picture)
    note.image(id, 10, 48, if mode == "local-zero" { 0 } else { 4 }, 5)
  }
  if mode != "nothing-drawn" {
    note.fill_rect(if mode == "outside" { 98 } else { 10 }, 50, 30, 9)
  }
  if mode != "unclosed" {
    note.mark(@core.MARK_END, "")
  }
  // The note's command order is before Tail even if the coordinates repeat.
  let note_hash = writer.add_part("obj", note.encode())
  let note_id = body.add_object(note_hash, (0, 0, 100, 100))
  let times = if mode == "visit-exact" { 15 } else if mode == "visit-over" { 16 } else { 1 }
  for _ in 0..<times {
    body.use_object_at(note_id, 0, 0)
  }
  markdown_code_paragraph(body, "Tail", 80, mark="")
  let hash = writer.add_part("obj", body.encode())
  let view : Map[String, Json] = {
    "id": Json::string("sheet"), "kind": Json::string("sheet"),
    "tile": Json::number(100),
  }
  if mode == "reference" {
    let bytes : Array[Byte] = Array::make(8, b'\x00')
    for i in 0..<16 {
      bytes.push(@string.parse_int(hash[i * 2:i * 2 + 2].to_owned(), base=16).to_byte())
    }
    view["tilesRef"] = Json::string(writer.add_part("tile", Bytes::from_array(bytes)))
  } else if mode == "multiple" {
    let other = writer.add_part("obj", markdown_code_object().encode())
    view["tiles"] = Json::object({ "0,0": Json::string(hash), "1,0": Json::string(other) })
  } else {
    view["tiles"] = Json::object({ "0,0": Json::string(hash) })
  }
  writer.add_view(Json::object(view))
  writer.write_single()
}

///|
test "single direct sheet emits the picture and the separate image-free label" {
  let bytes = sheet_note_fixture()
  for images in ["zip", "embed", "none"] {
    for tables in ["inline", "files", "none"] {
      let result = write_bytes(bytes, { ..MarkdownOptions::new(), images, tables, })
      assert_true(result.markdown.contains("After\n\n*Note &amp;copy;*\n\nTail"))
      assert_eq(result.markdown.contains("![Picture]("), images != "none")
      assert_eq(result.images, if images == "none" { 0 } else { 1 })
      assert_eq(result.files.length(), if images == "zip" { 1 } else { 0 })
      if images == "zip" {
        assert_eq(result.files[0].bytes, b"\x89PNG\r\n\x1a\n")
        assert_true(result.markdown.contains("![Picture](" + result.files[0].name + ")\n\nAfter"))
      }
      if images == "embed" {
        assert_true(result.markdown.contains("![Picture](data:image/png;base64,"))
      }
      assert_eq(result.warnings, [])
    }
  }
}

///|
test "sheet figure alternatives fall back on ambiguous ownership and layout" {
  for mode in [
    "unowned", "mask", "actual", "unclosed", "data", "child-prose", "local-image",
    "local-zero", "outside", "nothing-drawn", "reference", "multiple", "gridless", "list",
  ] {
    let result = write_bytes(sheet_note_fixture(mode~), MarkdownOptions::new())
    assert_false(result.markdown.contains("*Note"), msg=mode)
    // Failing the unrelated note's eligibility does not hide a proven image.
    let picture = ["data", "child-prose", "outside", "nothing-drawn"].contains(mode)
    assert_eq(result.markdown.contains("![Picture]("), picture, msg=mode)
    assert_eq(result.images, if picture { 1 } else { 0 }, msg=mode)
    assert_eq(result.files.length(), result.images)
    assert_eq(result.warnings, [])
  }
  for mode in ["missing", "zero"] {
    let result = write_bytes(sheet_note_fixture(mode~), MarkdownOptions::new())
    // The unrelated placement is associated by command regardless of bytes or size.
    assert_true(result.markdown.contains("*Note &amp;copy;*"), msg=mode)
    assert_true(result.files.is_empty())
    assert_eq(result.warnings, if mode == "missing" {
      ["image part could not be read"]
    } else {
      []
    })
    assert_false(result.markdown.contains("![Picture]("))
    assert_eq(result.images, 0)
  }
  for label in [" ", "\u{00a0}Note", "Note\nsecond"] {
    let result = write_bytes(sheet_note_fixture(label~), MarkdownOptions::new())
    assert_false(result.markdown.contains("*Note") || result.markdown.contains("second"))
  }
}

///|
test "optional sheet image proof counts repeated visits and checked op bytes" {
  for (mode, count) in [("visit-exact", 15), ("visit-over", 0)] {
    let result = write_bytes(sheet_note_fixture(mode~), MarkdownOptions::new())
    assert_eq(result.markdown.split("*Note &amp;copy;*").count() - 1, count)
    assert_eq(result.images, if mode == "visit-exact" { 1 } else { 0 })
    assert_eq(result.files.length(), result.images)
    assert_eq(result.warnings, [])
  }
  let base = @core.decode_object_resources(markdown_code_object().encode())
  let exact = { ..base, object: { ..base.object, ops: Bytes::make(32768, 0) } }
  let above = { ..base, object: { ..base.object, ops: Bytes::make(32769, 0) } }
  let proof = SheetImageProof::new()
  assert_true(proof.charge(exact))
  assert_eq(proof.remaining_bytes, 0)
  assert_false(proof.charge(base))
  assert_false(SheetImageProof::new().charge(above))
}
