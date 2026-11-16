///|
test "markdown table cells preserve links, line breaks and duplicate cells" {
  let writer = @core.DocumentWriter::new()
  let obj = @core.ObjectBuilder::new()
  let font = obj.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 0,
  })
  obj.font(font, 10.0F)
  obj.mark(@core.MARK_TABLE, "")
  obj.mark(@core.MARK_CELL, "A1 col")
  obj.fill_text("Name", 10.0F, 200.0F, 40.0F)
  obj.mark(@core.MARK_CELL, "B1 col")
  obj.fill_text("Destination", 100.0F, 200.0F, 60.0F)
  obj.mark(@core.MARK_CELL, "A2")
  obj.fill_text("A | B", 10.0F, 240.0F, 40.0F)
  obj.link(10.0F, 230.0F, 40.0F, 20.0F, "https://example.com/")
  obj.mark(@core.MARK_PARAGRAPH, "")
  obj.fill_text("more", 10.0F, 260.0F, 30.0F)
  obj.mark(@core.MARK_CELL, "B2")
  obj.fill_text("internal", 100.0F, 240.0F, 40.0F)
  obj.link(100.0F, 230.0F, 40.0F, 20.0F, "#page=2")
  obj.mark(@core.MARK_CELL, "B2")
  obj.fill_text("tail", 150.0F, 240.0F, 20.0F)
  obj.mark(@core.MARK_END, "")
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
  let data = writer.write_single()
  let normal = write_bytes(data, MarkdownOptions::new()).markdown
  let internal = write_bytes(data, {
      ..MarkdownOptions::new(),
      internal_links: true,
    }).markdown
  assert_eq(
    normal, "| Name | Destination |\n| --- | --- |\n| [A \\| B](https://example.com/)<br>more | internal tail |\n",
  )
  assert_eq(
    internal, "| Name | Destination |\n| --- | --- |\n| [A \\| B](https://example.com/)<br>more | [internal](#page=2) tail |\n",
  )
}

///|
test "markdown table links match the upstream synthetic fixture" {
  let data = @base64.decode(TABLE_LINKS_UPSTREAM_BDF[:])
  let normal = write_bytes(data, MarkdownOptions::new()).markdown
  let internal = write_bytes(data, {
      ..MarkdownOptions::new(),
      internal_links: true,
    }).markdown
  // The existing table exporter pads its delimiter cells with spaces.
  assert_eq(
    normal.replace(old="| --- | --- |", new="|---|---|"),
    TABLE_LINKS_UPSTREAM_DEFAULT,
  )
  assert_eq(
    internal.replace(old="| --- | --- |", new="|---|---|"),
    TABLE_LINKS_UPSTREAM_INTERNAL,
  )
}
