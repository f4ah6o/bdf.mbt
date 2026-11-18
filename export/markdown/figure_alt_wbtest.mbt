///|
fn figure_alt_document(
  writer : @core.DocumentWriter,
  objects : Array[String],
) -> Bytes raise {
  let pages = objects.map(hash => {
    Json::object({
      "w": Json::number(100),
      "h": Json::number(100),
      "layers": Json::array([
        Json::object({ "role": Json::string("body"), "obj": Json::string(hash) }),
      ]),
    })
  })
  writer.add_view(
    Json::object({
      "id": Json::string("test"),
      "kind": Json::string("fixed"),
      "pages": Json::array(pages),
    }),
  )
  writer.write_single()
}

///|
fn figure_alt_labels(result : MarkdownResult) -> Array[String] {
  result.markdown
  .split("\n")
  .filter(line => line.has_prefix("!["))
  .map(line => line.split("](").to_array()[0].to_string())
  .to_array()
}

///|
test "figure alts follow placements not figure or resource indices" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let b = @core.ObjectBuilder::new()
  let image = b.add_image(hash)
  b.image(image, 0, 0, 1, 1)
  b.mark(10, "empty figure")
  b.mark(11, "")
  b.mark(10, "outer")
  b.image(image, 0, 0, 1, 1)
  b.image_sub(image, 0, 0, 1, 1, 0, 0, 1, 1)
  b.mark(10, "inner]")
  b.image(image, 0, 0, 1, 1)
  b.mark(11, "")
  b.image(image, 0, 0, 1, 1)
  b.mark(10, "")
  b.image(image, 0, 0, 1, 1)
  b.mark(11, "")
  b.mark(11, "")
  b.image(image, 0, 0, 1, 1)
  let object = writer.add_part("obj", b.encode())
  let data = figure_alt_document(writer, [object])
  for mode in ["zip", "embed"] {
    let result = write_bytes(data, { ..MarkdownOptions::new(), images: mode, })
    assert_eq(figure_alt_labels(result), [
      "![image", "![outer", "![outer", "![inner\\]", "![outer", "![image", "![image",
    ])
    assert_eq(result.images, 1)
    assert_eq(result.files.length(), if mode == "zip" { 1 } else { 0 })
    assert_eq(result.warnings.length(), 0)
  }
  let none = write_bytes(data, { ..MarkdownOptions::new(), images: "none", })
  assert_eq(none.images, 0)
  assert_eq(none.files.length(), 0)
  assert_eq(figure_alt_labels(none), [])
}

///|
test "figure alts survive list item and table cell parent closures" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let b = @core.ObjectBuilder::new()
  let image = b.add_image(hash)
  b.mark(10, "outer")
  for container in [7, 9] {
    b.mark(container.to_byte(), "")
    let child = if container == 7 { 8 } else { 2 }
    b.mark(child.to_byte(), "0 0")
    b.mark(10, "nested")
    b.image(image, 0, 0, 1, 1)
    b.mark(11, "")
    b.mark(child.to_byte(), "1 0")
    b.image(image, 0, 0, 1, 1)
    b.mark(11, "") // Closes both item/cell and list/table, not the figure.
    b.image(image, 0, 0, 1, 1)
  }
  b.mark(11, "")
  b.image(image, 0, 0, 1, 1)
  let object = writer.add_part("obj", b.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(figure_alt_labels(result), [
    "![nested", "![outer", "![outer", "![nested", "![outer", "![outer", "![image",
  ])
}

///|
test "mask marks do not change figure association and graphics restore does not close it" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let b = @core.ObjectBuilder::new()
  let image = b.add_image(hash)
  b.save()
  b.mark(10, "outer")
  b.restore()
  b.mask_begin(0, 0, b"")
  b.mark(11, "")
  b.mask_begin(0, 0, b"")
  b.mark(10, "masked")
  b.mask_end()
  b.mark(11, "")
  b.mask_end()
  b.image(image, 0, 0, 1, 1)
  b.mark(11, "")
  b.image(image, 0, 0, 1, 1)
  let object = writer.add_part("obj", b.encode())
  assert_eq(
    figure_alt_labels(
      write_bytes(figure_alt_document(writer, [object]), MarkdownOptions::new()),
    ),
    ["![outer", "![image"],
  )
}

