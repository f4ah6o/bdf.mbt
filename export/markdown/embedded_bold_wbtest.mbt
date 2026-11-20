///|
fn markdown_test_bold_sfnt(weight : Int32, bold~ : Bool = false) -> Bytes {
  let source = b"\x00\x01\x00\x00\x00\x01\x00\x00\x00\x00\x00\x00OS/2\x00\x00\x00\x00\x00\x00\x00\x1c\x00\x00\x00\x40"
  let prefix = Bytes::make(64, 0).to_array()
  prefix[4] = (weight / 256).to_byte()
  prefix[5] = (weight % 256).to_byte()
  if bold {
    prefix[63] = 32
  }
  source + Bytes::from_array(prefix)
}

///|
fn markdown_bold_list_fixture(
  left~ : Bool,
  right~ : Bool,
  mode~ : String = "adopted",
  woff~ : Bool = false,
  weight~ : Int32 = 700,
  bit~ : Bool = false,
) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let sfnt = markdown_test_bold_sfnt(weight, bold=bit)
  let hash = writer.add_part(
    "font",
    if woff {
      @woff2.encode(sfnt)
    } else {
      sfnt
    },
  )
  let body = markdown_code_object()
  let system = body.add_font({
    hash: None,
    family: "sans-serif",
    style: 0,
    weight: 400,
  })
  let embedded = body.add_font({
    hash: Some(hash),
    family: "sans-serif",
    style: 0,
    weight: 400,
  })
  body.font(if left { embedded } else { system }, 10)
  body.mark(@core.MARK_PARAGRAPH, if mode == "quote" { "quote" } else { "" })
  body.fill_text("Before", 10, 20, 40)
  body.mark(@core.MARK_END, "")
  if mode == "guess" || mode == "quote" {
    return figure_alt_document(writer, [writer.add_part("obj", body.encode())])
  }
  body.font(system, 10)
  body.mark(@core.MARK_LIST, "")
  for (y, label) in [(40.0F, "First"), (55.0F, "Second")] {
    body.mark(@core.MARK_LIST_ITEM, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text(label, 10, y, 30)
  }
  body.mark(@core.MARK_END, "")
  body.font(if right { embedded } else { system }, 10)
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("After", 10, 70, 40)
  body.mark(@core.MARK_END, "")
  figure_alt_document(writer, [writer.add_part("obj", body.encode())])
}

///|
test "embedded bold is added after either neighboring LIST boundary is fixed" {
  for
    (left, right) in [
      (false, false),
      (true, false),
      (false, true),
      (true, true),
    ] {
    let result = write_bytes(
      markdown_bold_list_fixture(left~, right~, woff=left),
      MarkdownOptions::new(),
    )
    let before = if left { "**Before**" } else { "Before" }
    let after = if right { "**After**" } else { "After" }
    assert_eq(
      result.markdown,
      before + "\n\n- First\n- Second\n\n" + after + "\n",
    )
    assert_eq(result.warnings, [])
    assert_true(result.files.is_empty())
  }
}

///|
test "embedded bold respects the class and independent Bold flag and leaves guess and quote alone" {
  for
    (weight, bit, expected) in [
      (599, false, false),
      (600, false, true),
      (400, true, true),
      (400, false, false),
    ] {
    let result = write_bytes(
      markdown_bold_list_fixture(left=true, right=false, weight~, bit~),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown.has_prefix("**Before**"), expected)
  }
  for mode in ["guess", "quote"] {
    let result = write_bytes(
      markdown_bold_list_fixture(left=true, right=false, mode~),
      MarkdownOptions::new(),
    )
    assert_false(result.markdown.contains("**"))
    assert_true(result.markdown.contains("Before"))
  }
}

