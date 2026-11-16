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
