///|
test "all fixed named references roundtrip including legacy attribute boundaries" {
  assert_eq(html_named_entities.length(), 2231)
  for name, expected in html_named_entities {
    assert_eq(unescape_string("&" + name), expected)
    assert_eq(unescape_string("&" + name, attribute=true), expected)
    if !name.has_suffix(";") {
      assert_eq(
        unescape_string("&" + name + "=x", attribute=true),
        "&" + name + "=x",
      )
      assert_eq(
        unescape_string("&" + name + "0", attribute=true),
        "&" + name + "0",
      )
    }
  }
}
