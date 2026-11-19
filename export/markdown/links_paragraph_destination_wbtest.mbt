///|
test "ordinary paragraph links protect unsafe delimiters without rewriting normal URIs" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  let urls = [
    (
      "https://example.com/a)b%7Cc?q=&copy;",
      "<https://example.com/a)b%7Cc?q=&amp;copy;>",
    ),
    ("https://example.com/a(b", "<https://example.com/a(b>"),
    ("https://example.com/a b", "https://example.com/a%20b"),
    ("https://example.com/a\\)b", "<https://example.com/a%5C)b>"),
    ("https://example.com/a<b>", "https://example.com/a%3Cb%3E"),
    ("https://example.com/a%20%5C?q=x&y=z", "https://example.com/a%20%5C?q=x&y=z"),
    ("https://example.com/a(b(c)d)[x]", "https://example.com/a(b(c)d)[x]"),
    ("https://example.com/q?x=&notarealentity;", "https://example.com/q?x=&notarealentity;"),
    (
      "https://example.com/q?x=&#35;&#x20;",
      "https://example.com/q?x=&amp;#35;&amp;#x20;",
    ),
  ]
  let expected = StringBuilder()
  for i, (url, destination) in urls {
    let y : Float = 20 + Float::from_int(i) * 18
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("Open [item]", 20, y, 72)
    body.link(19, y - 10, 80, 16, url)
    if i > 0 {
      expected.write_string("\n\n")
    }
    expected.write_string("[Open \\[item\\]](" + destination + ")")
  }
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, expected.to_string() + "\n")
  assert_true(result.files.is_empty())
  assert_true(result.warnings.is_empty())
}

///|
test "single marked and inferred paragraphs keep a literal bang before a link" {
  for marked in [false, true] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    if marked {
      body.mark(@core.MARK_PARAGRAPH, "")
    }
    body.fill_text("!", 20, 38, 5)
    body.mark(@core.MARK_WRAP, "")
    body.fill_text("Read this", 28, 38, 48)
    body.link(27, 28, 55, 16, "https://example.com/a(b")
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [hash]),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, "&#33;[Read this](<https://example.com/a(b>)\n")
  }
}

///|
test "a drawn exclamation remains text across empty styled and linked runs" {
  for (empty_styles, separator) in [
    (["italic"], false),
    (["bold"], false),
    (["mono"], false),
    (["linked"], false),
    (["italic", "linked", "bold", "mono"], false),
    (["italic", "mono"], true),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    let italic = body.add_font({
      hash: None, family: "sans-serif", weight: 400, style: 1,
    })
    let bold = body.add_font({
      hash: None, family: "sans-serif", weight: 700, style: 0,
    })
    let mono = body.add_font({
      hash: None, family: "Courier New", weight: 400, style: 0,
    })
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("!", 16, 45, 5)
    for i, style in empty_styles {
      let x : Float = 30 + Float::from_int(i) * 10
      body.mark(@core.MARK_WRAP, "")
      let font = match style {
        "italic" => italic
        "bold" => bold
        "mono" => mono
        _ => 0
      }
      body.font(font, 10)
      body.fill_text("", x, 45, 0)
      if style == "linked" { body.link(x - 1, 36, 9, 16, "#empty") }
    }
    body.mark(if separator { @core.MARK_LINE } else { @core.MARK_WRAP }, "")
    body.font(0, 10)
    body.fill_text("Read", 90, 45, 30)
    body.link(89, 36, 35, 16, "../a(b")
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [hash]), MarkdownOptions::new())
    let prefix = if separator { "! " } else { "&#33;" }
    assert_eq(result.markdown, prefix + "[Read](<../a(b>)\n")
  }
}

///|
test "root heading links preserve their destination and a literal bang" {
  for (marked, bang) in [(true, false), (false, false), (true, true)] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.font(0, 24)
    if marked {
      body.mark(@core.MARK_HEADING, "2")
    }
    if bang {
      body.fill_text("!", 18, 63, 8)
      body.mark(@core.MARK_WRAP, "")
    }
    let x : Float = if bang { 42 } else { 18 }
    body.fill_text("Open [item]", x, 63, 101)
    body.link(x - 1, 48, 116, 30, "https://example.com/a)b%7Cc")
    body.font(0, 10)
    if marked {
      body.mark(@core.MARK_PARAGRAPH, "")
    }
    body.fill_text("First body line", 17, 111, 100)
    if marked {
      body.mark(@core.MARK_PARAGRAPH, "")
    }
    body.fill_text("Second body line", 17, 154, 105)
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [hash]),
      MarkdownOptions::new(),
    )
    let heading = if marked { "## " } else { "# " }
    let prefix = if bang { "&#33;" } else { "" }
    assert_eq(
      result.markdown,
      heading + prefix + "[Open \\[item\\]](<https://example.com/a)b%7Cc>)\n\nFirst body line\n\nSecond body line\n",
    )
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
}
