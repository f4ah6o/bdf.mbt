///|
test "fixed reference artifacts and current-reader differences stay separate" {
  let suite = build_reference()
  assert_eq(suite.cases().length(), 248)
  let artifacts = suite.artifacts()
  assert_eq(artifacts.length(), 249)
  assert_eq(artifacts.last().unwrap().path, "suite.json")
  let files : Map[String, Bytes] = {}
  suite.write_to(fn(path, data) { files[path] = data })
  let roundtrip = read_from(fn(path) { files[path] })
  assert_eq(roundtrip.json_bytes(), suite.json_bytes())
  for a in artifacts {
    assert_eq(files[a.path], a.data)
  }
  let comparisons = roundtrip.compare()
  let actual = comparisons.filter(c => !c.matches).map(c => c.id)
  assert_eq(actual, [
    "json/null-part", "json/opset-1", "json/part-name-uppercase", "json/short-run",
    "json/version-not-integer", "json/whitespace", "object/trailing-bytes", "part/negative-size",
    "part/range-negative-length", "part/range-negative-offset", "part/range-offset-overflows",
    "part/range-past-the-end", "part/unknown-encoding",
  ])
  assert_eq(roundtrip.json_bytes(), suite.json_bytes())
}

///|
test "callback failures propagate and manifest publishes last" {
  let suite = build_reference()
  let mut calls = 0
  let failed = try {
    suite.write_to(fn(_, _) {
      calls += 1
      fail("disk failure")
    })
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_eq(calls, 1)
  assert_true(
    try {
      ignore(read_from(fn(_) { fail("read failure") }))
      false
    } catch {
      _ => true
    },
  )
}

///|
fn test_manifest(cases : String) -> Bytes {
  @utf8.encode(
    "{\"format\":\"bdf-conformance/1\",\"bdf\":1,\"opset\":1,\"generator\":\"test\",\"cases\":" +
    cases +
    "}",
  )
}

///|
fn test_case(id : String, path : String) -> String {
  Json::object({
    "id": Json::string(id),
    "kind": Json::string("object"),
    "input": Json::string(path),
    "expect": Json::object({ "decode": Json::string("ok") }),
  }).stringify()
}

///|
test "unsafe or duplicate paths fail before reading any input" {
  for
    path in [
      "../a.bin", "/inputs/a.bin", "inputs/../a.bin", "inputs/a/../b.bin", "inputs/a\\b.bin",
      "C:\\inputs\\a.bin", "inputs/a.bin/", "inputs/.bin",
    ] {
    let mut calls = 0
    let failed = try {
      ignore(
        read_from(fn(_) {
          calls += 1
          test_manifest("[" + test_case("a", path) + "]")
        }),
      )
      false
    } catch {
      _ => true
    }
    assert_true(failed)
    assert_eq(calls, 1)
  }
  for
    cases in [
      "[" +
      test_case("a", "inputs/a.bin") +
      "," +
      test_case("a", "inputs/b.bin") +
      "]",
      "[" +
      test_case("a", "inputs/a.bin") +
      "," +
      test_case("b", "inputs/a.bin") +
      "]",
    ] {
    assert_true(
      try {
        ignore(read_from(fn(_) { test_manifest(cases) }))
        false
      } catch {
        _ => true
      },
    )
  }
}

///|
test "unknown kinds raise but malformed known formats are observations" {
  assert_true(
    try {
      ignore(observe("unknown", b""))
      false
    } catch {
      _ => true
    },
  )
  for kind in ["single", "object", "paths"] {
    assert_eq(observe(kind, b"").verdict(), "error")
  }
  let s = build_reference()
  let copies = s.cases()
  copies.clear()
  assert_eq(s.cases().length(), 248)
}

///|
test "caller expected cases cannot overwrite reference or mask mismatches" {
  let suite = build_reference()
  let case : Case = {
    id: "caller/empty",
    kind: "single",
    input: "inputs/caller-empty.bin",
    note: "explicit malformed input",
    expect: observe("single", b""),
  }
  let added = suite.with_case(case, b"")
  assert_eq(added.cases().length(), 249)
  assert_eq(suite.cases().length(), 248)
  assert_true(
    try {
      ignore(added.with_case(case, b""))
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(
        suite.with_case(
          { ..case, expect: { ..case.expect, open: "ok", }, },
          b"",
        ),
      )
      false
    } catch {
      _ => true
    },
  )
}

///|
test "manifest requires explicit cases array before reading inputs" {
  for suffix in ["", ",\"cases\":null", ",\"cases\":{}", ",\"cases\":0"] {
    let mut calls = 0
    let rejected = try {
      ignore(read_from(fn(_) {
        calls += 1
        @utf8.encode("{\"format\":\"bdf-conformance/1\",\"bdf\":1,\"opset\":1,\"generator\":\"test\"" + suffix + "}")
      }))
      false
    } catch { _ => true }
    assert_true(rejected)
    assert_eq(calls, 1)
  }
  let empty = read_from(fn(_) { test_manifest("[]") })
  assert_eq(empty.cases().length(), 0)
}
