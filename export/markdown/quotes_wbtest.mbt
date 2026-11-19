///|
test "a single explicitly marked root quote uses blockquote output" {
  let writer = @core.DocumentWriter::new()
  let builder = markdown_code_object()
  markdown_code_paragraph(builder, "Single [quote]", 40, mark="quote")
  let object = writer.add_part("obj", builder.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "> Single \\[quote\\]\n")
  assert_true(result.warnings.is_empty())
}

///|
test "explicit root quotes retain nesting and literal quoted code" {
  let writer = @core.DocumentWriter::new()
  let builder = markdown_code_object()
  let paragraphs = [
    ("", "Before"),
    ("quote", "Outer"),
    ("quote quote", "Inner [quoted]"),
    ("quote quote", "Inner again"),
    ("quote", "Back to outer"),
    ("quote code", "  x `y`"),
    ("code quote", ""),
    ("quote code", "  ```"),
    ("quote", "After code"),
    ("", "After"),
  ]
  for index, paragraph in paragraphs {
    let (mark, text) = paragraph
    markdown_code_paragraph(
      builder,
      text,
      20 + Float::from_int(index) * 20,
      mark~,
    )
  }
  let object = writer.add_part("obj", builder.encode())
  let result = write_bytes(figure_alt_document(writer, [object]), {
    ..MarkdownOptions::new(),
    keep_running: true,
  })
  assert_eq(
    result.markdown,
    "Before\n\n> Outer\n>\n> > Inner \\[quoted\\]\n> >\n> > Inner again\n" +
    ">\n> Back to outer\n>\n> ````\n>   x `y`\n>\n>   ```\n> ````\n" +
    ">\n> After code\n\nAfter\n",
  )
  assert_true(result.files.is_empty())
  assert_true(result.warnings.is_empty())
}

///|
test "Markdown does not split quote MARKs at a BOM" {
  let writer = @core.DocumentWriter::new()
  let builder = markdown_code_object()
  markdown_code_paragraph(builder, "Quote text", 45, mark="quote\u{FEFF}quote")
  let object = writer.add_part("obj", builder.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "Quote text\n")
}

///|
test "Markdown splits quote MARKs at NEL" {
  let writer = @core.DocumentWriter::new()
  let builder = markdown_code_object()
  markdown_code_paragraph(builder, "Quote text", 45, mark="quote\u{0085}quote")
  let object = writer.add_part("obj", builder.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "> > Quote text\n")
}
