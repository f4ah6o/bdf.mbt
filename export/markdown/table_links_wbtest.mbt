///|
test "markdown table cells preserve links, line breaks and duplicate cells" {
  let writer = @core.DocumentWriter::new()
  let obj = @core.ObjectBuilder::new()
  let font = obj.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 0,
  })
  obj.font(font, 10.0F)
  obj.mark(@core.MARK_TABLE, "")
  obj.mark(@core.MARK_CELL, "A1 col")
  obj.fill_text("Name", 10.0F, 200.0F, 40.0F)
  obj.mark(@core.MARK_CELL, "B1 col")
  obj.fill_text("Destination", 100.0F, 200.0F, 60.0F)
  obj.mark(@core.MARK_CELL, "A2")
  obj.fill_text("A | B", 10.0F, 240.0F, 40.0F)
  obj.link(10.0F, 230.0F, 40.0F, 20.0F, "https://example.com/")
  obj.mark(@core.MARK_PARAGRAPH, "")
  obj.fill_text("more", 10.0F, 260.0F, 30.0F)
  obj.mark(@core.MARK_CELL, "B2")
  obj.fill_text("internal", 100.0F, 240.0F, 40.0F)
  obj.link(100.0F, 230.0F, 40.0F, 20.0F, "#page=2")
  obj.mark(@core.MARK_CELL, "B2")
  obj.fill_text("tail", 150.0F, 240.0F, 20.0F)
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
  let normal = write_bytes(data, MarkdownOptions::new()).markdown
  let internal = write_bytes(data, {
      ..MarkdownOptions::new(),
      internal_links: true,
    }).markdown
  assert_eq(
    normal, "| Name | Destination |\n|---|---|\n| [A \\| B](https://example.com/)<br>more | internal tail |\n",
  )
  assert_eq(
    internal, "| Name | Destination |\n|---|---|\n| [A \\| B](https://example.com/)<br>more | [internal](#page=2) tail |\n",
  )
}

///|
test "markdown table links match the upstream synthetic fixture" {
  let data = @base64.decode(TABLE_LINKS_UPSTREAM_BDF[:])
  let normal = write_bytes(data, MarkdownOptions::new()).markdown
  let internal = write_bytes(data, {
      ..MarkdownOptions::new(),
      internal_links: true,
    }).markdown
  assert_eq(
    normal,
    TABLE_LINKS_UPSTREAM_DEFAULT,
  )
  assert_eq(
    internal,
    TABLE_LINKS_UPSTREAM_INTERNAL,
  )
}

///|
test "explicit table links preserve complete cell values in normal and wide tables" {
  for wide in [false, true] {
    for
      (name, complete, runs, expected) in [
        ("same", "Label", ["Label"], "[Label](https://example.com/first)"),
        (
          "partial",
          "Canonical Full Value",
          ["Canonical"],
          "Canonical Full Value",
        ),
        (
          "different",
          "Canonical Full Value",
          ["Clipped"],
          "Canonical Full Value",
        ),
        ("empty", "", ["Clipped"], ""),
        (
          "multi-run",
          "First Tail",
          ["First", "Tail"],
          "[First](https://example.com/first) Tail",
        ),
        (
          "multi-link",
          "First Second",
          ["First", "Second"],
          "[First](https://example.com/first) [Second](https://example.com/second)",
        ),
        (
          "multi-link mismatch",
          "First Complete",
          ["First", "Second"],
          "First Complete",
        ),
        (
          "same HTML and pipe",
          "<b>A|B</b>",
          ["<b>A|B</b>"],
          "[\\<b\\>A\\|B\\</b\\>](https://example.com/first)",
        ),
        (
          "different HTML and pipe",
          "<em>safe|value</em>",
          ["Clipped"],
          "\\<em\\>safe\\|value\\</em\\>",
        ),
        (
          "same literal entity",
          "&lt;em&gt; |",
          ["&lt;em&gt; |"],
          "[&amp;lt;em&amp;gt; \\|](https://example.com/first)",
        ),
        (
          "different literal entity",
          "&lt;em&gt; |",
          ["Clipped"],
          "&amp;lt;em&amp;gt; \\|",
        ),
        (
          "literal bang before link",
          "!Label",
          ["!", "Label"],
          "&#33;[Label](https://example.com/second)",
        ),
        (
          "multiline link",
          "L1\nL2\nL3",
          ["L1\nL2\nL3"],
          "[L1<br>L2<br>L3](https://example.com/first)",
        ),
        ("multiline complete", "L1\nL2\nL3", ["L1"], "L1<br>L2<br>L3"),
        ("trimmed drawing", "Label ", ["Label "], "Label "),
        (
          "duplicate fragments",
          "First Tail",
          ["First", "Tail"],
          "[First](https://example.com/first) Tail",
        ),
        ("duplicate mismatch", "First", ["First", "Tail"], "First"),
        ("duplicate whitespace", "Label", ["Label", " "], "Label"),
      ] {
      let writer = @core.DocumentWriter::new()
      let body = markdown_code_object()
      let address = if wide { "XFE4:XFF5" } else { "B4" }
      body.mark(@core.MARK_TABLE, "")
      body.mark(@core.MARK_CELL, "A1 col")
      body.fill_text("Head", 20, 25, 30)
      body.mark(@core.MARK_CELL, address)
      body.cell_value(complete)
      body.fill_text(runs[0], 55, 55, 40)
      if name != "literal bang before link" {
        body.link(55, 45, 45, 20, "https://example.com/first")
      }
      if runs.length() > 1 {
        if name.has_prefix("duplicate") {
          body.mark(@core.MARK_CELL, address)
        } else {
          let boundary = if name == "literal bang before link" {
            @core.MARK_WRAP
          } else {
            @core.MARK_LINE
          }
          body.mark(boundary, "")
        }
        body.fill_text(runs[1], 130, 55, 40)
        if name.has_prefix("multi-link") ||
          name == "duplicate whitespace" ||
          name == "literal bang before link" {
          body.link(130, 45, 45, 20, "https://example.com/second")
        }
      }
      body.mark(@core.MARK_END, "")
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("After", 20, 85, 30)
      body.mark(@core.MARK_END, "")
      let object = writer.add_part("obj", body.encode())
      let result = write_bytes(
        figure_alt_document(writer, [object]),
        MarkdownOptions::new(),
      )
      let table = if wide {
        "| Cell | Value |\n|---|---|\n| R1C1 | Head |\n| R4C16385:R5C16386 | "
      } else {
        "| Head |  |\n|---|---|\n|  | "
      }
      assert_eq(result.markdown, table + expected + " |\n\nAfter\n", msg=name)
      assert_true(result.files.is_empty())
      assert_true(result.warnings.is_empty())
    }
  }
}

