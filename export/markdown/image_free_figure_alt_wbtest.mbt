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
      assert_eq(result.markdown.contains("*Figure reference*"), mode == "sibling" || mode == "unowned")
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

///|
fn page_outside_image_fixture(later : String, missing~ : Bool = false) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  let image = body.add_image(if missing {
    "00000000000000000000000000000000"
  } else {
    writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  })
  markdown_code_paragraph(body, "Opening", 15, mark="")
  body.mark(@core.MARK_FIGURE, "Actual image")
  body.image(image, 12, 25, 30, 15)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_END, "")
  body.save()
  body.clip_rect(1, 1, 90, 70)
  body.image_sub(image, 0, 0, 10, 10, 12, 43, 30, 15)
  body.restore()
  if later == "lists" {
    sheet_data_list(body, "8.", "Eight", 55)
  }
  body.mark(@core.MARK_FIGURE, "Reference &copy;")
  if later != "lists" {
    body.link(10, 40, 45, 25, "https://example.test/unrelated")
  }
  body.fill_rect(12, 45, 30, 15)
  body.mark(@core.MARK_END, "")
  match later {
    "use" | "use-at" => {
      let leaf = @core.ObjectBuilder::new()
      leaf.fill_rect(1, 1, 2, 2)
      let child = body.add_object(writer.add_part("obj", leaf.encode()), (1, 1, 2, 2))
      if later == "use" {
        body.use_object(child)
      } else {
        body.use_object_at(child, 1, 1)
      }
    }
    "mask" => {
      body.mask_begin(0, 0, b"")
      body.mask_end()
    }
    "actual" => body.mark(@core.MARK_ALT_TEXT, "Replacement")
    "ext" => body.ext(b"opaque")
    "unknown-mark" => body.mark(255, "unknown")
    "lists" => sheet_data_list(body, "3.", "Three", 75)
    "unknown-owner" => {
      body.mark(@core.MARK_FIGURE, "Outer")
      body.mark(@core.MARK_FIGURE, "Inner")
      body.image(image, 12, 76, 30, 15)
      body.mark(@core.MARK_END, "")
      body.mark(@core.MARK_END, "")
    }
    _ => ()
  }
  markdown_code_paragraph(body, "Closing", 95, mark="")
  if later == "unclosed" {
    body.mark(@core.MARK_FIGURE, "Unclosed")
  }
  figure_alt_document(writer, [writer.add_part("obj", body.encode())])
}

///|
test "root direct image and crop preserve a separate figure caption in every image mode" {
  for images in ["zip", "embed", "none"] {
    let options = { ..MarkdownOptions::new(), images, }
    let result = write_bytes(page_outside_image_fixture(""), options)
    assert_true(result.markdown.contains("*Reference &amp;copy;*\n\nClosing"))
    assert_false(result.markdown.contains("example.test"))
    assert_eq(result.images, if images == "none" { 0 } else { 1 })
    assert_eq(result.files.length(), if images == "zip" { 1 } else { 0 })
    assert_true(result.warnings.is_empty())
    let missing = write_bytes(page_outside_image_fixture("", missing=true), options)
    assert_true(missing.markdown.contains("*Reference &amp;copy;*\n\nClosing"))
    assert_true(missing.files.is_empty())
    assert_eq(missing.warnings.is_empty(), images == "none")
  }
}

///|
test "a later uncertain command or owner invalidates the outside image proof" {
  for later in [
    "use", "use-at", "mask", "actual", "ext", "unknown-mark", "unclosed",
    "unknown-owner",
  ] {
    for images in ["zip", "embed", "none"] {
      let result = write_bytes(
        page_outside_image_fixture(later),
        { ..MarkdownOptions::new(), images, },
      )
      assert_eq(
        (later, images, result.markdown.contains("*Reference")),
        (later, images, false),
      )
    }
  }
}

///|
test "a restored figure caption keeps neighboring list starts independent" {
  for images in ["zip", "embed", "none"] {
    let result = write_bytes(
      page_outside_image_fixture("lists"),
      { ..MarkdownOptions::new(), images, },
    )
    assert_true(
      result.markdown.contains("8. Eight\n\n*Reference &amp;copy;*\n\n3. Three"),
    )
  }
}
