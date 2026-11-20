///|
fn markdown_spaced_bold_object(
  hash : String,
  space~ : String = " ",
  with_link~ : Bool = false,
) -> @core.ObjectBuilder raise {
  let body = markdown_code_object()
  let bold = body.add_font({
    hash: Some(hash),
    family: "sans-serif",
    weight: 400,
    style: 0,
  })
  let plain = body.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 0,
  })
  let italic = body.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 1,
  })
  markdown_code_paragraph(body, "Opening", 15, mark="")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.font(bold, 12)
  body.fill_text("Bold", 10, 43, 24)
  body.font(plain, 12)
  body.fill_text(space, 34, 43, 4)
  body.font(italic, 12)
  body.fill_text("italic", 38, 43, 25)
  body.font(plain, 12)
  body.fill_text(" ", 63, 43, 4)
  body.fill_text("under", 67, 43, 28)
  if with_link {
    body.link(8, 34, 90, 15, "https://example.org/a)b")
  }
  body.mark(@core.MARK_END, "")
  markdown_code_paragraph(body, "Closing", 68, mark="")
  body
}

///|
test "standalone ASCII space retains embedded bold with one source space" {
  let writer = @core.DocumentWriter::new()
  let font = writer.add_part("font", markdown_test_bold_sfnt(700))
  let obj = writer.add_part("obj", markdown_spaced_bold_object(font).encode())
  let data = figure_alt_document(writer, [obj])
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(result.markdown, "Opening\n\n**Bold** *italic* under\n\nClosing\n")
  assert_eq(result.warnings, [])
  assert_true(result.files.is_empty())
}

///|
fn markdown_spaced_test_view(
  writer : @core.DocumentWriter,
  id : String,
  pages : Array[Array[String]],
) -> Unit {
  writer.add_view(Json::object({
    "id": Json::string(id),
    "kind": Json::string("fixed"),
    "pages": Json::array(pages.map(objects => Json::object({
      "w": Json::number(100),
      "h": Json::number(100),
      "layers": Json::array(objects.map(hash => Json::object({
        "role": Json::string("body"), "obj": Json::string(hash),
      }))),
    }))),
  }))
}

///|
test "late font reads never take the last legacy attempt in repeated and later views" {
  for legacy_count in [15, 16] {
    let writer = @core.DocumentWriter::new()
    let font = markdown_test_bold_sfnt(700)
    let late_hash = writer.add_part("font", font + b"late")
    let late = writer.add_part("obj", markdown_spaced_bold_object(late_hash).encode())
    let objects : Array[String] = []
    for i in 0..<legacy_count {
      let hash = writer.add_part("font", font + Bytes::make(i + 1, 0))
      let body = markdown_code_object()
      let face = body.add_font({
        hash: Some(hash), family: "sans-serif", weight: 400, style: 0,
      })
      body.font(face, 12)
      markdown_code_paragraph(body, "Winner" + i.to_string(), 26, mark="")
      markdown_code_paragraph(body, "Second" + i.to_string(), 55, mark="")
      objects.push(writer.add_part("obj", body.encode()))
    }
    markdown_spaced_test_view(writer, "early", [[late]])
    markdown_spaced_test_view(writer, "legacy", [
      objects[:8].to_array(), objects[8:].to_array(),
    ])
    let out = write_bytes(writer.write_single(), {
      ..MarkdownOptions::new(), views: ["early", "legacy", "early"], keep_running: true,
    })
    for i in 0..<legacy_count {
      assert_true(out.markdown.contains("**Winner" + i.to_string() + "**"))
      assert_true(out.markdown.contains("**Second" + i.to_string() + "**"))
    }
    let label = if legacy_count == 15 { "**Bold** *italic* under" } else { "Bold *italic* under" }
    assert_eq(out.markdown.split(label).count(), 3)
    assert_true(out.markdown.has_prefix("# early\n\nOpening\n\n" + label))
    assert_true(out.markdown.has_suffix("# early\n\nOpening\n\n" + label + "\n\nClosing\n"))
  }
}

///|
fn markdown_spaced_test_blocks(
  state : MarkdownEmbeddedBold,
  options : MarkdownOptions,
) -> Array[String] raise {
  let document = state.document
  let (blocks, _) = view_blocks(
    document, document.manifest.views[0], options, [], [], Map([]), None, state, 0,
  )
  blocks
}