///|
test "font attempt ledger caches missing and successful hashes and does not exceed attempts" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("font", markdown_test_bold_sfnt(700))
  let bytes = figure_alt_document(writer, [
    writer.add_part("obj", markdown_code_object().encode()),
  ])
  let document = @core.open_single(bytes)
  let state = MarkdownEmbeddedBold::new(document)
  assert_true(state.is_bold(hash))
  let stored = state.stored_remaining
  let part = state.part_remaining
  assert_true(state.is_bold(hash))
  for i in 0..<15 {
    let unknown = "missing " + i.to_string()
    assert_false(state.is_bold(unknown))
    assert_false(state.is_bold(unknown))
  }
  assert_false(state.is_bold("new after cap"))
  assert_true(state.is_bold(hash))
  assert_eq(state.cache.length(), 16)
  assert_eq(state.stored_remaining, stored)
  assert_eq(state.part_remaining, part)
  assert_eq(state.stream_remaining, 8388608)
  assert_true(MarkdownEmbeddedBold::new(document).is_bold(hash))
}

///|
test "font Part preflight binds to the first entry and charges decode failures once" {
  let writer = @core.DocumentWriter::new()
  let font = markdown_test_bold_sfnt(700) + Bytes::make(512, 0)
  let hash = writer.add_part("font", font)
  let bytes = figure_alt_document(writer, [
    writer.add_part("obj", markdown_code_object().encode()),
  ])
  let document = @core.open_single(bytes)
  let good = document.manifest.parts.filter(part => part.hash == hash)[0]
  for
    rejected in [
      { ..good, kind: "img", },
      { ..good, encoding: "identity", size: good.length + 1, },
      { ..good, size: 2097153, },
      { ..good, length: 2097153, },
      { ..good, offset: 2147483647, },
    ] {
    let shadow = {
      ..document,
      manifest: { ..document.manifest, parts: [rejected, good], },
    }
    let state = MarkdownEmbeddedBold::new(shadow)
    assert_false(state.is_bold(hash))
    assert_eq(state.cache.length(), 1)
    assert_eq(state.stored_remaining, 4194304)
    assert_eq(state.part_remaining, 4194304)
  }
  assert_eq(good.encoding, "deflate-raw")
  for size in [good.size - 1, good.size + 1] {
    let malformed = { ..good, size, }
    let shadow = {
      ..document,
      manifest: { ..document.manifest, parts: [malformed, good], },
    }
    let state = MarkdownEmbeddedBold::new(shadow)
    assert_false(state.is_bold(hash))
    assert_false(state.is_bold(hash))
    assert_eq(state.stored_remaining, 4194304 - good.length)
    assert_eq(state.part_remaining, 4194304 - size)
  }
}

///|
test "font stored, decoded and stream cumulative limits are exact and charged by stage" {
  let writer = @core.DocumentWriter::new()
  let encoded = @woff2.encode(markdown_test_bold_sfnt(700))
  let hash = writer.add_part("font", encoded)
  let bytes = figure_alt_document(writer, [
    writer.add_part("obj", markdown_code_object().encode()),
  ])
  let document = @core.open_single(bytes)
  let exact = MarkdownEmbeddedBold::new(document)
  exact.stored_remaining = encoded.length()
  exact.part_remaining = encoded.length()
  exact.stream_remaining = 64
  assert_true(exact.is_bold(hash))
  assert_eq(exact.stored_remaining, 0)
  assert_eq(exact.part_remaining, 0)
  assert_eq(exact.stream_remaining, 0)
  for blocked in ["stored", "part", "stream"] {
    let state = MarkdownEmbeddedBold::new(document)
    if blocked == "stored" {
      state.stored_remaining = encoded.length() - 1
    }
    if blocked == "part" {
      state.part_remaining = encoded.length() - 1
    }
    if blocked == "stream" {
      state.stream_remaining = 63
    }
    let stored = state.stored_remaining
    let part = state.part_remaining
    let stream = state.stream_remaining
    assert_false(state.is_bold(hash))
    assert_false(state.is_bold(hash))
    let loaded = if blocked == "stream" { encoded.length() } else { 0 }
    assert_eq(state.stored_remaining, stored - loaded)
    assert_eq(state.part_remaining, part - loaded)
    assert_eq(state.stream_remaining, stream)
  }
}