///|
test "explicit table complete values keep every newline inside the cell" {
  for wide in [false, true] {
    for
      (name, complete, first, second, boundary, expected) in [
        (
          "CRLF fallback",
          "Canonical\r\nFull\r\nValue",
          "Clipped",
          None,
          @core.MARK_WRAP,
          "Canonical<br>Full<br>Value",
        ),
        (
          "lone CR fallback",
          "Alpha\rBeta",
          "Clipped",
          None,
          @core.MARK_WRAP,
          "Alpha<br>Beta",
        ),
        (
          "mixed leading and trailing breaks",
          "\r\nAlpha\rBeta\n\nGamma\r\n",
          "Clipped",
          None,
          @core.MARK_WRAP,
          "<br>Alpha<br>Beta<br><br>Gamma<br>",
        ),
        (
          "matching mixed",
          "\r\nAlpha\rBeta\n\nGamma\r\n",
          "\r\nAlpha\rBeta\n\nGamma\r\n",
          None,
          @core.MARK_WRAP,
          "<br>[Alpha<br>Beta<br><br>Gamma](https://example.com/first)<br>",
        ),
        (
          "matching LF",
          "Alpha\nBeta",
          "Alpha\nBeta",
          None,
          @core.MARK_WRAP,
          "[Alpha<br>Beta](https://example.com/first)",
        ),
        (
          "matching lone CR",
          "Alpha\rBeta",
          "Alpha\rBeta",
          None,
          @core.MARK_WRAP,
          "[Alpha<br>Beta](https://example.com/first)",
        ),
        (
          "split CRLF",
          "Alpha\r\nBeta",
          "Alpha\r",
          Some("\nBeta"),
          @core.MARK_WRAP,
          "[Alpha](https://example.com/first)<br>[Beta](https://example.com/second)",
        ),
        (
          "split CRLF and consecutive LF",
          "Alpha\r\n\nBeta",
          "Alpha\r",
          Some("\n\nBeta"),
          @core.MARK_WRAP,
          "[Alpha](https://example.com/first)<br><br>[Beta](https://example.com/second)",
        ),
        (
          "CR with extracted line separator",
          "Alpha\r\nBeta",
          "Alpha\r",
          Some("Beta"),
          @core.MARK_PARAGRAPH,
          "[Alpha](https://example.com/first)<br>[Beta](https://example.com/second)",
        ),
        (
          "split CRLF with following CR",
          "Alpha\r\n\rBeta",
          "Alpha\r",
          Some("\n\rBeta"),
          @core.MARK_WRAP,
          "[Alpha](https://example.com/first)<br><br>[Beta](https://example.com/second)",
        ),
      ] {
      let writer = @core.DocumentWriter::new()
      let body = markdown_code_object()
      let address = if wide { "XFE4:XFF5" } else { "B4" }
      body.mark(@core.MARK_TABLE, "")
      body.mark(@core.MARK_CELL, "A1 col")
      body.fill_text("Head", 20, 25, 30)
      body.mark(@core.MARK_CELL, address)
      body.cell_value(complete)
      body.fill_text(first, 55, 55, 40)
      body.link(55, 45, 45, 20, "https://example.com/first")
      if second is Some(text) {
        body.mark(boundary, "")
        body.fill_text(text, 130, 55, 40)
        body.link(130, 45, 45, 20, "https://example.com/second")
      }
      body.mark(@core.MARK_END, "")
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("After", 20, 85, 30)
      body.mark(@core.MARK_END, "")
      let object = writer.add_part("obj", body.encode())
      let result = write_bytes(
        figure_alt_document(writer, [object]),
        MarkdownOptions::new(),
      )
      let table = if wide {
        "| Cell | Value |\n|---|---|\n| R1C1 | Head |\n| R4C16385:R5C16386 | "
      } else {
        "| Head |  |\n|---|---|\n|  | "
      }
      assert_eq(result.markdown, table + expected + " |\n\nAfter\n", msg=name)
      assert_true(result.files.is_empty())
      assert_true(result.warnings.is_empty())
    }
  }
}

