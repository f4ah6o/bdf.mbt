///|
fn order_text(b : @core.ObjectBuilder, text : String) -> Unit {
  b.mark(0, "")
  b.fill_text(text, 20, 50, 30)
  b.mark(11, "")
}

///|
test "root figures interleave by exact origin with all image modes and dedup" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let b = @core.ObjectBuilder::new()
  let image = b.add_image(hash)
  let font = b.add_font({
    hash: None,
    family: "Example",
    weight: 400,
    style: 0,
  })
  b.font(font, 12)
  order_text(b, "Before")
  b.mark(10, "empty")
  b.mark(11, "")
  b.mark(10, "one")
  b.image(image, 0, 0, 1, 1)
  b.image(image, 0, 0, 1, 1)
  b.mark(11, "")
  b.mark(10, "two")
  b.image(image, 0, 0, 1, 1)
  b.mark(11, "")
  order_text(b, "After")
  let object = writer.add_part("obj", b.encode())
  let data = figure_alt_document(writer, [object])
  for mode in ["zip", "embed", "none"] {
    let result = write_bytes(data, { ..MarkdownOptions::new(), images: mode, })
    let path = if mode == "embed" {
      "data:image/png;base64," + @base64.encode(b"\x89PNG\r\n\x1a\n")
    } else {
      "images/" + hash[:16].to_owned() + ".png"
    }
    let expected = if mode == "none" {
      "Before\n\n*empty*\n\nAfter\n"
    } else {
      "Before\n\n*empty*\n\n![one](" +
      path +
      ")\n\n![one](" +
      path +
      ")\n\n![two](" +
      path +
      ")\n\nAfter\n"
    }
    assert_eq(result.markdown, expected)
    assert_eq(result.images, if mode == "none" { 0 } else { 1 })
    assert_eq(result.files.length(), if mode == "zip" { 1 } else { 0 })
    assert_eq(result.warnings.length(), 0)
  }
}

///|
test "repeated Use and UseAt distinguish identical child figure marks" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let child = @core.ObjectBuilder::new()
  let image = child.add_image(hash)
  child.mark(10, "same")
  child.image(image, 0, 0, 1, 1)
  child.mark(11, "")
  let child_hash = writer.add_part("obj", child.encode())
  let b = @core.ObjectBuilder::new()
  let font = b.add_font({
    hash: None,
    family: "Example",
    weight: 400,
    style: 0,
  })
  b.font(font, 12)
  let child_index = b.add_object(child_hash, (0, 0, 1, 1))
  order_text(b, "Before")
  b.use_object(child_index)
  order_text(b, "Middle")
  b.use_object_at(child_index, 0, 0)
  order_text(b, "After")
  let object = writer.add_part("obj", b.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  let img = "![same](images/" + hash[:16].to_owned() + ".png)"
  assert_eq(
    result.markdown,
    "Before\n\n" + img + "\n\nMiddle\n\n" + img + "\n\nAfter\n",
  )
}

///|
test "nonroot unmarked masked and ActualText skipped child images stay in fallback" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let child = @core.ObjectBuilder::new()
  let image = child.add_image(hash)
  child.mark(10, "skipped")
  child.image(image, 0, 0, 1, 1)
  child.mark(11, "")
  let child_hash = writer.add_part("obj", child.encode())
  let b = @core.ObjectBuilder::new()
  let font = b.add_font({
    hash: None,
    family: "Example",
    weight: 400,
    style: 0,
  })
  b.font(font, 12)
  let image = b.add_image(hash)
  let child_index = b.add_object(child_hash, (0, 0, 1, 1))
  order_text(b, "Before")
  b.image(image, 0, 0, 1, 1)
  b.mark(10, "outer-empty")
  b.mark(10, "inner")
  b.image(image, 0, 0, 1, 1)
  b.mark(11, "")
  b.mark(11, "")
  b.mask_begin(0, 0, b"")
  b.mark(10, "ignored")
  b.image(image, 0, 0, 1, 1)
  b.mask_end()
  b.mark(4, "replacement")
  b.use_object(child_index)
  order_text(b, "After")
  let object = writer.add_part("obj", b.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_true(result.markdown.has_prefix("Before\n\nreplacement\n\nAfter\n\n"))
  assert_eq(figure_alt_labels(result), [
    "![image", "![inner", "![image", "![skipped",
  ])
}