///|
test "deferred WOFF2 styling charges only remaining real Part and stream budgets" {
  let writer = @core.DocumentWriter::new()
  let encoded = @woff2.encode(markdown_test_bold_sfnt(700))
  let font = writer.add_part("font", encoded)
  let object = writer.add_part("obj", markdown_spaced_bold_object(font).encode())
  let bytes = figure_alt_document(writer, [object])
  let document = @core.open_single(bytes)
  let options = MarkdownOptions::new()
  for blocked in ["none", "stored", "decoded", "stream", "stale"] {
    let state = MarkdownEmbeddedBold::new(document)
    state.stored_remaining = encoded.length() - (if blocked == "stored" { 1 } else { 0 })
    state.part_remaining = encoded.length() - (if blocked == "decoded" { 1 } else { 0 })
    state.stream_remaining = 64 - (if blocked == "stream" { 1 } else { 0 })
    let stored = state.stored_remaining
    let decoded = state.part_remaining
    let stream = state.stream_remaining
    let blocks = markdown_spaced_test_blocks(state, options)
    assert_eq(state.late.length(), 1)
    assert_eq(blocks[1], "Bold *italic* under")
    assert_eq(state.cache.length(), 0)
    assert_eq((state.stored_remaining, state.part_remaining, state.stream_remaining), (stored, decoded, stream))
    if blocked == "stale" {
      blocks[1] = "Another paragraph"
    }
    state.finish_spaced_paragraphs(blocks, options)
    let consumed = if blocked == "none" || blocked == "stream" { encoded.length() } else { 0 }
    assert_eq(state.stored_remaining, stored - consumed)
    assert_eq(state.part_remaining, decoded - consumed)
    assert_eq(state.stream_remaining, if blocked == "none" { 0 } else { stream })
    assert_eq(state.cache.length(), if blocked == "stale" { 0 } else { 1 })
    match blocked {
      "none" => assert_eq(blocks[1], "**Bold** *italic* under")
      "stale" => assert_eq(blocks[1], "Another paragraph")
      _ => assert_eq(blocks[1], "Bold *italic* under")
    }
    state.finish_spaced_paragraphs(blocks, options)
    assert_eq(state.stored_remaining, stored - consumed)
  }
}

///|
test "optional queue bounds and ambiguous spaces preserve the normal export" {
  let options = MarkdownOptions::new()
  for (space, with_link) in [(" ", false), (" ", true), ("  ", false), ("\u{00a0}", false)] {
    let writer = @core.DocumentWriter::new()
    let font = writer.add_part("font", markdown_test_bold_sfnt(700))
    let object = writer.add_part("obj", markdown_spaced_bold_object(font, space~, with_link~).encode())
    let document = @core.open_single(figure_alt_document(writer, [object]))
    let state = MarkdownEmbeddedBold::new(document)
    let blocks = markdown_spaced_test_blocks(state, options)
    let eligible = space == " " && !with_link
    assert_eq(state.late.length(), if eligible { 1 } else { 0 })
    assert_eq(state.cache.length(), 0)
    if eligible {
      let used = state.late_bytes
      let fits = MarkdownEmbeddedBold::new(document)
      fits.late_bytes = 65536 - used
      fits.late_runs = 1021
      ignore(markdown_spaced_test_blocks(fits, options))
      assert_eq(fits.late_bytes, 65536)
      assert_eq(fits.late_runs, 1024)
      for run_cap in [false, true] {
        let capped = MarkdownEmbeddedBold::new(document)
        capped.late_bytes = 65536 - used + (if run_cap { 0 } else { 1 })
        capped.late_runs = if run_cap { 1022 } else { 1021 }
        let unchanged = markdown_spaced_test_blocks(capped, options)
        assert_eq(capped.late.length(), 0)
        capped.finish_spaced_paragraphs(unchanged, options)
        assert_eq(capped.cache.length(), 0)
        assert_eq(unchanged, blocks)
      }
    } else {
      let original = blocks.copy()
      state.finish_spaced_paragraphs(blocks, options)
      assert_eq(state.cache.length(), 0)
      assert_eq(blocks, original)
    }
  }
}

///|
test "deferred plans reuse cached success and failure at attempt capacity" {
  for valid in [false, true] {
    let writer = @core.DocumentWriter::new()
    let data = if valid { markdown_test_bold_sfnt(700) } else { b"malformed font" }
    let hash = writer.add_part("font", data)
    let object = writer.add_part("obj", markdown_spaced_bold_object(hash).encode())
    let document = @core.open_single(figure_alt_document(writer, [object]))
    let options = MarkdownOptions::new()
    let state = MarkdownEmbeddedBold::new(document)
    assert_eq(state.is_bold(hash), valid)
    for i in 0..<15 {
      assert_false(state.is_bold("missing " + i.to_string()))
    }
    let stored = state.stored_remaining
    let decoded = state.part_remaining
    let blocks = markdown_spaced_test_blocks(state, options)
    assert_eq(state.late.length(), 1)
    state.finish_spaced_paragraphs(blocks, options)
    assert_eq(blocks[1], if valid { "**Bold** *italic* under" } else { "Bold *italic* under" })
    assert_eq(state.cache.length(), 16)
    assert_eq(state.stored_remaining, stored)
    assert_eq(state.part_remaining, decoded)
  }
}

///|
test "only bounded adopted paragraphs are retained for late styling" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("font", markdown_test_bold_sfnt(700))
  let object = writer.add_part("obj", markdown_spaced_bold_object(hash).encode())
  let document = @core.open_single(figure_alt_document(writer, [object]))
  let options = MarkdownOptions::new()
  let state = MarkdownEmbeddedBold::new(document)
  for _ in 0..<65 {
    let blocks = markdown_spaced_test_blocks(state, options)
    assert_eq(blocks[1], "Bold *italic* under")
  }
  assert_eq(state.late.length(), 64)
  assert_eq(state.cache.length(), 0)
  let candidate = state.late[0]
  let source = [
    { ..candidate.runs[0], text: "Bold" },
    { ..candidate.runs[0], text: " ", font: None },
    { ..candidate.runs[1], text: "italic" },
  ]
  // The retained two words, one ASCII space and one 32-byte hash fit
  // exactly. Increasing the source by one byte abandons the optional plan.
  assert_true(spaced_bold_runs(source, 43, 2) is Some(_))
  assert_true(spaced_bold_runs(source, 42, 2) is None)
  assert_true(spaced_bold_runs(source, 43, 1) is None)
}
