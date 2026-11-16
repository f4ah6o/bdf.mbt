///|
fn segment_test_manifest() -> @core.Manifest raise {
  let page = "{\"w\":100,\"h\":100,\"layers\":[]}"
  let pages : Array[String] = []
  for _ in 0..<25 {
    pages.push(page)
  }
  @core.parse_manifest(
    "{\"bdf\":1,\"parts\":[],\"views\":[" +
    "{\"id\":\"pages\",\"kind\":\"fixed\",\"pages\":[" +
    pages.join(",") +
    "]}," +
    "{\"id\":\"second\",\"kind\":\"fixed\",\"pages\":[" +
    page +
    "]}]}",
  )
}

///|
test "segment planning aligns pages and clips the last segment" {
  let manifest = segment_test_manifest()
  assert_eq(plan(manifest, 0), { view: "pages", from: 0, to: 10, })
  assert_eq(plan(manifest, 13, have=[{ view: "pages", from: 0, to: 10, }]), {
    view: "pages",
    from: 10,
    to: 20,
  })
  assert_eq(plan(manifest, 24), { view: "pages", from: 20, to: 25, })
  assert_eq(plan(manifest, 24, pages=7), { view: "pages", from: 21, to: 25, })
  assert_eq(plan(manifest, 24, pages=0), { view: "pages", from: 20, to: 25, })
  assert_eq(plan(manifest, 24, pages=2147483647), {
    view: "pages",
    from: 0,
    to: 25,
  })
  assert_eq(
    plan(manifest, 0, view="second", have=[{ view: "pages", from: 1, to: 2, }]),
    { view: "second", from: 0, to: 1, },
  )
}

///|
fn segment_rejects(f : () -> Unit raise) -> Bool {
  try {
    f()
    false
  } catch {
    _ => true
  }
}

///|
test "segment planning rejects invalid pages and held ranges" {
  let manifest = segment_test_manifest()
  assert_true(segment_rejects(() => ignore(plan(manifest, -1))))
  assert_true(segment_rejects(() => ignore(plan(manifest, 25))))
  assert_true(segment_rejects(() => ignore(plan(manifest, 0, view="missing"))))
  let invalid : Array[@core.Segment] = [
    { view: "missing", from: 0, to: 1, },
    { view: "pages", from: -1, to: 1, },
    { view: "pages", from: 3, to: 3, },
    { view: "pages", from: 4, to: 3, },
    { view: "pages", from: 20, to: 26, },
  ]
  for held in invalid {
    assert_true(segment_rejects(() => ignore(plan(manifest, 0, have=[held]))))
  }
  let empty = @core.parse_manifest("{\"bdf\":1,\"parts\":[],\"views\":[]}")
  assert_true(segment_rejects(() => ignore(plan(empty, 0))))
}

///|
test "segment planning covers each page exactly once for each size" {
  let manifest = segment_test_manifest()
  for size in 1..<=31 {
    for page in 0..<25 {
      let selected = plan(manifest, page, pages=size)
      assert_true(selected.from <= page && page < selected.to)
      assert_true(selected.to <= 25)
      assert_eq(selected.from % size, 0)
      assert_eq(
        selected.to - selected.from,
        Int32::min(size, 25 - selected.from),
      )
    }
  }
}
