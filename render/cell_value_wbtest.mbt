///|
test "cell value extension preserves exact display text and empty cells" {
  for value in ["\ufeffline\r\nbreak\ttab<&\"", "", "x".repeat(2049)] {
    let obj = @core.ObjectBuilder::new()
    obj.mark(2, "A1")
    obj.cell_value(value)
    obj.fill_text("short wrapped display", 0.0F, 10.0F, 20.0F)
    let content = extract_text(@core.decode_object_resources(obj.encode()), _ => None)
    assert_eq(table_cells(content)[0].text, value)
  }
  let empty = @core.ObjectBuilder::new()
  empty.mark(2, "B2")
  empty.cell_value("")
  let content = extract_text(@core.decode_object_resources(empty.encode()), _ => None)
  assert_eq(table_cells(content).length(), 1)
  assert_eq(table_cells(content)[0].text, "")
}

///|
test "cell value extensions are scoped and legacy compatible" {
  let obj = @core.ObjectBuilder::new()
  obj.mark(2, "A1")
  obj.ext(b"bdf:cell-value:2\x00future")
  obj.fill_text("legacy", 0.0F, 10.0F, 20.0F)
  obj.cell_value("must not replace after text")
  let content = extract_text(@core.decode_object_resources(obj.encode()), _ => None)
  assert_eq(table_cells(content)[0].text, "legacy")
  let bad = @core.ObjectBuilder::new()
  bad.mark(2, "A1")
  bad.ext(b"bdf:cell-value:1\x00\xff")
  assert_true(try {
    ignore(extract_text(@core.decode_object_resources(bad.encode()), _ => None))
    false
  } catch { _ => true })
  assert_true(try { obj.cell_value("x".repeat(1048577)); false } catch { _ => true })
}

///|
test "cell value size boundaries and unknown namespace" {
  let obj = @core.ObjectBuilder::new()
  obj.mark(2, "A1")
  obj.cell_value("a".repeat(1048576))
  let content = extract_text(@core.decode_object_resources(obj.encode()), _ => None)
  assert_eq(table_cells(content)[0].text.length(), 1048576)
  assert_true(try { obj.cell_value("a".repeat(1048577)); false } catch { _ => true })
  assert_true(try { ignore(@core.decode_cell_value(@utf8.encode("bdf:cell-value:1\x00" + "a".repeat(1048577)))); false } catch { _ => true })
  assert_eq(@core.decode_cell_value(b"bdf:cell-value:9\x00\xff"), None)
}

///|
test "cell value cumulative extension budget fails closed" {
  let obj = @core.ObjectBuilder::new()
  obj.mark(2, "A1")
  obj.cell_value("a".repeat(1048576))
  let resources = @core.decode_object_resources(obj.encode())
  let budget = TextExtractionBudget::new()
  for _ in 0..<63 {
    ignore(extract_text_with_budget(resources, _ => None, budget))
  }
  assert_true(try { ignore(extract_text_with_budget(resources, _ => None, budget)); false } catch { _ => true })
}

///|
test "cell extensions and figure provenance coexist across repeated children" {
  let child = @core.ObjectBuilder::new()
  child.mark(2, "A1") // command 0
  child.cell_value("line\nbreak\ttab") // command 1
  child.fill_text("painted", 0, 10, 20) // command 2
  child.mark(11, "") // command 3
  child.mark(10, "figure") // command 4
  child.mark(14, "figure-data")
  child.mark(11, "")
  let resources = @core.decode_object_resources(child.encode())
  let parent = @core.ObjectBuilder::new()
  let index = parent.add_object(
    "00000000000000000000000000000000",
    (0, 0, 30, 30),
  )
  parent.use_object(index)
  parent.use_object_at(index, 100, 100)
  let object = @core.decode_object_resources(parent.encode())
  let resolve : (String) -> @core.ObjectResources? raise = _ => Some(resources)
  let legacy = extract_text(object, resolve)
  let (content, origins) = extract_text_with_figure_origins(object, resolve)
  assert_legacy_text_equal(legacy, content)
  assert_eq(table_cells(content)[0].text, "line\nbreak\ttab")
  assert_eq(origins.map(origin => origin.path), [[0, 4], [1, 4]])
  for origin in origins {
    assert_eq(content.nodes[origin.node].data, Some("figure-data"))
  }
}
