///|
fn image_free_alternative_fixture(
  alt : String,
  mode : String,
) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  if mode != "standalone" {
    markdown_code_paragraph(body, "Opening", 15, mark="")
  }
  let image = body.add_image(writer.add_part("img", b"\x89PNG\r\n\x1a\n"))
  if mode == "sibling" {
    body.mark(@core.MARK_FIGURE, "Actual image")
    body.image(image, 12, 25, 30, 15)
    body.mark(@core.MARK_END, "")
  }
  if mode == "unowned" {
    body.image(image, 12, 25, 30, 15)
  }
  body.mark(@core.MARK_FIGURE, alt)
  match mode {
    "same-image" => body.image(image, 12, 50, 30, 15)
    "text" => {
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("Drawn child", 10, 49, 55)
    }
    "empty-run" => body.fill_text("", 10, 49, 55)
    "data" => body.mark(@core.MARK_DATA, "missing")
    _ => ()
  }
  body.mark(@core.MARK_END, "")
  if mode != "standalone" {
    markdown_code_paragraph(body, "Closing", 95, mark="")
  }
  figure_alt_document(writer, [writer.add_part("obj", body.encode())])
}

///|
test "structured image-free figure emits its literal alternative in order" {
  let result = write_bytes(
    image_free_alternative_fixture("Reference &copy; &#169; &#xA9; ©", "plain"),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "Opening\n\n*Reference &amp;copy; &amp;#169; &amp;#xA9; ©*\n\nClosing\n",
  )
  assert_true(result.files.is_empty() && result.warnings.is_empty())
  assert_eq(result.images, 0)
  assert_eq(result.tables, 0)
}

///|
test "image-free figure alternatives honor original image ownership and modes" {
  for images in ["zip", "embed", "none"] {
    let options = { ..MarkdownOptions::new(), images, }
    for mode in ["sibling", "same-image", "unowned"] {
      let result = write_bytes(
        image_free_alternative_fixture("Figure reference", mode),
        options,
      )
      assert_eq(result.markdown.contains("*Figure reference*"), mode == "sibling")
      assert_eq(result.images, if images == "none" { 0 } else { 1 })
      assert_eq(result.files.length(), if images == "zip" { 1 } else { 0 })
      assert_true(result.warnings.is_empty())
    }
  }
}

///|
test "image-free alternative output leaves unsupported boundaries unchanged" {
  let options = MarkdownOptions::new()
  for mode in ["standalone", "data", "text", "empty-run"] {
    let result = write_bytes(
      image_free_alternative_fixture("Figure reference", mode),
      options,
    )
    assert_eq(
      result.markdown,
      if mode == "standalone" { "\n" } else { "Opening\n\nClosing\n" },
    )
  }
  for alt in [" ", "\u{00a0}", "Reference\n- body", "Reference\rNext"] {
    let result = write_bytes(image_free_alternative_fixture(alt, "plain"), options)
    assert_eq(result.markdown, "Opening\n\nClosing\n")
  }
}


///|
test "image-free figure preserves GFM URL query spelling or falls back" {
  let options = MarkdownOptions::new()
  let url = "https://example.org/a?a=1&b=2"
  let result = write_bytes(image_free_alternative_fixture(url, "plain"), options)
  assert_eq(result.markdown, "Opening\n\n*" + url + "*\n\nClosing\n")
  for url in ["https://example.org/?q=&copy;", "https://example.org/a_b"] {
    let result = write_bytes(image_free_alternative_fixture(url, "plain"), options)
    assert_eq(result.markdown, "Opening\n\nClosing\n")
  }
}
