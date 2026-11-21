///|
test "markdown recognizes page numbers without swallowing ordinary text" {
  for
    text in [
      "1", "- 3 -", "Page 3", "3 / 12", "3 of 12", "p. 3", "3 ページ", "第3頁",
      "IV", "pg. 3／12頁", "\u{00A0}Page 3\u{2003}", "\u{000B}iv\u{000C}",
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
fn markdown_running_fixture(
  kind : String,
  tagged~ : Bool = true,
) -> Bytes raise {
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
    for (text, y) in [
      (title, 50.0F),
      ("Body " + (index + 1).to_string(), 200.0F),
      ("Page " + (index + 1).to_string(), 780.0F),
    ] {
      if tagged {
        obj.mark(@core.MARK_PARAGRAPH, "")
      }
      obj.fill_text(text, 20.0F, y, 100.0F)
      if tagged {
        obj.mark(@core.MARK_END, "")
      }
    }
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

///|
test "page number wrappers allow Go ASCII whitespace before Arabic numerals" {
  for
    label in [
      "[\t3]", "(-\t4 / 12)", "[\u{000C}3]", "[\r\n3]", "[\t3頁]", "[\t3頁\t/9]",
      "[\t3 of 9ページ]",
    ] {
    assert_true(markdown_is_page_number(label), msg=label)
  }
  for
    label in [
      "[\tiv]", "[\tPage 3]", "[\u{000B}3]", "[\u{00A0}3]", "[\u{2003}3]", "[\t3頁\t]",
      "[\t3 of 9ページ\t]", "[3頁\t]", "[\t3頁\u{00A0}/9]",
    ] {
    assert_false(markdown_is_page_number(label), msg=label)
  }
}

///|
test "ASCII whitespace in page numbers is recognized only in fixed view margins" {
  for
    (label, is_number) in [
      ("[\t3]", true),
      ("(-\t4 / 12)", true),
      ("[\t3頁\t/9]", true),
      ("[\t3頁\t]", false),
      ("[\t3 of 9ページ\t]", false),
      ("Page\u{000C}3", true),
      ("3\u{000C}頁", true),
      ("3 /\u{000C}12", true),
      ("3 of 12\u{000C}ページ", true),
      ("Page\u{00A0}3", false),
      ("3\u{00A0}頁", false),
      ("3 /\u{2003}12", false),
      ("3 of 12\u{00A0}ページ", false),
    ] {
    for (kind, margin) in [("fixed", true), ("fixed", false), ("scroll", true)] {
      let writer = @core.DocumentWriter::new()
      let body = markdown_code_object()
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text(label, 20, if margin { 15 } else { 65 }, 60)
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("Body text", 20, 125, 60)
      body.mark(@core.MARK_END, "")
      let hash = writer.add_part("obj", body.encode())
      writer.add_view(
        Json::object({
          "id": Json::string("main"),
          "kind": Json::string(kind),
          "pages": Json::array([
            Json::object({
              "w": Json::number(230),
              "h": Json::number(220),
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
      let input = writer.write_single()
      let kept = markdown_escape(label) + "\n\nBody text\n"
      let default = if kind == "fixed" && margin && is_number {
        "Body text\n"
      } else {
        kept
      }
      assert_eq(write_bytes(input, MarkdownOptions::new()).markdown, default)
      assert_eq(
        write_bytes(input, { ..MarkdownOptions::new(), keep_running: true, }).markdown,
        kept,
      )
    }
  }
}

///|
test "markdown preserves untagged margin text and numbers" {
  let input = markdown_running_fixture("fixed", tagged=false)
  let options = MarkdownOptions::new()
  let output = write_bytes(input, options).markdown
  assert_eq(
    output,
    write_bytes(input, { ..options, keep_running: true, }).markdown,
  )
  for
    text in [
      "Chapter 2", "Chapter 3", "Alternate heading", "Page 1", "Page 4", "Body 4",
    ] {
    assert_true(output.contains(text), msg=text)
  }
}
