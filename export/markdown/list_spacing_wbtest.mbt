///|
fn markdown_list_spacing_fixture(mode : String) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let object = markdown_code_object()
  object.mark(@core.MARK_PARAGRAPH, "")
  object.fill_text(
    if mode == "multiline-barrier" {
      "Intro\n- raw marker"
    } else {
      "Intro"
    },
    20,
    25,
    30,
  )
  object.mark(@core.MARK_END, "")
  let kind = if mode == "ordered" {
    "ordered"
  } else if mode == "quoted" {
    "bullet quote"
  } else {
    ""
  }
  object.mark(@core.MARK_LIST, kind)
  for index, label in ["First", "Second", "Third"] {
    let y : Float = 55 + Float::from_int(index) * 33
    object.mark(@core.MARK_LIST_ITEM, "")
    object.mark(
      @core.MARK_PARAGRAPH,
      if index == 1 && mode == "code" {
        "code"
      } else {
        ""
      },
    )
    if !(mode == "empty" && index == 1) {
      object.fill_text(
        if index == 1 && mode == "literal-break" {
          "Second\nExtra"
        } else {
          label
        },
        20,
        y,
        32,
      )
    }
    if index == 1 && mode == "link" {
      object.mark(@core.MARK_LINE, "")
      object.fill_text("link", 58, y, 22)
      object.link(56, y - 9, 25, 15, "https://example.com/a)b")
    }
    if index == 1 && mode == "multiple" {
      object.mark(@core.MARK_PARAGRAPH, "")
      object.fill_text("Continuation", 20, y + 12, 54)
    }
  }
  object.mark(@core.MARK_END, "")
  if mode == "adjacent" {
    object.mark(@core.MARK_PARAGRAPH, "")
    object.mark(@core.MARK_END, "")
    object.mark(@core.MARK_LIST, "")
    object.mark(@core.MARK_LIST_ITEM, "")
    object.mark(@core.MARK_PARAGRAPH, "")
    object.fill_text("Separate list", 20, 165, 65)
    object.mark(@core.MARK_END, "")
  }
  object.mark(@core.MARK_TABLE, "")
  object.mark(@core.MARK_CELL, "A1 col")
  object.fill_text("Next table", 20, 192, 55)
  object.mark(@core.MARK_END, "")
  let key = writer.add_part("obj", object.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("pages"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(250),
          "h": Json::number(250),
          "layers": Json::array([
            Json::object({
              "role": Json::string("body"),
              "obj": Json::string(key),
            }),
          ]),
        }),
      ]),
    }),
  )
  writer.write_single()
}

///|
test "one simple root bullet list keeps its three items together" {
  let result = write_bytes(
    markdown_list_spacing_fixture("ordinary"),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "Intro\n\n- First\n- Second\n- Third\n\n| Next table |\n|---|\n",
  )
  assert_true(result.files.is_empty())
  assert_true(result.warnings.is_empty())
}

///|
test "root list spacing retains ambiguous item and container boundaries" {
  for
    mode in [
      "multiple", "ordered", "quoted", "code", "empty", "adjacent", "multiline-barrier",
      "literal-break",
    ] {
    let result = write_bytes(
      markdown_list_spacing_fixture(mode),
      MarkdownOptions::new(),
    )
    let loose = if mode == "quoted" { "First\n>\n" } else { "First\n\n" }
    assert_true(
      result.markdown.contains(loose),
      msg=mode + ": " + result.markdown,
    )
    assert_false(result.markdown.contains("First\n- Second"), msg=mode)
  }
}

///|
test "a link in a compact list retains its label and escaped destination" {
  let result = write_bytes(
    markdown_list_spacing_fixture("link"),
    MarkdownOptions::new(),
  )
  assert_true(
    result.markdown.contains(
      "- First\n- Second [link](<https://example.com/a)b>)\n- Third",
    ),
  )
}