///|
test "ActualText children inheriting a root figure never move even for empty replacement" {
  for replacement in ["", "replacement"] {
    let writer = @core.DocumentWriter::new()
    let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
    let child = @core.ObjectBuilder::new()
    let image = child.add_image(hash)
    child.image(image, 0, 0, 1, 1)
    let child_hash = writer.add_part("obj", child.encode())
    let b = @core.ObjectBuilder::new()
    let font = b.add_font({
      hash: None,
      family: "Example",
      weight: 400,
      style: 0,
    })
    b.font(font, 12)
    let child_index = b.add_object(child_hash, (0, 0, 1, 1))
    order_text(b, "Before")
    b.mark(10, "parent")
    b.mark(4, replacement)
    b.use_object(child_index)
    b.mark(11, "")
    order_text(b, "After")
    let object = writer.add_part("obj", b.encode())
    let result = write_bytes(
      figure_alt_document(writer, [object]),
      MarkdownOptions::new(),
    )
    assert_true(result.markdown.has_prefix("Before\n\nAfter\n\n![parent]"))
  }
}

///|
test "running suppression keeps root figure origins stable across pages" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let b = @core.ObjectBuilder::new()
  let image = b.add_image(hash)
  let font = b.add_font({
    hash: None,
    family: "Example",
    weight: 400,
    style: 0,
  })
  b.font(font, 5)
  b.mark(0, "")
  b.fill_text("Header", 10, 5, 20)
  b.mark(11, "")
  order_text(b, "Before")
  b.mark(10, "figure")
  b.image(image, 10, 50, 10, 10)
  b.mark(11, "")
  order_text(b, "After")
  let object = writer.add_part("obj", b.encode())
  let data = figure_alt_document(writer, [object, object])
  let result = write_bytes(data, MarkdownOptions::new())
  let img = "![figure](images/" + hash[:16].to_owned() + ".png)"
  assert_eq(
    result.markdown,
    "Before\n\n" + img + "\n\nAfter\n\nBefore\n\n" + img + "\n\nAfter\n",
  )
  let keep = write_bytes(data, { ..MarkdownOptions::new(), keep_running: true, })
  assert_true(keep.markdown.has_prefix("Header\n\nBefore\n\n" + img))
}

///|
test "ambiguous sidecar identity uses legacy fallback rather than guessing" {
  let b = @core.ObjectBuilder::new()
  let font = b.add_font({
    hash: None,
    family: "Example",
    weight: 400,
    style: 0,
  })
  b.font(font, 12)
  order_text(b, "Before")
  b.mark(10, "figure")
  b.mark(11, "")
  order_text(b, "After")
  let resources = @core.decode_object_resources(b.encode())
  let (content, origins) = @render.extract_text_with_figure_origins(resources, _ => {
    None
  })
  assert_eq(origins.length(), 1)
  origins.push(origins[0])
  let image = placement(
    (1, 0, 0, 1, 0, 0),
    "unused",
    0,
    0,
    1,
    1,
    "figure",
    origin=Some(origins[0].path),
  )
  assert_eq(
    ordered_figure_blocks(
      content,
      origins,
      [image],
      ["image-block"],
      MarkdownOptions::new(),
    ),
    ["Before", "After", "image-block"],
  )
}

///|
test "child ActualText pending state forces layer fallback including sibling figures" {
  for replacement in ["", "replacement"] {
    let writer = @core.DocumentWriter::new()
    let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
    let actual = @core.ObjectBuilder::new()
    actual.mark(4, replacement)
    let actual_hash = writer.add_part("obj", actual.encode())
    let child = @core.ObjectBuilder::new()
    let image = child.add_image(hash)
    child.image(image, 0, 0, 1, 1)
    let child_hash = writer.add_part("obj", child.encode())
    let b = @core.ObjectBuilder::new()
    let font = b.add_font({
      hash: None,
      family: "Example",
      weight: 400,
      style: 0,
    })
    b.font(font, 12)
    let image = b.add_image(hash)
    let a = b.add_object(actual_hash, (0, 0, 1, 1))
    let c = b.add_object(child_hash, (0, 0, 1, 1))
    order_text(b, "Before")
    b.mark(10, "unrelated")
    b.image(image, 0, 0, 1, 1)
    b.mark(11, "")
    b.mark(10, "parent")
    b.use_object(a)
    b.use_object(c)
    b.mark(11, "")
    order_text(b, "After")
    let object = writer.add_part("obj", b.encode())
    let result = write_bytes(
      figure_alt_document(writer, [object]),
      MarkdownOptions::new(),
    )
    assert_true(result.markdown.has_prefix("Before\n\nAfter\n\n![unrelated]"))
    assert_eq(figure_alt_labels(result), ["![unrelated", "![parent"])
  }
}
