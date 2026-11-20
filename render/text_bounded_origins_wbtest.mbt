///|
fn bounded_origin_child() -> @core.ObjectResources raise {
  let body = @core.ObjectBuilder::new()
  let image = body.add_image("22222222222222222222222222222222")
  body.mark(@core.MARK_FIGURE, "Child")
  body.image(image, 10, 10, 25, 25)
  body.fill_text("child text", 10, 11, 24)
  body.link(10, 10, 25, 25, "https://example.test")
  body.mark(@core.MARK_END, "")
  @core.decode_object_resources(body.encode())
}

///|
fn bounded_origin_root(count : Int) -> @core.ObjectResources raise {
  let body = @core.ObjectBuilder::new()
  let sub = body.add_object("11111111111111111111111111111111", (0, 0, 100, 100))
  let missing = body.add_object("33333333333333333333333333333333", (0, 0, 100, 100))
  body.mark(@core.MARK_CELL, "A1")
  body.cell_value("Complete")
  body.mark(@core.MARK_END, "")
  body.use_object(missing)
  body.mask_begin(0, 0, b"")
  body.use_object(sub)
  body.mask_end()
  body.mark(@core.MARK_ALT_TEXT, "replacement")
  body.use_object(sub)
  for index in 0..<count {
    if index % 2 == 0 {
      body.use_object(sub)
    } else {
      body.use_object_at(sub, 10, 10)
    }
  }
  body.mark(@core.MARK_FIGURE, "Root after children")
  body.fill_text("last", 10, 70, 24)
  body.mark(@core.MARK_END, "")
  @core.decode_object_resources(body.encode())
}

///|
test "bounded origins stop before the seventeenth visit and keep legacy extraction" {
  let child = bounded_origin_child()
  for count in [15, 16, 64] {
    let root = bounded_origin_root(count)
    let old_calls : Array[String] = []
    let new_calls : Array[String] = []
    let resolve : (String) -> @core.ObjectResources? raise = fn(hash : String) {
      if hash == "33333333333333333333333333333333" { None } else { Some(child) }
    }
    let (legacy, old_origins, old_images) = extract_text_with_media_origins(root, hash => {
      old_calls.push(hash)
      resolve(hash)
    })
    let (content, complete, images) = extract_text_with_bounded_media_origins(root, hash => {
      new_calls.push(hash)
      resolve(hash)
    })
    assert_eq(new_calls, old_calls)
    assert_eq(new_calls.length(), count + 2)
    assert_legacy_text_equal(content, legacy)
    assert_eq(images.length(), count)
    for owner, _ in old_images {
      assert_true(images.contains(owner))
    }
    assert_eq(old_origins.length(), count + 1)
    if count == 15 {
      guard complete is Some(origins) else { fail("expected the complete sidecar") }
      assert_eq(origins.map(item => (item.node, item.path)),
        old_origins.map(item => (item.node, item.path)))
    } else {
      assert_true(complete is None)
    }
    // Inspect the same private recording path to distinguish failure from
    // recording every origin and discarding the result after extraction.
    let partial : Array[FigureOrigin] = []
    let limit = FigureOriginLimit::new()
    ignore(extract_text_internal(
      root, resolve, TextExtractionBudget::new(), false,
      figure_origins=Some(partial), origin_limit=Some(limit),
    ))
    assert_eq(limit.visits, 0)
    assert_eq(partial.length(), if count == 15 { 16 } else { 15 })
    assert_eq(limit.stopped, count > 15)
  }
}

///|
test "bounded origins use the aggregate raw opcode bytes at their exact limit" {
  let root = bounded_origin_root(1)
  let base = bounded_origin_child()
  for extra in [0, 1] {
    let pad = 32768 - root.object.ops.length() - base.object.ops.length() + extra
    // Restore on an empty local stack is a no-op.
    let child = { ..base, object: { ..base.object, ops: base.object.ops + Bytes::make(pad, b'\x02') } }
    let resolve : (String) -> @core.ObjectResources? raise = fn(hash : String) {
      if hash == "33333333333333333333333333333333" { None } else { Some(child) }
    }
    let (old, _, old_images) = extract_text_with_media_origins(root, resolve)
    let (text, origins, images) = extract_text_with_bounded_media_origins(root, resolve)
    assert_legacy_text_equal(text, old)
    assert_eq(images.length(), old_images.length())
    if extra == 0 {
      assert_eq(origins.unwrap().length(), 2)
    } else {
      assert_true(origins is None)
    }
  }
}

///|
test "bounded origins preserve ordinary recursive errors" {
  let body = @core.ObjectBuilder::new()
  let index = body.add_object("00000000000000000000000000000000", (0, 0, 1, 1))
  body.use_object(index)
  let resources = @core.decode_object_resources(body.encode())
  let resolve : (String) -> @core.ObjectResources? raise = fn(_hash : String) { Some(resources) }
  let legacy = try {
    ignore(extract_text_with_media_origins(resources, resolve))
    ""
  } catch {
    InvalidOperands(message) => message
    error => raise error
  }
  let bounded = try {
    ignore(extract_text_with_bounded_media_origins(resources, resolve))
    ""
  } catch {
    InvalidOperands(message) => message
    error => raise error
  }
  assert_eq(bounded, legacy)
  assert_eq(bounded, "objects draw objects too deep")
}
