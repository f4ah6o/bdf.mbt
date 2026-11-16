///|
test "markdown links match upstream in structured text" {
  let data = @base64.decode(LINKS_UPSTREAM_BDF[:])
  let normal = write_bytes(data, MarkdownOptions::new()).markdown
  let internal = write_bytes(data, {
      ..MarkdownOptions::new(),
      internal_links: true,
    }).markdown
  assert_eq(normal, LINKS_UPSTREAM_DEFAULT)
  assert_eq(internal, LINKS_UPSTREAM_INTERNAL)
}

///|
test "markdown restores links in unmarked text and prefers the first overlap" {
  let writer = @core.DocumentWriter::new()
  let obj = @core.ObjectBuilder::new()
  let font = obj.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 0,
  })
  obj.font(font, 10.0F)
  obj.fill_text("Open", 20.0F, 200.0F, 30.0F)
  obj.fill_text(" link", 50.0F, 200.0F, 30.0F)
  obj.link(20.0F, 190.0F, 60.0F, 20.0F, "")
  obj.link(20.0F, 190.0F, 60.0F, 20.0F, "https://example.com/first")
  obj.link(20.0F, 190.0F, 60.0F, 20.0F, "https://example.com/second")
  let hash = writer.add_part("obj", obj.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("pages"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(600),
          "h": Json::number(800),
          "layers": Json::array([
            Json::object({
              "role": Json::string("body"),
              "obj": Json::string(hash),
            }),
          ]),
        }),
      ]),
    }),
  )
  let result = write_bytes(writer.write_single(), MarkdownOptions::new())
  assert_eq(result.markdown, "[Open link](https://example.com/first)\n")
}

///|
test "markdown restores the external link in the upstream Word fixture" {
  let data = @base64.decode(RUNNING_UPSTREAM_DOCX_BDF[:])
  let result = write_bytes(data, MarkdownOptions::new())
  assert_true(result.markdown.contains("[example.com](https://example.com/)"))
}
