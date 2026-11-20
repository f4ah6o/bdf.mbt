///|
fn markdown_alt_text_lf_fixture(
  text : String,
  mode~ : String = "plain",
  list_before~ : Bool = false,
) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  if list_before {
    body.mark(@core.MARK_LIST, "")
    for (y, label) in [(20.0F, "First"), (32.0F, "Second")] {
      body.mark(@core.MARK_LIST_ITEM, "")
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text(label, 10, y, 30)
    }
    body.mark(@core.MARK_END, "")
  }
  if mode == "styled" {
    let bold = body.add_font({
      hash: None,
      family: "sans-serif",
      weight: 700,
      style: 0,
    })
    body.font(bold, 10)
  }
  body.mark(@core.MARK_PARAGRAPH, if mode == "quote" { "quote" } else { "" })
  if mode != "drawn" {
    body.mark(@core.MARK_ALT_TEXT, text)
  }
  body.fill_text(
    if mode == "drawn" {
      text
    } else {
      "Drawing placeholder"
    },
    10,
    55,
    70,
  )
  if mode == "link" {
    body.link(8, 40, 80, 20, "https://example.org/cases")
  } else if mode == "internal" {
    body.link(8, 40, 80, 20, "#page=2")
  } else if mode == "multi" {
    body.mark(@core.MARK_LINE, "")
    body.fill_text("more", 10, 64, 30)
  }
  body.mark(@core.MARK_END, "")
  if mode != "guess" {
    let normal = body.add_font({
      hash: None,
      family: "sans-serif",
      weight: 400,
      style: 0,
    })
    body.font(normal, 10)
    markdown_code_paragraph(body, "After", 85, mark="")
  }
  figure_alt_document(writer, [writer.add_part("obj", body.encode())])
}

///|
test "Markdown keeps a safe root ALT_TEXT LF after LIST separation" {
  for list_before in [false, true] {
    let result = write_bytes(
      markdown_alt_text_lf_fixture(
        "Case A <tag> [text] `code`\n−x when negative",
        list_before~,
      ),
      MarkdownOptions::new(),
    )
    let prefix = if list_before { "- First\n\n- Second\n\n" } else { "" }
    assert_eq(
      result.markdown,
      prefix +
      "Case A \\<tag\\> \\[text\\] \\`code\\`\n−x when negative\n\nAfter\n",
    )
    assert_eq(result.images, 0)
    assert_eq(result.tables, 0)
    assert_true(result.warnings.is_empty())
    assert_true(result.files.is_empty())
  }
}

///|
test "Markdown keeps legacy ALT_TEXT where an LF could change structure or style" {
  for
    (text, baseline) in [
      ("1.\nCase B", "1\\. Case B"),
      ("-\nCase B", "\\- Case B"),
      ("Case A\n# Heading", "Case A # Heading"),
      ("Case A\n===", "Case A ==="),
      ("Case A\n---", "Case A ---"),
      ("Case A\n1. Item", "Case A 1. Item"),
      ("Case A\n-\tItem", "Case A -\tItem"),
      ("Case A\n    indented", "Case A     indented"),
      ("Case A\n\tindented", "Case A \tindented"),
      ("Case A  \nCase B", "Case A   Case B"),
      ("Case A\n\nCase B", "Case A \nCase B"),
      ("Case A\rCase B", "Case A\rCase B"),
      ("Case A\r\nCase B", "Case A\r Case B"),
      ("Case A\nCase B\u{2028}Case C", "Case A Case B\u{2028}Case C"),
    ] {
    let result = write_bytes(
      markdown_alt_text_lf_fixture(text),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, baseline + "\n\nAfter\n")
  }
  for
    (mode, baseline) in [
      ("link", "[Case A Case B](https://example.org/cases)"),
      ("internal", "Case A Case B"),
      ("drawn", "Case A Case B"),
      ("styled", "**Case A Case B**"),
      ("multi", "Case A Case B more"),
      ("quote", "> Case A Case B"),
    ] {
    let result = write_bytes(
      markdown_alt_text_lf_fixture("Case A\nCase B", mode~),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, baseline + "\n\nAfter\n")
  }
}

///|
test "Markdown ALT_TEXT LF does not change internal link policy or guessed prose" {
  let options = MarkdownOptions::new()
  let linked = write_bytes(
    markdown_alt_text_lf_fixture("Case A\nCase B", mode="internal"),
    { ..options, internal_links: true, },
  )
  assert_eq(linked.markdown, "[Case A Case B](#page=2)\n\nAfter\n")
  let guessed = write_bytes(
    markdown_alt_text_lf_fixture("Case A\nCase B", mode="guess"),
    options,
  )
  assert_eq(guessed.markdown, "Case A Case B\n")
}
