///|
test "review task marker boundary" {
  let doc = @core.open_single(convert(b"- [x]  \n  B").bdf)
  inspect(markdown_text_of_view(doc, doc.manifest.views[0]), content="B")
}
///|
test "review multiline inline html" {
  let doc = @core.open_single(convert(b"A <wbr  \nclass=\"x\">B").bdf)
  inspect(markdown_text_of_view(doc, doc.manifest.views[0]), content="A B")
}

///|
test "inline html boundary keeps quoted angle and trailing hard break" {
  for source in ["A <wbr  \r\nclass=\"x\">B"] {
    let doc = @core.open_single(convert(@utf8.encode(source)).bdf)
    assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "A B")
  }
  assert_eq(md_join_paragraph_lines(["A <wbr title=\">\"  ", "class=\"x\">B"]), "A <wbr title=\">\" class=\"x\">B")
  let joined = md_join_paragraph_lines(["A <wbr>  ", "B"])
  assert_eq(joined, "A <wbr>  \nB")
}

///|
test "literal angle openers do not suppress explicit breaks" {
  for lines in [["Use \\<tag\\", "next"], ["Use \\<tag  ", "next"], ["Use <tag  ", "next"]] {
    let joined = md_join_paragraph_lines(lines)
    assert_true(joined.contains("\n"))
  }
  let doc = @core.open_single(convert(b"- [x]\\\n  B").bdf)
  assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "• [x]B")
}

///|
test "tag-like text cannot consume explicit backslash boundary" {
  let source = "Use <tag\\\nB > C"
  let joined = md_join_paragraph_lines(source.split("\n").map(x => x.to_owned()).to_array())
  assert_eq(joined, source)
  let doc = @core.open_single(convert(@utf8.encode(source)).bdf)
  assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "Use <tagB > C")
}

///|
test "malformed tag name preserves CRLF backslash boundary" {
  let doc = @core.open_single(convert(b"Use <tag\\  \r\nB > C").bdf)
  // Fixed upstream preserves this literal backslash before the two-space break.
  assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "Use <tag\\B > C")
}

///|
test "bare slash tag-like opener preserves CRLF text" {
  let doc = @core.open_single(convert(b"Use <tag/  \r\nB > C").bdf)
  assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "Use <tag/B > C")
}
