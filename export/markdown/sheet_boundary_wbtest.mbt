///|
fn markdown_boundary_fixture(
  first_x : Float,
  first_y : Float,
  second_x : Float,
  second_y : Float,
  first_value~ : String? = None,
  second_value~ : String? = None,
) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let tiles : Map[String, Json] = {}
  for
    i, (x, y, value) in [
      (first_x, first_y, first_value),
      (second_x, second_y, second_value),
    ] {
    let obj = @core.ObjectBuilder::new()
    let font = obj.add_font({
      hash: None,
      family: "sans-serif",
      weight: 400,
      style: 0,
    })
    obj.font(font, 10.0F)
    obj.mark(@core.MARK_CELL, "A1")
    if value is Some(text) {
      obj.cell_value(text)
    }
    obj.fill_text(if i == 0 { "first" } else { "second" }, x, y, 30.0F)
    obj.mark(@core.MARK_END, "")
    tiles["\{i},0"] = Json::string(writer.add_part("obj", obj.encode()))
  }
  writer.add_view(
    Json::object({
      "id": Json::string("sheet"),
      "kind": Json::string("sheet"),
      "tile": Json::number(100),
      "tiles": Json::object(tiles),
    }),
  )
  writer.write_single()
}

///|
test "markdown clipped empty tile cell cannot hide a later visible value" {
  for
    (x, y, next_x, next_y) in [
      (100.0F, 20.0F, 0.0F, 20.0F),
      (10.0F, 100.0F, 10.0F, 0.0F),
      (-1.0F, 20.0F, 99.0F, 20.0F),
      (10.0F, -1.0F, 10.0F, 99.0F),
    ] {
    let result = write_bytes(
      markdown_boundary_fixture(x, y, next_x, next_y),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, "|  |\n| --- |\n| second |\n")
  }
}

///|
test "markdown tile duplicate precedence preserves visible and complete values" {
  let options = MarkdownOptions::new()
  assert_true(
    write_bytes(markdown_boundary_fixture(10.0F, 20.0F, 10.0F, 20.0F), options).markdown.contains(
      "| first |",
    ),
  )
  let empty = write_bytes(
    markdown_boundary_fixture(100.0F, 20.0F, 0.0F, 20.0F, first_value=Some("")),
    options,
  )
  assert_false(empty.markdown.contains("second"))
  let complete = write_bytes(
    markdown_boundary_fixture(10.0F, 20.0F, 10.0F, 20.0F, second_value=Some("")),
    options,
  )
  assert_false(complete.markdown.contains("first"))
  let both = write_bytes(
    markdown_boundary_fixture(100.0F, 20.0F, 100.0F, 20.0F),
    options,
  )
  assert_false(both.markdown.contains("first"))
  assert_false(both.markdown.contains("second"))
}

///|
test "markdown upstream sheet preserves values on both vertical tile boundaries" {
  let result = write_bytes(
    @base64.decode(SHEET_UPSTREAM_BDF[:]),
    MarkdownOptions::new(),
  )
  for
    value in [
      "| row 137 | 18769 | straddles the tile boundary |", "| row 272 | 73984 |",
    ] {
    assert_true(SHEET_UPSTREAM_MARKDOWN.contains(value))
    assert_true(result.markdown.contains(value), msg=value)
    assert_eq(result.markdown.split(value).to_array().length(), 2)
  }
}