///|
test "optional font styling preserves link destinations and conservatively keeps ambiguous spaces" {
  for space in ["", " ", "\u{00a0}"] {
    let writer = @core.DocumentWriter::new()
    let hash = writer.add_part("font", markdown_test_bold_sfnt(700))
    let body = markdown_code_object()
    let plain = body.add_font({
      hash: None,
      family: "sans-serif",
      style: 0,
      weight: 400,
    })
    let embedded = body.add_font({
      hash: Some(hash),
      family: "",
      style: 0,
      weight: 400,
    })
    body.mark(@core.MARK_PARAGRAPH, "")
    body.font(embedded, 10)
    body.fill_text("Read", 10, 20, 30)
    body.link(9, 12, 31, 13, "https://example.com/a)b")
    if space != "" {
      body.font(plain, 10)
      body.fill_text(space, 40, 20, 5)
      body.fill_text("note", 45, 20, 24)
    }
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.font(plain, 10)
    body.fill_text("After", 10, 70, 25)
    let bytes = figure_alt_document(writer, [
      writer.add_part("obj", body.encode()),
    ])
    let output = write_bytes(bytes, MarkdownOptions::new())
    if space == "" {
      assert_true(output.markdown.has_prefix("[**Read**]"))
    } else {
      let document = @core.open_single(bytes)
      let without_font = {
        ..document,
        manifest: {
          ..document.manifest,
          parts: document.manifest.parts.filter(part => part.kind != "font"),
        },
      }
      assert_eq(
        output.markdown,
        write_document(without_font, MarkdownOptions::new()).markdown,
      )
    }
    assert_true(output.markdown.contains("https://example.com/a"))
  }
}

///|
test "the provisional figure pass has no font budget side effects on guessed body text" {
  let bytes = markdown_bold_list_fixture(left=true, right=false, mode="guess")
  let document = @core.open_single(bytes)
  let state = MarkdownEmbeddedBold::new(document)
  let resolve = object_resolver(document)
  let hash = document.manifest.views[0].pages[0].layers[0].object
  guard resolve(hash) is Some(object) else { fail("fixture object") }
  let content = @render.extract_text(object, resolve)
  let blocks = ordered_figure_blocks(
    content,
    [],
    [],
    [],
    MarkdownOptions::new(),
    embedded_bold=Some(state),
  )
  assert_eq(blocks, ["Before"])
  assert_true(state.cache.is_empty())
  assert_eq(state.stored_remaining, 4194304)
  assert_eq(state.part_remaining, 4194304)
  assert_eq(state.stream_remaining, 8388608)
}

///|
test "embedded bold preserves the existing links across split and merge boundaries" {
  for
    (second_face, second_weight, dest, expected) in [
      (
        false, 400, "https://example.com/a", "[Read more](https://example.com/a)",
      ),
      (
        false, 700, "https://example.com/a", "[Read](https://example.com/a) [**more**](https://example.com/a)",
      ),
      (
        true, 400, "https://example.com/a", "[**Read more**](https://example.com/a)",
      ),
      (
        false, 400, "https://example.com/b", "[**Read**](https://example.com/a) [more](https://example.com/b)",
      ),
    ] {
    let writer = @core.DocumentWriter::new()
    let hash = writer.add_part("font", markdown_test_bold_sfnt(700))
    let body = markdown_code_object()
    let face = body.add_font({
      hash: Some(hash),
      family: "sans-serif",
      weight: 400,
      style: 0,
    })
    let right = body.add_font({
      hash: if second_face {
        Some(hash)
      } else {
        None
      },
      family: "sans-serif",
      weight: second_weight,
      style: 0,
    })
    body.mark(@core.MARK_PARAGRAPH, "")
    body.font(face, 10)
    body.fill_text("Read ", 10, 20, 25)
    body.font(right, 10)
    body.fill_text("more", 35, 20, 30)
    if dest == "https://example.com/a" {
      body.link(9, 12, 59, 13, dest)
    } else {
      body.link(9, 12, 24, 13, "https://example.com/a")
      body.link(34, 12, 34, 13, dest)
    }
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("After", 10, 65, 30)
    let bytes = figure_alt_document(writer, [
      writer.add_part("obj", body.encode()),
    ])
    let actual = write_bytes(bytes, MarkdownOptions::new())
    assert_true(actual.markdown.has_prefix(expected + "\n\n"))
  }
}
