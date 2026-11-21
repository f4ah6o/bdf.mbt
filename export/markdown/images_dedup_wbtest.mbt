///|
test "markdown exports each repeated image once across pages and views" {
  let writer = @core.DocumentWriter::new()
  let first = writer.add_part("img", b"\x89PNG\r\n\x1a\nfirst")
  let second = writer.add_part("img", b"\x89PNG\r\n\x1a\nsecond")
  let obj = @core.ObjectBuilder::new()
  let a = obj.add_image(first)
  let b = obj.add_image(second)
  obj.image(a, 10.0F, 10.0F, 20.0F, 20.0F)
  obj.image(a, 40.0F, 10.0F, 20.0F, 20.0F)
  obj.image(b, 70.0F, 10.0F, 20.0F, 20.0F)
  let hash = writer.add_part("obj", obj.encode())
  for id in ["first", "second"] {
    writer.add_view(
      Json::object({
        "id": Json::string(id),
        "kind": Json::string("fixed"),
        "pages": Json::array([
          Json::object({
            "w": Json::number(200),
            "h": Json::number(200),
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
  }
  let data = writer.write_single()
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(result.images, 2)
  assert_eq(result.files.length(), 2)
  assert_eq(result.files[0].name, "images/" + first[:16].to_owned() + ".png")
  assert_eq(result.files[1].name, "images/" + second[:16].to_owned() + ".png")
  assert_eq(result.markdown.split(result.files[0].name).to_array().length(), 5)
  assert_eq(result.markdown.split(result.files[1].name).to_array().length(), 3)
  let embedded = write_bytes(data, {
    ..MarkdownOptions::new(),
    images: "embed",
  })
  assert_eq(embedded.images, 2)
  assert_eq(embedded.files.length(), 0)
  assert_eq(
    embedded.markdown.split("data:image/png;base64,").to_array().length(),
    7,
  )
  let omitted = write_bytes(data, { ..MarkdownOptions::new(), images: "none", })
  assert_eq(omitted.images, 0)
  assert_eq(omitted.files.length(), 0)
}

///|
test "markdown recognizes upstream image types and XML-prefixed SVG" {
  assert_eq(image_kind(b"BMtest"), ("bmp", "image/bmp"))
  assert_eq(image_kind(b"\x00\x00\x00\x18ftypavifX"), ("avif", "image/avif"))
  assert_eq(
    image_kind(b"<?xml version='1.0'?><svg></svg>"),
    ("svg", "image/svg+xml"),
  )
  assert_eq(image_kind(b"<html></html>"), ("bin", "application/octet-stream"))
}

///|
test "markdown repeated image paths match the upstream synthetic fixture" {
  let input = @base64.decode(IMAGES_UPSTREAM_BDF[:])
  let result = write_bytes(input, MarkdownOptions::new())
  // The existing exporter supplies a default alt label for unmarked images.
  assert_eq(
    result.markdown.split("![image]").to_array().join("![]"),
    IMAGES_UPSTREAM_MARKDOWN,
  )
  assert_eq(result.images, 1)
  assert_eq(result.files.length(), 1)
}

///|
test "soft masks contribute no Markdown attachments, diagnostics or graphics state" {
  let writer = @core.DocumentWriter::new()
  let visible_bytes = b"\x89PNG\r\n\x1a\nvisible"
  let visible_hash = writer.add_part("img", visible_bytes)
  let mask_hash = writer.add_part("img", b"\x89PNG\r\n\x1a\nmask")
  let missing = "01010101010101010101010101010101"
  let body = markdown_code_object()
  let visible = body.add_image(visible_hash)
  let mask = body.add_image(mask_hash)
  let missing_image = body.add_image(missing)
  let missing_child = body.add_object(missing, (0, 0, 1, 1))
  order_text(body, "Before")
  body.mark(@core.MARK_FIGURE, "Visible")
  body.mask_begin(0, 0, b"")
  body.translate(300, 400)
  body.image(mask, 0, 0, 1, 1)
  body.mask_begin(0, 0, b"")
  body.image_sub(missing_image, 0, 0, 1, 1, 0, 0, 1, 1)
  body.use_object_at(missing_child, 0, 0)
  body.mask_end()
  body.image(mask, 0, 0, 1, 1)
  body.mask_end()
  body.image(visible, 0, 0, 1, 1)
  body.mark(@core.MARK_END, "")
  order_text(body, "After")
  let resources = @core.decode_object_resources(body.encode())
  let data = figure_alt_document(writer, [writer.add_part("obj", body.encode())])
  let document = @core.open_single(data)
  let placements = []
  assert_eq(
    collect_images(document, resources, (1, 0, 0, 1, 0, 0), 0, placements),
    [],
  )
  assert_eq(placements.length(), 1)
  assert_eq((placements[0].x0, placements[0].y0), (0.0, 0.0))
  let result = write_bytes(data, MarkdownOptions::new())
  let name = "images/" + visible_hash[:16].to_owned() + ".png"
  assert_eq(result.markdown, "Before\n\n![Visible](" + name + ")\n\nAfter\n")
  assert_eq(result.images, 1)
  assert_eq(result.files.length(), 1)
  assert_eq(result.files[0].name, name)
  assert_eq(result.files[0].bytes, visible_bytes)
  assert_eq(result.warnings, [])
}
