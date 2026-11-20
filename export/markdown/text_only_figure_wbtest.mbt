///|
fn text_only_figure_fixture(
  mode : String,
  label : String,
  before~ : Bool = true,
  alpha~ : Float = 1,
  explicit~ : Bool = true,
) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  if before {
    markdown_code_paragraph(body, "Opening", 15, mark="")
  }
  body.mark(@core.MARK_FIGURE, if mode == "alt" { "Alt" } else { "" })
  body.save()
  body.alpha(alpha)
  if mode == "nested" {
    body.mark(@core.MARK_FIGURE, "")
  }
  if explicit {
    body.mark(@core.MARK_PARAGRAPH, "")
  }
  if mode == "link" {
    body.fill_text("!", 10, 45, 5)
    body.fill_text(label, 15, 45, 55)
    body.link(16, 36, 65, 16, "https://example.org/a)b")
  } else {
    body.fill_text(label, 10, 45, 64)
  }
  body.restore()
  if mode == "nested" {
    body.mark(@core.MARK_END, "")
  }
  if mode == "data" {
    body.mark(@core.MARK_DATA, "missing")
  }
  if mode == "image" {
    let image = body.add_image(writer.add_part("img", b"\x89PNG\r\n\x1a\n"))
    body.image(image, 10, 45, 20, 15)
  }
  body.mark(@core.MARK_END, "")
  if before {
    markdown_code_paragraph(body, "Closing", 80, mark="")
  }
  figure_alt_document(writer, [writer.add_part("obj", body.encode())])
}

///|
test "image-free figures recover ordinary paragraphs with root text protection" {
  for
    (mode, text, expected) in [
      ("plain", "Inventory", "Inventory"),
      ("plain", "1.\tInventory", "1\\.\tInventory"),
      ("plain", "-", "\\-"),
      ("link", "Inventory", "&#33;[Inventory](<https://example.org/a)b>)"),
    ] {
    let result = write_bytes(
      text_only_figure_fixture(mode, text),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, "Opening\n\n" + expected + "\n\nClosing\n")
    assert_true(result.files.is_empty() && result.warnings.is_empty())
    assert_eq(result.images, 0)
    assert_eq(result.tables, 0)
  }
}

///|
test "text-only figure recovery keeps non-eligible output and legacy guesses" {
  for mode in ["alt", "data", "image", "nested"] {
    let result = write_bytes(text_only_figure_fixture(mode, "Inventory"), {
      ..MarkdownOptions::new(),
      images: "none",
    })
    assert_eq(result.markdown, "Opening\n\nClosing\n")
  }
  for label in ["First\r# Heading-looking", "First\nSecond\n# Heading-looking"] {
    let result = write_bytes(
      text_only_figure_fixture("plain", label),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, "Opening\n\nClosing\n")
  }
  for images in ["zip", "embed", "none"] {
    let result = write_bytes(text_only_figure_fixture("image", "Inventory"), {
      ..MarkdownOptions::new(),
      images,
    })
    assert_false(result.markdown.contains("Inventory"))
    assert_eq(result.images, if images == "none" { 0 } else { 1 })
    assert_eq(result.files.length(), if images == "zip" { 1 } else { 0 })
    assert_true(result.warnings.is_empty())
  }
  let empty = write_bytes(
    text_only_figure_fixture("plain", ""),
    MarkdownOptions::new(),
  )
  assert_eq(empty.markdown, "Opening\n\nClosing\n")
  let fallback = write_bytes(
    text_only_figure_fixture("plain", "Inventory", before=false),
    MarkdownOptions::new(),
  )
  assert_eq(fallback.markdown, "Inventory\n")
}

///|
test "text-only figures keep extracted text and links of transparent runs" {
  let options = MarkdownOptions::new()
  for explicit in [false, true] {
    for alpha in [0.0F, 1.0F] {
      let result = write_bytes(
        text_only_figure_fixture("link", "Inventory", alpha~, explicit~),
        options,
      )
      assert_eq(
        result.markdown,
        "Opening\n\n&#33;[Inventory](<https://example.org/a)b>)\n\nClosing\n",
      )
      assert_true(result.files.is_empty() && result.warnings.is_empty())
      assert_eq(result.images, 0)
      assert_eq(result.tables, 0)
    }
  }
}

///|
test "text-only figure links stay with their extracted paragraphs" {
  let first = "https://example.org/first"
  let second = "https://example.org/second"
  let outside = "https://example.org/outside"
  for (second_y, destination) in [(85.0F, second), (45.0F, second), (45.0F, "")] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    markdown_code_paragraph(body, "Opening", 15, mark="")
    body.link(9, 34, 120, 22, outside)
    body.mark(@core.MARK_FIGURE, "")
    body.link(9, 34, 120, 22, outside)
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("First figure", 10, 45, 70)
    body.link(9, 34, 120, 22, first)
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_FIGURE, "")
    body.mark(@core.MARK_FIGURE, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("Nested figure", 10, 45, 70)
    body.link(9, 34, 120, 22, outside)
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_FIGURE, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("Second figure", 10, second_y, 70)
    if destination != "" {
      body.link(9, second_y - 11, 120, 22, destination)
    }
    body.mark(@core.MARK_END, "")
    markdown_code_paragraph(body, "Closing", 125, mark="")
    let result = write_bytes(
      figure_alt_document(writer, [writer.add_part("obj", body.encode())]),
      MarkdownOptions::new(),
    )
    let label = if destination == "" {
      "Second figure"
    } else {
      "[Second figure](https://example.org/second)"
    }
    assert_eq(
      result.markdown,
      "Opening\n\n[First figure](https://example.org/first)\n\n" + label + "\n\nClosing\n",
    )
  }
}
