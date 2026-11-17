///|
fn assert_legacy_text_equal(a : TextContent, b : TextContent) -> Unit raise {
  assert_eq(a.runs.length(), b.runs.length())
  assert_eq(a.links.length(), b.links.length())
  assert_eq(a.nodes.length(), b.nodes.length())
  for i, left in a.runs {
    let right = b.runs[i]
    assert_eq(left.text, right.text)
    assert_eq(left.x, right.x)
    assert_eq(left.y, right.y)
    assert_eq(left.advance, right.advance)
    assert_eq(left.size, right.size)
    assert_eq(left.align, right.align)
    assert_eq(left.matrix, right.matrix)
    assert_eq(left.separator, right.separator)
    assert_eq(left.ordinal, right.ordinal)
    assert_eq(left.alt_text, right.alt_text)
    assert_eq(left.lang, right.lang)
    assert_eq(left.node, right.node)
    match (left.font, right.font) {
      (Some(l), Some(r)) => {
        assert_eq(l.hash, r.hash)
        assert_eq(l.family, r.family)
        assert_eq(l.weight, r.weight)
        assert_eq(l.style, r.style)
      }
      (None, None) => ()
      _ => fail("font mismatch")
    }
  }
  for i, left in a.links {
    let right = b.links[i]
    assert_eq(left.x, right.x)
    assert_eq(left.y, right.y)
    assert_eq(left.width, right.width)
    assert_eq(left.height, right.height)
    assert_eq(left.url, right.url)
    assert_eq(left.after, right.after)
    assert_eq(left.node, right.node)
  }
  for i, left in a.nodes {
    let right = b.nodes[i]
    assert_eq(left.kind, right.kind)
    assert_eq(left.parent, right.parent)
    assert_eq(left.level, right.level)
    assert_eq(left.row, right.row)
    assert_eq(left.col, right.col)
    assert_eq(left.rows, right.rows)
    assert_eq(left.cols, right.cols)
    assert_eq(left.scope, right.scope)
    assert_eq(left.alt, right.alt)
    assert_eq(left.bounds, right.bounds)
    assert_eq(left.data, right.data)
    assert_eq(left.code, right.code)
    assert_eq(left.quote, right.quote)
    assert_eq(left.list, right.list)
  }
}

///|
test "figure sidecar preserves every legacy field and distinguishes repeated use paths" {
  let child = @core.ObjectBuilder::new()
  child.mark(10, "same")
  child.mark(14, "data-id")
  child.mark(12, "ja")
  let font = child.add_font({
    hash: None,
    family: "Example",
    weight: 700,
    style: 1,
  })
  child.font(font, 12)
  child.mark(0, "code quote")
  child.fill_text("Inside", 2, 3, 20)
  child.link(0, 0, 30, 30, "https://example.test")
  child.mark(11, "")
  let resources = @core.decode_object_resources(child.encode())
  let parent = @core.ObjectBuilder::new()
  let index = parent.add_object(
    "00000000000000000000000000000000",
    (0, 0, 30, 30),
  )
  parent.use_object(index)
  parent.use_object_at(index, 100, 100)
  parent.mask_begin(0, 0, b"")
  parent.mark(10, "masked")
  parent.use_object(index)
  parent.mask_end()
  parent.mark(4, "ActualText")
  parent.use_object(index)
  let object = @core.decode_object_resources(parent.encode())
  let resolve : (String) -> @core.ObjectResources? raise = fn(_hash) {
    Some(resources)
  }
  let legacy = extract_text(object, resolve)
  let (actual, origins) = extract_text_with_figure_origins(object, resolve)
  assert_legacy_text_equal(legacy, actual)
  assert_eq(origins.map(origin => origin.path), [[0, 0], [1, 0]])
  assert_eq(origins.map(origin => origin.node), [0, 2])
  assert_true(actual.runs.last().unwrap().alt_text)
  // No optional sidecar means no root/child path arrays are created in the
  // implementation: both allocations are guarded by Option::map/Some.
}

///|
test "sidecar nested figures and child leakage retain legacy structure exactly" {
  let child = @core.ObjectBuilder::new()
  child.mark(10, "child-unclosed")
  let resource = @core.decode_object_resources(child.encode())
  let b = @core.ObjectBuilder::new()
  let index = b.add_object("00000000000000000000000000000000", (0, 0, 1, 1))
  b.mark(10, "parent")
  b.use_object(index)
  b.mark(11, "")
  b.mark(10, "nested")
  b.mark(11, "")
  b.mark(11, "")
  let object = @core.decode_object_resources(b.encode())
  let resolve : (String) -> @core.ObjectResources? raise = fn(_hash) {
    Some(resource)
  }
  let (actual, origins) = extract_text_with_figure_origins(object, resolve)
  assert_legacy_text_equal(extract_text(object, resolve), actual)
  assert_eq(origins.map(origin => origin.path), [[0], [1, 0], [3]])
  assert_eq(actual.nodes.map(node => node.parent), [-1, 0, 0])
}

///|
test "sidecar and legacy reject the same depth and sticky budget failures" {
  let b = @core.ObjectBuilder::new()
  let index = b.add_object("00000000000000000000000000000000", (0, 0, 1, 1))
  b.use_object(index)
  let object = @core.decode_object_resources(b.encode())
  let resolve : (String) -> @core.ObjectResources? raise = fn(_hash) {
    Some(object)
  }
  let legacy = try {
    ignore(extract_text(object, resolve))
    "unexpected success"
  } catch {
    InvalidOperands(message) => message
    error => raise error
  }
  let actual = try {
    ignore(extract_text_with_figure_origins(object, resolve))
    "unexpected success"
  } catch {
    InvalidOperands(message) => message
    error => raise error
  }
  assert_eq(actual, legacy)
  assert_eq(actual, "objects draw objects too deep")
  let budget = TextExtractionBudget::new()
  budget.failure = Some("objects are drawn too many times")
  let origins : Array[FigureOrigin] = []
  let message = try {
    ignore(
      extract_text_internal(
        object,
        resolve,
        budget,
        false,
        figure_origins=Some(origins),
      ),
    )
    "unexpected success"
  } catch {
    InvalidOperands(message) => message
    error => raise error
  }
  assert_eq(message, "objects are drawn too many times")
  assert_eq(origins.length(), 0)
}
