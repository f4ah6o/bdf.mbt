///|
test "marked mixed lists preserve three levels and the order of visible items" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_LIST, "ordered")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("Outer", 20, 25, 28)
  body.mark(@core.MARK_LIST, "bullet")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("◦", 33, 47, 8)
  body.mark(@core.MARK_LINE, "")
  body.fill_text("Middle", 50, 47, 33)
  body.mark(@core.MARK_LIST, "ordered")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("Deep", 65, 69, 25)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_LIST_ITEM, "")
  body.fill_text("Sibling", 20, 91, 30)
  body.mark(@core.MARK_END, "")
  let leading = writer.add_part("obj", body.encode())
  let next = markdown_code_object()
  next.mark(@core.MARK_LIST, "ordered")
  next.mark(@core.MARK_LIST_ITEM, "")
  next.fill_text("Fresh list", 20, 113, 40)
  next.mark(@core.MARK_END, "")
  let trailing = writer.add_part("obj", next.encode())
  let result = write_bytes(
    figure_alt_document(writer, [leading, trailing]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "1. Outer\n   - Middle\n     1. Deep\n2. Sibling\n\n<!-- -->\n\n1. Fresh list\n",
  )
}

///|
test "superscripts and subscripts join adjacent text and keep literal characters" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_PARAGRAPH, "")
  body.font(0, 12)
  body.fill_text("x", 20, 40, 6)
  body.mark(@core.MARK_LINE, "")
  body.font(0, 8)
  body.fill_text("2", 26, 36, 4)
  body.mark(@core.MARK_LINE, "")
  body.font(0, 12)
  body.fill_text(" and H", 30, 40, 30)
  body.mark(@core.MARK_LINE, "")
  body.font(0, 8)
  body.fill_text("[2]", 60, 42, 11)
  body.mark(@core.MARK_LINE, "")
  body.font(0, 12)
  body.fill_text("O", 71, 40, 7)
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "x<sup>2</sup> and H<sub>\\[2\\]</sub>O\n")
}

///|
test "nested quotations keep written link syntax literal and escape actual links" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_PARAGRAPH, "quote quote")
  body.fill_text("[plain](#ordinary) !", 20, 30, 70)
  body.mark(@core.MARK_WRAP, "")
  body.fill_text("Read", 90, 30, 20)
  body.link(89, 19, 22, 20, "#target)a")
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  let bytes = figure_alt_document(writer, [object])
  for internal_links in [false, true] {
    let result = write_bytes(bytes, {
      ..MarkdownOptions::new(),
      internal_links,
    })
    let suffix = if internal_links {
      "&#33;[Read](<#target)a>)"
    } else {
      "!Read"
    }
    assert_eq(result.markdown, "> > \\[plain\\](#ordinary) " + suffix + "\n")
  }
}

///|
test "embedded bold before a plain comma survives other ambiguous runs" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("font", markdown_test_bold_sfnt(700))
  let body = markdown_code_object()
  let bold = body.add_font({
    hash: Some(hash),
    family: "serif",
    weight: 400,
    style: 0,
  })
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Keep", 20, 40, 25)
  body.mark(@core.MARK_LINE, "")
  body.font(bold, 10)
  body.fill_text("bold", 50, 40, 22)
  body.mark(@core.MARK_WRAP, "")
  body.font(0, 10)
  body.fill_text(",", 72, 40, 4)
  body.mark(@core.MARK_WRAP, "")
  body.fill_text(" ", 76, 40, 5)
  body.mark(@core.MARK_WRAP, "")
  body.fill_text("please", 81, 40, 27)
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Second paragraph", 20, 70, 67)
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "Keep **bold**, please\n\nSecond paragraph\n")
}
