///|
test "markdown recognizes page numbers without swallowing ordinary text" {
  for
    text in [
      "1", "- 3 -", "Page 3", "3 / 12", "3 of 12", "p. 3", "3 ページ", "第3頁",
      "IV", "pg. 3／12頁",
    ] {
    assert_true(markdown_is_page_number(text), msg=text)
  }
  for
    text in [
      "", "Page", "Page 12345", "Chapter 3", "i v", "Page 3a", "Page 1 / x", "１２",
      "()",
    ] {
    assert_false(markdown_is_page_number(text), msg=text)
  }
  assert_eq(markdown_running_normalize("Report 2026 / 17"), "Report # / #")
}

///|
fn markdown_running_fixture(kind : String) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let pages : Array[Json] = []
  for
    index, title in [
      "Cover title", "Chapter 2", "Chapter 3", "Alternate heading",
    ] {
    let obj = @core.ObjectBuilder::new()
    let font = obj.add_font({
      hash: None,
      family: "sans-serif",
      weight: 400,
      style: 0,
    })
    obj.font(font, 10.0F)
    obj.mark(@core.MARK_PARAGRAPH, "")
    obj.fill_text(title, 20.0F, 50.0F, 100.0F)
    obj.mark(@core.MARK_END, "")
    obj.mark(@core.MARK_PARAGRAPH, "")
    obj.fill_text("Body " + (index + 1).to_string(), 20.0F, 200.0F, 100.0F)
    obj.mark(@core.MARK_END, "")
    obj.mark(@core.MARK_PARAGRAPH, "")
    obj.fill_text("Page " + (index + 1).to_string(), 20.0F, 780.0F, 100.0F)
    obj.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", obj.encode())
    pages.push(
      Json::object({
        "w": Json::number(600),
        "h": Json::number(800),
        "layers": Json::array([
          Json::object({
            "role": Json::string("body"),
            "obj": Json::string(hash),
          }),
        ]),
      }),
    )
  }
  writer.add_view(
    Json::object({
      "id": Json::string("pages"),
      "kind": Json::string(kind),
      "pages": Json::array(pages),
    }),
  )
  writer.write_single()
}

///|
test "markdown suppresses repeated margin text and page numbers only in page views" {
  let data = markdown_running_fixture("fixed")
  let normal = write_bytes(data, MarkdownOptions::new()).markdown
  assert_true(normal.contains("Cover title"))
  for
    text in ["Chapter 2", "Chapter 3", "Alternate heading", "Page 1", "Page 4"] {
    assert_false(normal.contains(text), msg=text + ": " + normal)
  }
  for text in ["Body 1", "Body 2", "Body 3", "Body 4"] {
    assert_true(normal.contains(text), msg=text)
  }
  let kept = write_bytes(data, { ..MarkdownOptions::new(), keep_running: true, }).markdown
  for
    text in [
      "Cover title", "Chapter 2", "Chapter 3", "Alternate heading", "Page 1", "Page 4",
    ] {
    assert_true(kept.contains(text), msg=text)
  }
  let scroll = write_bytes(
      markdown_running_fixture("scroll"),
      MarkdownOptions::new(),
    ).markdown
  assert_true(scroll.contains("Chapter 2"))
  assert_true(scroll.contains("Page 4"))
}

///|
test "markdown running-text output matches the upstream synthetic fixture" {
  let input = @base64.decode(RUNNING_UPSTREAM_BDF[:])
  let normal = write_bytes(input, MarkdownOptions::new())
  let kept = write_bytes(input, {
    ..MarkdownOptions::new(),
    keep_running: true,
  })
  assert_eq(normal.markdown, RUNNING_UPSTREAM_DEFAULT)
  assert_eq(kept.markdown, RUNNING_UPSTREAM_KEEP)
}

///|
test "markdown running text follows the upstream Word fixture" {
  let input = @base64.decode(RUNNING_UPSTREAM_DOCX_BDF[:])
  let options = { ..MarkdownOptions::new(), views: ["pages"], skip_roles: [], }
  let normal = write_bytes(input, options).markdown
  let kept = write_bytes(input, { ..options, keep_running: true, }).markdown
  for text in ["BDF test document", "Page 1"] {
    assert_false(normal.contains(text), msg=text)
    assert_true(kept.contains(text), msg=text)
  }
  assert_true(normal.contains("Text and paragraphs"))
}

///|
test "markdown removes a single page number even without a repeated header" {
  let writer = @core.DocumentWriter::new()
  let obj = @core.ObjectBuilder::new()
  let font = obj.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 0,
  })
  obj.font(font, 10.0F)
  obj.mark(@core.MARK_PARAGRAPH, "")
  obj.fill_text("Main body", 20.0F, 200.0F, 100.0F)
  obj.mark(@core.MARK_END, "")
  obj.mark(@core.MARK_PARAGRAPH, "")
  obj.fill_text("Page 4 of 9", 20.0F, 780.0F, 100.0F)
  obj.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", obj.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("pages"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(600),
          "h": Json::number(800),
          "layers": Json::array([
            Json::object({
              "role": Json::string("body"),
              "obj": Json::string(hash),
            }),
          ]),
        }),
      ]),
    }),
  )
  let data = writer.write_single()
  assert_eq(write_bytes(data, MarkdownOptions::new()).markdown, "Main body\n")
  assert_true(
    write_bytes(data, { ..MarkdownOptions::new(), keep_running: true, }).markdown.contains(
      "Page 4 of 9",
    ),
  )
}