///|
test "positioned table heading links keep literal text and full destinations" {
  for (address, complete) in [
    ("A2", None),
    ("A2", Some("!Same | labelSame")),
    ("XFE2", None),
    ("XFE2", Some("!Same | labelSame")),
    ("A2", Some("Authoritative")),
    ("A2", Some("")),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_TABLE, "")
    body.mark(@core.MARK_CELL, "A1 col")
    body.fill_text("Head", 20, 30, 32)
    body.mark(@core.MARK_CELL, address)
    if complete is Some(value) {
      body.cell_value(value)
    }
    body.mark(@core.MARK_HEADING, "2")
    body.fill_text("!", 20, 61, 5)
    body.mark(@core.MARK_WRAP, "")
    body.fill_text("Same | label", 26, 61, 60)
    body.link(25, 52, 60, 15, "https://example.com/a)b|c")
    body.mark(@core.MARK_WRAP, "")
    body.fill_text("Same", 100, 61, 30)
    body.link(99, 52, 30, 15, "https://example.com/a\\(b?q=&copy;")
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("After", 20, 101, 40)
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [object]), MarkdownOptions::new())
    let expected = match complete {
      Some(value) if value != "!Same | labelSame" => value
      _ =>
        "&#33;[Same \\| label](<https://example.com/a)b%7Cc>)[Same](<https://example.com/a%5C(b?q=&amp;copy;>)"
    }
    let table = if address == "A2" {
      "| Head |\n|---|\n| " + expected + " |"
    } else {
      "| Cell | Value |\n|---|---|\n| R1C1 | Head |\n| R2C16385 | " + expected + " |"
    }
    assert_eq(result.markdown, table + "\n\nAfter\n")
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
}

///|
test "positioned ordinary and mixed table cells keep links and reading order" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "A1 col")
  body.fill_text("Plain", 20, 30, 34)
  body.mark(@core.MARK_CELL, "B1 col")
  body.fill_text("Mixed", 140, 30, 34)
  body.mark(@core.MARK_CELL, "A2")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("!", 20, 63, 5)
  body.mark(@core.MARK_WRAP, "")
  body.fill_text("Same", 30, 63, 35)
  body.link(29, 54, 35, 16, "https://example.com/a)b|c")
  body.mark(@core.MARK_WRAP, "")
  body.fill_text("Same", 76, 63, 35)
  body.link(75, 54, 35, 16, "https://example.com/a\\(b?q=&copy;")
  body.mark(@core.MARK_CELL, "B2")
  body.mark(@core.MARK_HEADING, "2")
  body.fill_text("Title", 140, 63, 45)
  body.link(139, 54, 45, 16, "../title)")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("1. Step | detail", 140, 79, 65)
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("• Next", 140, 95, 45)
  body.mark(@core.MARK_CELL, "A3")
  body.fill_text("1. Alpha\r\n- Beta\rGamma\n# Delta", 20, 115, 80)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("After", 20, 145, 30)
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(figure_alt_document(writer, [object]), MarkdownOptions::new())
  assert_eq(
    result.markdown,
    "| Plain | Mixed |\n|---|---|\n" +
    "| &#33;[Same](<https://example.com/a)b%7Cc>)[Same](<https://example.com/a%5C(b?q=&amp;copy;>)" +
    " | [Title](<../title)>)<br>1. Step \\| detail<br>• Next |\n" +
    "| 1. Alpha<br>- Beta<br>Gamma<br># Delta |  |\n\nAfter\n",
  )
  assert_true(result.files.is_empty())
  assert_true(result.warnings.is_empty())
}
