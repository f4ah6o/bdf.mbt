///|
fn markdown_period_object(
  hash : String,
  mode~ : String = "plain",
  other_hash~ : String? = None,
) -> @core.ObjectBuilder raise {
  let body = markdown_code_object()
  let bold = body.add_font({
    hash: Some(hash), family: "sans-serif", weight: 400, style: 0,
  })
  let regular = body.add_font({
    hash: None, family: "sans-serif", weight: 400, style: 0,
  })
  markdown_code_paragraph(body, "Opening", 15, mark="")
  body.mark(@core.MARK_PARAGRAPH, if mode == "quote" { "quote" } else { "" })
  body.font(bold, 12)
  body.fill_text("Henri", 10, 45, 30)
  body.mark(@core.MARK_LINE, "")
  if mode == "mixed-hash" {
    let other = body.add_font({
      hash: other_hash, family: "sans-serif", weight: 400, style: 0,
    })
    body.font(other, 12)
  }
  body.fill_text("Dupond", 45, 45, 36)
  if mode == "empty-run" {
    body.fill_text("", 81, 45, 0)
  }
  body.font(regular, 12)
  let punctuation = match mode {
    "letter" => "x"
    "comma" => ","
    _ => "."
  }
  body.fill_text(punctuation, 81, 45, 5)
  body.mark(if mode == "touch" { @core.MARK_WRAP } else { @core.MARK_LINE }, "")
  if mode == "mono" {
    let mono = body.add_font({
      hash: None, family: "monospace", weight: 400, style: 0,
    })
    body.font(mono, 12)
  }
  if mode == "actual" {
    body.mark(@core.MARK_ALT_TEXT, "Answer")
  }
  body.fill_text(
    if mode == "url" { "www.example.org" } else { "Answer" }, 91, 45, 42,
  )
  if mode == "ambiguous" {
    body.font(bold, 12)
    body.fill_text("Extra", 133, 45, 22)
  }
  if mode == "link" {
    body.link(8, 34, 150, 15, "https://example.org/a)b")
  }
  body.mark(@core.MARK_END, "")
  markdown_code_paragraph(body, "Closing", 70, mark="")
  body
}

///|
fn markdown_period_seed(hash : String) -> @core.ObjectBuilder raise {
  let body = markdown_code_object()
  let bold = body.add_font({
    hash: Some(hash), family: "sans-serif", weight: 400, style: 0,
  })
  body.font(bold, 12)
  markdown_code_paragraph(body, "Seed", 30, mark="")
  markdown_code_paragraph(body, "Existing", 55, mark="")
  body
}

///|
test "cached embedded bold restores only the speaker before a standalone period" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("font", markdown_test_bold_sfnt(700))
  let seed = writer.add_part("obj", markdown_period_seed(hash).encode())
  let label = writer.add_part("obj", markdown_period_object(hash).encode())
  let result = write_bytes(figure_alt_document(writer, [seed, label]), MarkdownOptions::new())
  assert_eq(
    result.markdown,
    "**Seed**\n\n**Existing**\n\nOpening\n\n**Henri Dupond**. Answer\n\nClosing\n",
  )
  assert_eq(result.warnings, [])
  assert_true(result.files.is_empty())
}

///|
test "speaker recovery keeps ambiguous punctuation and contextual forms on their old path" {
  for mode in ["letter", "comma", "touch", "link", "url", "ambiguous", "mono", "actual", "quote", "mixed-hash", "empty-run"] {
    let writer = @core.DocumentWriter::new()
    let hash = writer.add_part("font", markdown_test_bold_sfnt(700))
    let seed = writer.add_part("obj", markdown_period_seed(hash).encode())
    let other_hash = if mode == "mixed-hash" {
      Some(writer.add_part("font", markdown_test_bold_sfnt(400)))
    } else {
      None
    }
    let label = writer.add_part("obj", markdown_period_object(hash, mode~, other_hash~).encode())
    let body = write_bytes(
      figure_alt_document(writer, [seed, label]),
      MarkdownOptions::new(),
    ).markdown
    assert_true(body.has_prefix("**Seed**\n\n**Existing**"))
    assert_false(body.contains("**Henri Dupond**"))
    assert_true(body.contains("Henri Dupond"))
    if mode == "link" {
      assert_true(body.contains("[Henri Dupond. Answer](<https://example.org/a)b>)"))
    }
  }
}

