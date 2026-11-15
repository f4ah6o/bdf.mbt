///|
test "Markdown decodes upstream legacy encodings in priority order" {
  let cases : Array[(Bytes, String)] = [
    (b"# \x8c\xa9\x8f\x6f\x82\xb5\n\n\x96\x7b\x95\xb6", "見出し本文"),
    (b"# \xa4\xb3\xa4\xf3\xa4\xcb\xa4\xc1\xa4\xcf\n\n\xc6\xfc\xcb\xdc\xb8\xec", "こんにちは日本語"),
    (b"# caf\xe9\n\nR\xe9sum\xe9", "caféRésumé"),
  ]
  for (input, expected) in cases {
    let result = convert(input)
    let document = @core.open_single(result.bdf)
    assert_eq(markdown_text_of_view(document, document.manifest.views[0]), expected)
  }
}

///|
test "Markdown honors valid UTF-8 and strips an optional UTF-8 BOM" {
  let source = "# あ�\n\n本文"
  assert_eq(md_decode_text(@utf8.encode(source)), source)
  assert_eq(md_decode_text(b"\xef\xbb\xbf# \x8c\xa9\x8f\x6f\x82\xb5"), "# 見出し")
  assert_eq(md_decode_text(b"\xef\xbb\xbfhello"), "hello")
  assert_eq(md_decode_text(b"\xef\xbb\xbf\xef\xbb\xbfhello"), "\u{feff}hello")
  // An ambiguous single byte is valid Shift_JIS, so it precedes Windows-1252.
  assert_eq(md_decode_text(b"\xa6"), "ｦ")
}
