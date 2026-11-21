///|
fn standalone_test_object(
  image_hash : String,
  mode~ : String = "",
  second_hash~ : String? = None,
  late_font~ : String? = None,
) -> @core.ObjectBuilder raise {
  let body = markdown_code_object()
  let image = body.add_image(image_hash)
  markdown_code_paragraph(body, "Caption", 12, mark="")
  if mode == "compact-list" {
    body.mark(@core.MARK_LIST, "bullet")
    for index, label in ["First", "Second"] {
      body.mark(@core.MARK_LIST_ITEM, "")
      body.fill_text(label, 10, 17 + Float::from_int(index) * 5, 40)
    }
    body.mark(@core.MARK_END, "")
  }
  body.mark(@core.MARK_PARAGRAPH, "")
  if mode == "figure" {
    body.mark(@core.MARK_FIGURE, "Drawing")
  }
  if mode == "transformed" {
    body.translate(1, 2)
  }
  if mode == "masked" {
    body.mask_begin(0, 0, b"")
  }
  body.image(image, 10, 24, 20, 10)
  if mode == "masked" {
    body.mask_end()
  }
  if mode == "figure" {
    body.mark(@core.MARK_END, "")
  }
  if second_hash is Some(other) {
    let second = body.add_image(other)
    body.image(second, 30, 24, 20, 10)
  }
  if mode == "extra-mark" {
    body.mark(@core.MARK_PARAGRAPH, "")
  }
  body.mark(@core.MARK_PARAGRAPH, if mode == "quoted" { "quote" } else { "" })
  if mode == "actual-text" {
    body.mark(@core.MARK_ALT_TEXT, "Caption")
  }
  body.fill_text("Caption", 10, 50, 40)
  body.mark(@core.MARK_END, "")
  if late_font is Some(hash) {
    let bold = body.add_font({
      hash: Some(hash), family: "sans-serif", weight: 400, style: 0,
    })
    let plain = body.add_font({
      hash: None, family: "sans-serif", weight: 400, style: 0,
    })
    let italic = body.add_font({
      hash: None, family: "sans-serif", weight: 400, style: 1,
    })
    body.mark(@core.MARK_PARAGRAPH, "")
    body.font(bold, 12)
    body.fill_text("Bold", 10, 65, 24)
    body.font(plain, 12)
    body.fill_text(" ", 34, 65, 4)
    body.font(italic, 12)
    body.fill_text("italic", 38, 65, 25)
    body.font(plain, 12)
    body.fill_text(" ", 63, 65, 4)
    body.fill_text("under", 67, 65, 28)
    body.mark(@core.MARK_END, "")
  }
  markdown_code_paragraph(body, "Closing", 80, mark="")
  body
}

///|
test "one standalone image precedes its own caption even when the text repeats" {
  let writer = @core.DocumentWriter::new()
  let bytes = b"\x89PNG\r\n\x1a\n"
  let hash = writer.add_part("img", bytes)
  let layer = writer.add_part("obj", standalone_test_object(hash).encode())
  let data = figure_alt_document(writer, [layer])
  for mode in ["zip", "embed", "none"] {
    let result = write_bytes(data, { ..MarkdownOptions::new(), images: mode })
    let image = match mode {
      "zip" => "![image](images/" + hash[:16].to_owned() + ".png)"
      "embed" => "![image](data:image/png;base64,iVBORw0KGgo=)"
      _ => ""
    }
    assert_eq(result.markdown, if image == "" {
      "Caption\n\nCaption\n\nClosing\n"
    } else {
      "Caption\n\n" + image + "\n\nCaption\n\nClosing\n"
    })
    assert_eq(result.files.length(), if mode == "zip" { 1 } else { 0 })
    if mode == "zip" {
      assert_eq(result.files[0].bytes, bytes)
    }
    assert_eq(result.images, if mode == "none" { 0 } else { 1 })
    assert_true(result.warnings.is_empty())
  }
}

