///|
const MISSING_LAYER_HASH : String = "0123456789abcdef0123456789abcdef"

///|
fn layer_error_document(
  kind : String,
  broken_role~ : String = "body",
  separate_view~ : Bool = false,
) -> (Bytes, String) raise {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let font = object.add_font({
    hash: None,
    family: "sans-serif",
    weight: 400,
    style: 0,
  })
  object.font(font, 10)
  object.mark(0, "")
  object.fill_text("Available body", 20, 90, 80)
  object.mark(11, "")
  let good = writer.add_part("obj", object.encode())
  let broken = if kind == "missing" {
    MISSING_LAYER_HASH
  } else {
    writer.add_part("obj", b"invalid object")
  }
  let good_layer = Json::object({
    "role": Json::string("body"),
    "obj": Json::string(good),
  })
  let broken_layer = Json::object({
    "role": Json::string(broken_role),
    "obj": Json::string(broken),
  })
  let add_view = (id, layers) => {
    writer.add_view(
      Json::object({
        "id": id,
        "kind": Json::string("fixed"),
        "pages": Json::array([
          Json::object({
            "w": Json::number(400),
            "h": Json::number(500),
            "layers": Json::array(layers),
          }),
        ]),
      }),
    )
  }
  if separate_view {
    add_view(Json::string("valid"), [good_layer])
    add_view(Json::string("broken"), [broken_layer])
  } else {
    let layers = if kind == "valid" {
      [good_layer]
    } else {
      [good_layer, broken_layer]
    }
    add_view(Json::string("valid"), layers)
  }
  (writer.write_single(), broken)
}

///|
test "Markdown export fails for a selected missing layer" {
  let (data, hash) = layer_error_document("missing")
  let diagnostic = "markdownbdf: object " + hash + " missing or invalid"
  let error = try {
    ignore(write_bytes(data, MarkdownOptions::new()))
    None
  } catch {
    MarkdownError(message) => Some(message)
    error => raise error
  }
  assert_eq(error, Some(diagnostic))
}

///|
test "Markdown export fails for a selected undecodable layer" {
  let (data, hash) = layer_error_document("invalid")
  let diagnostic = "markdownbdf: object " + hash + " missing or invalid"
  let error = try {
    ignore(write_bytes(data, MarkdownOptions::new()))
    None
  } catch {
    MarkdownError(message) => Some(message)
    error => raise error
  }
  assert_eq(error, Some(diagnostic))
}

///|
test "Markdown export reads only layers in scope" {
  let options = MarkdownOptions::new()
  let (valid, _) = layer_error_document("valid")
  let expected = write_bytes(valid, options)
  assert_eq(expected.markdown, "Available body\n")
  assert_true(expected.warnings.is_empty())
  for kind in ["missing", "invalid"] {
    let (skipped, _) = layer_error_document(kind, broken_role="header")
    let (unselected, _) = layer_error_document(kind, separate_view=true)
    for
      (data, settings) in [
        (skipped, options),
        (unselected, { ..options, views: ["valid"], }),
      ] {
      let result = write_bytes(data, settings)
      assert_eq(result.markdown, expected.markdown)
      assert_eq(result.views, 1)
      assert_true(result.warnings.is_empty())
      assert_true(result.files.is_empty())
    }
  }
}
