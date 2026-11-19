///|
test "ordinary paragraph tab markers stay literal with adjacent links" {
  for (marked, marker, escaped) in [
    (true, "1.", "1\\."),
    (true, "6)", "6\\)"),
    (true, "+", "\\+"),
    (true, "-", "\\-"),
    (false, "9.", "9\\."),
    (false, "-", "\\-"),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    if marked {
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("Before", 20, 12, 35)
      body.mark(@core.MARK_PARAGRAPH, "")
    }
    body.fill_text(marker + "\tRead", 20, 46, 65)
    body.mark(@core.MARK_LINE, "")
    body.fill_text("More [details]", 100, 46, 68)
    body.link(99, 36, 72, 16, "https://example.com/a?x=%5B&y=2")
    if marked {
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("After", 20, 105, 35)
    }
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [hash]), MarkdownOptions::new())
    let text = escaped + "\tRead [More \\[details\\]](https://example.com/a?x=%5B&y=2)"
    let expected = if marked { "Before\n\n" + text + "\n\nAfter\n" } else { text + "\n" }
    assert_eq(result.markdown, expected)
  }
}