///|
test "Use and UseAt inherit figure alts without leaking child or layer state" {
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
  let leaf = @core.ObjectBuilder::new()
  let image = leaf.add_image(hash)
  leaf.image(image, 0, 0, 1, 1)
  leaf.mark(10, "leaf") // Deliberately unclosed child figure.
  leaf.image(image, 0, 0, 1, 1)
  let leaf_hash = writer.add_part("obj", leaf.encode())
  let middle = @core.ObjectBuilder::new()
  let image = middle.add_image(hash)
  let child = middle.add_object(leaf_hash, (0, 0, 1, 1))
  middle.use_object_at(child, 3, 4)
  middle.image(image, 0, 0, 1, 1)
  middle.mark(11, "") // A child may close its inherited local copy only.
  middle.image(image, 0, 0, 1, 1)
  let middle_hash = writer.add_part("obj", middle.encode())
  let b = @core.ObjectBuilder::new()
  let image = b.add_image(hash)
  let child = b.add_object(middle_hash, (0, 0, 4, 5))
  b.mark(10, "parent")
  b.use_object(child)
  b.image(image, 0, 0, 1, 1)
  b.mark(11, "")
  b.use_object_at(child, 10, 20)
  b.image(image, 0, 0, 1, 1)
  b.mark(10, "unclosed layer")
  let first = writer.add_part("obj", b.encode())
  let plain = @core.ObjectBuilder::new()
  let image = plain.add_image(hash)
  plain.image(image, 0, 0, 1, 1)
  let second = writer.add_part("obj", plain.encode())
  // Second page and a second layer start with no figure inherited.
  writer.add_view(
    Json::object({
      "id": Json::string("layers"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(100),
          "h": Json::number(100),
          "layers": Json::array([
            Json::object({
              "role": Json::string("body"),
              "obj": Json::string(first),
            }),
            Json::object({
              "role": Json::string("body"),
              "obj": Json::string(second),
            }),
          ]),
        }),
      ]),
    }),
  )
  let data = figure_alt_document(writer, [second])
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(figure_alt_labels(result), [
    "![parent", "![leaf", "![parent", "![image", "![parent", "![image", "![leaf",
    "![image", "![image", "![image", "![image", "![image",
  ])
  assert_eq(result.images, 1)
  assert_eq(result.files.length(), 1)
  assert_eq(result.warnings.length(), 0)
}

///|
test "figure alt collection preserves missing resource warnings" {
  let writer = @core.DocumentWriter::new()
  let b = @core.ObjectBuilder::new()
  let object = writer.add_part("obj", b.encode())
  let document = @core.open_single(figure_alt_document(writer, [object]))
  let missing = "00000000000000000000000000000000"
  let child = b.add_object(missing, (0, 0, 1, 1))
  b.mark(10, "unavailable")
  b.use_object(child)
  let resources = @core.decode_object_resources(b.encode())
  let placements : Array[ImagePlacement] = []
  assert_eq(
    collect_images(document, resources, (1, 0, 0, 1, 0, 0), 0, placements),
    ["image child object could not be read"],
  )
  let warnings : Array[String] = []
  let files : Array[MarkdownFile] = []
  let emitted : Map[String, String] = {}
  let image = placement((1, 0, 0, 1, 0, 0), missing, 0, 0, 1, 1, "unavailable")
  assert_eq(
    image_markdown(document, image, image.alt, "none", files, warnings, emitted),
    "",
  )
  assert_eq(warnings.length(), 0)
  assert_eq(
    image_markdown(document, image, image.alt, "zip", files, warnings, emitted),
    "",
  )
  assert_eq(warnings, ["image part could not be read"])
  assert_eq(files.length(), 0)
  assert_eq(emitted.length(), 0)
}
