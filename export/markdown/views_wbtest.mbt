///|
fn markdown_views_fixture() -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let header = @core.ObjectBuilder::new()
  header.fill_text("Secret header", 1.0F, 10.0F, 30.0F)
  let header_hash = writer.add_part("obj", header.encode())
  for
    (id, kind, title, text) in [
      ("one", "scroll", "First", "One"),
      ("fixed", "fixed", "Fixed", "Middle"),
      ("two", "scroll", "Second", "Two"),
    ] {
    let body = @core.ObjectBuilder::new()
    body.fill_text(text, 1.0F, 30.0F, 30.0F)
    let body_hash = writer.add_part("obj", body.encode())
    writer.add_view(
      Json::object({
        "id": Json::string(id),
        "kind": Json::string(kind),
        "title": Json::string(title),
        "pages": Json::array([
          Json::object({
            "w": Json::number(100.0),
            "h": Json::number(100.0),
            "layers": Json::array([
              Json::object({
                "role": Json::string("header"),
                "obj": Json::string(header_hash),
              }),
              Json::object({
                "role": Json::string("body"),
                "obj": Json::string(body_hash),
              }),
            ]),
          }),
        ]),
      }),
    )
  }
  writer.write_single()
}

///|
test "markdown exports all scroll views and respects requested view order" {
  let bytes = markdown_views_fixture()
  let default = write_bytes(bytes, MarkdownOptions::new())
  assert_eq(default.views, 2)
  assert_eq(default.markdown, "# First\n\nOne\n\n# Second\n\nTwo\n")
  let ordered = write_bytes(bytes, {
    ..MarkdownOptions::new(),
    views: ["fixed", "one", "fixed"],
  })
  assert_eq(ordered.views, 3)
  assert_eq(
    ordered.markdown,
    "# Fixed\n\nMiddle\n\n# First\n\nOne\n\n# Fixed\n\nMiddle\n",
  )
  let error = try {
    ignore(
      write_bytes(bytes, { ..MarkdownOptions::new(), views: ["missing"], }),
    )
    "accepted"
  } catch {
    MarkdownError(message) => message
    _ => "unexpected"
  }
  assert_eq(error, "markdownbdf: no view \"missing\"")
  let escaped = try {
    ignore(
      write_bytes(bytes, { ..MarkdownOptions::new(), views: ["bad\nview"], }),
    )
    "accepted"
  } catch {
    MarkdownError(message) => message
    _ => "unexpected"
  }
  assert_eq(escaped, "markdownbdf: no view \"bad\\nview\"")
}

///|
test "markdown running-text option does not override skipped layer roles" {
  let bytes = markdown_views_fixture()
  let keep = write_bytes(bytes, {
    ..MarkdownOptions::new(),
    views: ["one"],
    keep_running: true,
  })
  assert_eq(keep.markdown, "One\n")
  let all = write_bytes(bytes, {
    ..MarkdownOptions::new(),
    views: ["one"],
    keep_running: true,
    skip_roles: [],
  })
  assert_eq(all.markdown, "Secret header\n\nOne\n")
}

///|
test "markdown reports documents without views" {
  let writer = @core.DocumentWriter::new()
  let bytes = writer.write_single()
  let error = try {
    ignore(write_bytes(bytes, MarkdownOptions::new()))
    "accepted"
  } catch {
    MarkdownError(message) => message
    _ => "unexpected"
  }
  assert_eq(error, "markdownbdf: the document has no views")
}
