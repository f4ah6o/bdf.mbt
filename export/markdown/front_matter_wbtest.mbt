///|
test "markdown front matter preserves Dublin Core lists and quotes YAML scalars" {
  let meta = Json::object({
    "dc": Json::object({
      "title": Json::string("Title: example"),
      "creator": Json::array([Json::string("Alice"), Json::string("Bob")]),
      "publisher": Json::string("0123"),
      "subject": Json::string("true"),
      "description": Json::string("line\nnext"),
      "identifier": Json::string("-123"),
      "rights": Json::string(""),
    }),
  })
  assert_eq(
    front_matter(meta),
    "---\ntitle: \"Title: example\"\ncreator: [Alice, Bob]\npublisher: \"0123\"\nsubject: \"true\"\ndescription: \"line\\nnext\"\nidentifier: \"-123\"\nrights: \"\"\n---",
  )
}

///|
fn markdown_framing_fixture(with_title : Bool, with_body : Bool) -> Bytes raise {
  let meta = if with_title {
    Json::object({
      "dc": Json::object({ "title": Json::string("Synthetic title") }),
    })
  } else {
    Json::empty_object()
  }
  let writer = @core.DocumentWriter::new(meta~)
  let layers : Array[Json] = []
  if with_body {
    let object = @core.ObjectBuilder::new()
    object.fill_text("Body text", 10.0F, 70.0F, 70.0F)
    let hash = writer.add_part("obj", object.encode())
    layers.push(
      Json::object({ "role": Json::string("body"), "obj": Json::string(hash) }),
    )
  }
  writer.add_view(
    Json::object({
      "id": Json::string("pages"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(200),
          "h": Json::number(200),
          "layers": Json::array(layers),
        }),
      ]),
    }),
  )
  writer.write_single()
}

///|
test "markdown empty view ends with one newline" {
  let result = write_bytes(
    markdown_framing_fixture(false, false),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "\n")
  assert_eq(result.views, 1)
}

///|
test "markdown metadata without body ends immediately after the closing fence" {
  let result = write_bytes(
    markdown_framing_fixture(true, false),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "---\ntitle: Synthetic title\n---\n")
  assert_eq(result.views, 1)
}

///|
test "markdown body keeps the existing front-matter separator and final newline" {
  for with_title in [false, true] {
    let result = write_bytes(
      markdown_framing_fixture(with_title, true),
      MarkdownOptions::new(),
    )
    let expected = if with_title {
      "---\ntitle: Synthetic title\n---\n\nBody text\n"
    } else {
      "Body text\n"
    }
    assert_eq(result.markdown, expected)
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
}