///|
test "the cache at each selected view governs bold without a retry" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("font", markdown_test_bold_sfnt(700))
  let seed = writer.add_part("obj", markdown_period_seed(hash).encode())
  let label = writer.add_part("obj", markdown_period_object(hash).encode())
  markdown_spaced_test_view(writer, "seed", [[seed]])
  markdown_spaced_test_view(writer, "label", [[label]])
  let data = writer.write_single()
  for first in ["seed", "label"] {
    let views = if first == "seed" { ["seed", "label"] } else { ["label", "seed", "label"] }
    let result = write_bytes(data, { ..MarkdownOptions::new(), views, })
    assert_eq(result.markdown.split("**Henri Dupond**. Answer").count(), 2)
    if first == "label" {
      assert_true(result.markdown.has_prefix("# label\n\nOpening\n\nHenri Dupond. Answer"))
    }
  }
  let again = write_bytes(data, { ..MarkdownOptions::new(), views: ["label"], })
  assert_eq(again.markdown, "Opening\n\nHenri Dupond. Answer\n\nClosing\n")
}

///|
test "late standalone-space styling never seeds an earlier period candidate" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("font", markdown_test_bold_sfnt(700))
  let late = writer.add_part("obj", markdown_spaced_bold_object(hash).encode())
  let label = writer.add_part("obj", markdown_period_object(hash).encode())
  markdown_spaced_test_view(writer, "late", [[late]])
  markdown_spaced_test_view(writer, "label", [[label]])
  let result = write_bytes(writer.write_single(), {
    ..MarkdownOptions::new(), views: ["label", "late", "label"],
  })
  assert_eq(result.markdown.split("Henri Dupond. Answer").count(), 3)
  assert_false(result.markdown.contains("**Henri Dupond**"))
  assert_eq(result.markdown.split("**Bold** *italic* under").count(), 2)
}

///|
test "cached speaker bold uses no Part budget, insertion or pending work" {
  for mode in ["success", "failure", "miss", "normal-weight"] {
    let writer = @core.DocumentWriter::new()
    let data = if mode == "failure" {
      b"bad font"
    } else {
      @woff2.encode(markdown_test_bold_sfnt(if mode == "normal-weight" { 400 } else { 700 }))
    }
    let hash = writer.add_part("font", data)
    let label = writer.add_part("obj", markdown_period_object(hash).encode())
    let document = @core.open_single(figure_alt_document(writer, [label]))
    let fonts = MarkdownEmbeddedBold::new(document)
    if mode != "miss" {
      assert_eq(fonts.is_bold(hash), mode == "success")
    }
    for i in fonts.cache.length()..<16 {
      assert_false(fonts.is_bold("missing " + i.to_string()))
    }
    fonts.stored_remaining = 0
    fonts.part_remaining = 0
    fonts.stream_remaining = 0
    let before = fonts.cache.get(hash)
    let blocks = markdown_spaced_test_blocks(fonts, MarkdownOptions::new())
    assert_eq(blocks[1], if mode == "success" {
      "**Henri Dupond**. Answer"
    } else {
      "Henri Dupond. Answer"
    })
    assert_eq(fonts.cache.get(hash), before)
    assert_eq(fonts.cache.length(), 16)
    assert_eq((fonts.stored_remaining, fonts.part_remaining, fonts.stream_remaining), (0, 0, 0))
    assert_true(fonts.late.is_empty())
  }
}