///|
test "ambiguous standalone image placement retains legacy ordering and files" {
  for mode in [
    "same", "distinct", "missing", "extra-mark", "quoted", "transformed",
    "masked", "actual-text", "figure", "compact-list",
  ] {
    let writer = @core.DocumentWriter::new()
    let bytes = b"\x89PNG\r\n\x1a\n"
    let target = writer.add_part("img", bytes)
    let hash = if mode == "missing" {
      "01010101010101010101010101010101"
    } else {
      target
    }
    let second_hash = match mode {
      "same" => Some(hash)
      "distinct" => Some(writer.add_part("img", bytes + b"second"))
      _ => None
    }
    let layer = writer.add_part("obj", standalone_test_object(hash, mode~, second_hash~).encode())
    let result = write_bytes(figure_alt_document(writer, [layer]), MarkdownOptions::new())
    if mode == "missing" || mode == "masked" {
      assert_eq(result.markdown, "Caption\n\nCaption\n\nClosing\n")
      assert_eq(result.images, 0)
      assert_true(result.files.is_empty())
      assert_eq(result.warnings, if mode == "missing" { ["image part could not be read"] } else { [] })
    } else if mode == "figure" {
      assert_true(result.markdown.has_prefix("Caption\n\n![Drawing]("))
      assert_eq(result.images, 1)
    } else {
      assert_true(result.markdown.contains("Closing\n\n![image]("))
      if mode == "compact-list" {
        assert_true(result.markdown.contains("- First\n- Second\n\nCaption"))
      }
      assert_eq(result.images, if mode == "distinct" { 2 } else { 1 })
      assert_eq(result.files.length(), result.images)
      assert_eq(figure_alt_labels(result).length(), if second_hash is Some(_) { 2 } else { 1 })
      assert_eq(result.files[0].bytes, bytes)
      assert_true(result.warnings.is_empty())
    }
  }
}

///|
test "standalone image placement preserves shared image files and later font slots" {
  let writer = @core.DocumentWriter::new()
  let image = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let font = writer.add_part("font", markdown_test_bold_sfnt(700))
  let layer = writer.add_part("obj", standalone_test_object(image, late_font=Some(font)).encode())
  markdown_spaced_test_view(writer, "a", [[layer]])
  markdown_spaced_test_view(writer, "b", [[layer]])
  let data = writer.write_single()
  let path = "![image](images/" + image[:16].to_owned() + ".png)"
  for mode in ["zip", "none"] {
    let result = write_bytes(data, { ..MarkdownOptions::new(), views: ["b", "a", "b"], images: mode })
    let middle = if mode == "zip" { path + "\n\n" } else { "" }
    let segment = "Caption\n\n" + middle + "Caption\n\n**Bold** *italic* under\n\nClosing\n"
    assert_eq(result.markdown, "# b\n\n" + segment + "\n# a\n\n" + segment + "\n# b\n\n" + segment)
    assert_eq(result.images, if mode == "zip" { 1 } else { 0 })
    assert_eq(result.files.length(), result.images)
    assert_true(result.warnings.is_empty())
  }
}

///|
test "standalone image positioning leaves reused and multi-layer objects on the old path" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let layer = writer.add_part("obj", standalone_test_object(hash).encode())
  let wrapper = markdown_code_object()
  let child = wrapper.add_object(layer, (0, 0, 100, 100))
  wrapper.use_object(child)
  wrapper.use_object_at(child, 1, 1)
  let reused = writer.add_part("obj", wrapper.encode())
  markdown_spaced_test_view(writer, "reused", [[reused]])
  markdown_spaced_test_view(writer, "layers", [[layer, layer]])
  markdown_spaced_test_view(writer, "pages", [[layer], [layer]])
  let bytes = writer.write_single()
  for view in ["reused", "layers", "pages"] {
    let result = write_bytes(bytes, { ..MarkdownOptions::new(), views: [view] })
    assert_true(result.markdown.contains("Closing\n\n![image]("))
    assert_eq(figure_alt_labels(result).length(), 2)
    assert_eq(result.images, 1)
    assert_eq(result.files.length(), 1)
    assert_true(result.warnings.is_empty())
  }
}
