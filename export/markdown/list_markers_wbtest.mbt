///|
test "explicit root list uses its independent drawn markers exactly once" {
  for (kind, markers, expected) in [
    ("ordered", ["4.", "5."], "4. First topic\n5. Second topic\n"),
    ("bullet", ["•", "◦"], "- First topic\n- Second topic\n"),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_LIST, kind)
    for i, topic in ["First topic", "Second topic"] {
      let y : Float = 20 + Float::from_int(i) * 20
      body.mark(@core.MARK_LIST_ITEM, "")
      body.fill_text(markers[i], 12, y, 12)
      body.mark(@core.MARK_LINE, "")
      body.fill_text(topic, 40, y, 60)
    }
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [hash]),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, expected)
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
}

///|
test "unproven root list markers retain literal numbers and punctuation" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_LIST, "ordered")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("3", 10, 30, 8)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("participants", 42, 30, 51)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("6. begins this sentence", 10, 50, 92)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("7.", 10, 70, 10)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("different painted line", 42, 80, 71)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("8.", 10, 100, 10)
  body.link(10, 89, 15, 16, "https://example.com/numeral")
  body.mark(@core.MARK_LINE, "")
  body.fill_text("linked numeral", 42, 100, 71)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "1. 3 participants\n\n1. 6. begins this sentence\n\n1. 7. different painted line\n\n" +
    "1. [8.](https://example.com/numeral) linked numeral\n",
  )
}

///|
test "a marked root list preserves linked emphasis, continuations and nested items" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  let italic = body.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 1,
  })
  body.mark(@core.MARK_LIST, "ordered")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("9)", 10, 20, 12)
  body.mark(@core.MARK_LINE, "")
  body.font(italic, 10)
  body.fill_text("Read this", 35, 20, 36)
  body.link(35, 9, 40, 16, "https://example.com/topic")
  body.mark(@core.MARK_LINE, "")
  body.font(0, 10)
  body.fill_text("carefully", 35, 38, 40)
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Continuation", 35, 55, 60)
  body.mark(@core.MARK_LIST, "bullet")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("•", 34, 75, 8)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("Nested", 50, 75, 27)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("10.", 10, 96, 14)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("Next", 35, 96, 20)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "9. [*Read this*](https://example.com/topic) carefully\n\n" +
    "   Continuation\n   - Nested\n10. Next\n",
  )
}

///|
test "a structured list keeps marker-like item text and a linked numeral" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_LIST, "ordered")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("4.", 12, 20, 12)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("First topic", 42, 20, 60)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("2026.\tReport title", 12, 40, 75)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("6.", 12, 60, 12)
  body.mark(@core.MARK_WRAP, "")
  body.fill_text(" without a marker boundary", 42, 60, 82)
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("7.", 12, 80, 12)
  body.link(11, 70, 17, 16, "https://example.com/a)b%7Cc")
  body.mark(@core.MARK_LINE, "")
  body.fill_text("is linked prose", 42, 80, 67)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "4. First topic\n5. 2026\\.\tReport title\n6. 6\\. without a marker boundary\n" +
    "7. [7.](<https://example.com/a)b%7Cc>) is linked prose\n",
  )
}
