///|
test "arguments accept only complete read-only commands" {
  assert_eq(command(["bdf", "--help"]), Help)
  assert_eq(command(["bdf", "--version"]), Version)
  assert_eq(
    command(["bdf", "manifest", "空 白.bdf"]),
    Manifest("空 白.bdf"),
  )
  assert_eq(command(["bdf", "ls", "x"]), List("x"))
  for
    args in [
      ["bdf"],
      ["bdf", "manifest"],
      ["bdf", "ls", ""],
      ["bdf", "ls", "x", "--out", "y"],
      ["bdf", "generate", "x"],
    ] {
    assert_eq(command(args), Invalid)
  }
}

///|
test "listing preserves manifest order and JSON escaping" {
  let manifest = @core.parse_manifest(
    "{\"bdf\":1,\"parts\":[],\"views\":[{\"id\":\"日本語\\n\\\"x\",\"kind\":\"fixed\",\"pages\":[]},{\"id\":\"first\",\"kind\":\"fixed\",\"pages\":[]}]}",
  )
  let result = list_json(manifest)
  assert_true(
    result
    is {
      "schema": "bdf-ls/1",
      "views": [{ "id": "日本語\n\"x", .. }, { "id": "first", .. }],
      "parts": [],
      ..
    },
  )
  assert_true(result.stringify().contains("\\n"))
}
