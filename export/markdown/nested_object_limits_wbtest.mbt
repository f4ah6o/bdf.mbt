///|
fn markdown_nested_depth_fixture(
  depth : Int32,
  sheet~ : Bool = false,
) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let leaf = @core.ObjectBuilder::new()
  let font = leaf.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 0,
  })
  leaf.font(font, 10)
  leaf.mark(@core.MARK_PARAGRAPH, "")
  leaf.fill_text("Nested body", 20, 40, 80)
  leaf.mark(@core.MARK_END, "")
  let first = writer.add_part("obj", leaf.encode())
  let mut root = first
  for _ in 0..<depth {
    let parent = @core.ObjectBuilder::new()
    parent.use_object(parent.add_object(root, (20, 30, 80, 10)))
    root = writer.add_part("obj", parent.encode())
  }
  if sheet {
    let index = @core.encode_text_index([
      { a: 0, b: 0, ordinal: 0, separator: 0, text: "Cached partial text", },
    ])
    writer.add_view(
      Json::object({
        "id": Json::string("sheet"),
        "kind": Json::string("sheet"),
        "tiles": Json::object({ "0,0": Json::string(root) }),
        "textIndex": Json::string(writer.add_part("idx", index)),
      }),
    )
    writer.write_single()
  } else {
    figure_alt_document(writer, [first, root])
  }
}

///|
test "Markdown export fails above the page object nesting limit" {
  let data = markdown_nested_depth_fixture(65)
  let diagnostic = try {
    ignore(write_bytes(data, MarkdownOptions::new()))
    None
  } catch {
    MarkdownError(message) => Some(message)
    error => raise error
  }
  assert_eq(diagnostic, Some("bdf: objects draw objects too deep"))
}

///|
test "Markdown export still reads page text at the object nesting limit" {
  let result = write_bytes(
    markdown_nested_depth_fixture(64),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "Nested body\n\nNested body\n")
}

///|
test "Markdown export fails above the inline sheet object nesting limit" {
  let data = markdown_nested_depth_fixture(65, sheet=true)
  let diagnostic = try {
    ignore(write_bytes(data, MarkdownOptions::new()))
    None
  } catch {
    MarkdownError(message) => Some(message)
    error => raise error
  }
  assert_eq(diagnostic, Some("bdf: objects draw objects too deep"))
}
