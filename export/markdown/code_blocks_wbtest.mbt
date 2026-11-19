///|
fn markdown_code_object() -> @core.ObjectBuilder raise {
  let b = @core.ObjectBuilder::new()
  let font = b.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 0,
  })
  b.font(font, 10)
  b
}

///|
fn markdown_code_paragraph(
  b : @core.ObjectBuilder,
  text : String,
  y : Float,
  mark~ : String = "code",
) -> Unit {
  b.mark(0, mark)
  b.fill_text(text, 10, y, 70)
  b.mark(11, "")
}

///|
test "a single marked root paragraph selects structured Markdown" {
  let writer = @core.DocumentWriter::new()
  let b = markdown_code_object()
  markdown_code_paragraph(b, "  one  ", 40)
  let object = writer.add_part("obj", b.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "```\n  one\n```\n")
}

///|
test "explicit Markdown code preserves literal text and reordered figures" {
  let writer = @core.DocumentWriter::new()
  let b = markdown_code_object()
  let png = b"\x89PNG\r\n\x1a\n"
  let hash = writer.add_part("img", png)
  let image = b.add_image(hash)
  markdown_code_paragraph(b, "before", 25, mark="")
  b.mark(0, "code")
  b.fill_text("  x `y`", 10, 30, 70)
  b.mark(1, "")
  b.fill_text("wrapped  ", 10, 40, 70)
  b.mark(11, "")
  markdown_code_paragraph(b, "   ```", 50)
  b.mark(10, "example")
  b.image(image, 0, 0, 1, 1)
  b.mark(11, "")
  markdown_code_paragraph(b, "literal []", 70)
  markdown_code_paragraph(b, "after", 80, mark="")
  let object = writer.add_part("obj", b.encode())
  let data = figure_alt_document(writer, [object])
  let name = "images/" + hash[:16].to_owned() + ".png"
  for mode in ["zip", "none"] {
    let result = write_bytes(data, { ..MarkdownOptions::new(), images: mode, })
    let picture = if mode == "zip" {
      "![example](" + name + ")\n\n"
    } else {
      ""
    }
    assert_eq(
      result.markdown,
      "before\n\n````\n  x `y` wrapped\n   ```\n````\n\n" +
      picture +
      "```\nliteral []\n```\n\nafter\n",
    )
    assert_eq(result.views, 1)
    assert_eq(result.tables, 0)
    assert_true(result.warnings.is_empty())
    if mode == "zip" {
      assert_eq(result.images, 1)
      assert_eq(result.files.length(), 1)
      assert_eq(result.files[0].name, name)
      assert_eq(result.files[0].bytes, png)
    } else {
      assert_eq(result.images, 0)
      assert_true(result.files.is_empty())
    }
  }
}

///|
test "only unquoted root code is fenced and fences stop at page boundaries" {
  let writer = @core.DocumentWriter::new()
  let first = markdown_code_object()
  markdown_code_paragraph(first, "one", 35)
  let second = markdown_code_object()
  markdown_code_paragraph(second, "two", 35)
  markdown_code_paragraph(second, "quoted", 45, mark="code quote")
  second.mark(7, "bullet")
  second.mark(8, "")
  markdown_code_paragraph(second, "nested", 55)
  second.mark(11, "")
  second.mark(11, "")
  let objects = [first, second].map(b => writer.add_part("obj", b.encode()))
  let result = write_bytes(figure_alt_document(writer, objects), {
    ..MarkdownOptions::new(),
    keep_running: true,
  })
  assert_eq(
    result.markdown,
    "```\none\n```\n\n```\ntwo\n```\n\nquoted\n\n- nested\n",
  )
}

///|
test "unmarked text remains a paragraph before explicit code" {
  let writer = @core.DocumentWriter::new()
  let b = markdown_code_object()
  b.fill_text("unmarked", 10, 25, 70)
  markdown_code_paragraph(b, "code", 65)
  let object = writer.add_part("obj", b.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "unmarked\n\n```\ncode\n```\n")
}

///|
test "an empty code run keeps its line in a single fence" {
  let writer = @core.DocumentWriter::new()
  let b = markdown_code_object()
  markdown_code_paragraph(b, "before", 20, mark="")
  markdown_code_paragraph(b, "first", 30)
  markdown_code_paragraph(b, "", 40)
  markdown_code_paragraph(b, "last", 50)
  markdown_code_paragraph(b, "after", 60, mark="")
  let object = writer.add_part("obj", b.encode())
  let result = write_bytes(figure_alt_document(writer, [object]), {
    ..MarkdownOptions::new(),
    keep_running: true,
  })
  assert_eq(result.markdown, "before\n\n```\nfirst\n\nlast\n```\n\nafter\n")
}
