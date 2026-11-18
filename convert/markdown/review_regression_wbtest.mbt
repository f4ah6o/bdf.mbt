///|
test "review task marker boundary" {
  let doc = @core.open_single(convert(b"- [x]  \n  B").bdf)
  inspect(markdown_text_of_view(doc, doc.manifest.views[0]), content="B")
}

///|
test "HTML and angle-containing paragraphs keep exact legacy join" {
  for (lines, expected) in [
    (["A <wbr  ", "class=\"x\">B"], "A <wbr class=\"x\">B"),
    (["A <wbr  \r", "class=\"x\">B"], "A <wbr\nclass=\"x\">B"),
    (["A <wbr title=\">\"  ", "class=\"x\">B"], "A <wbr title=\">\" class=\"x\">B"),
    (["A <wbr>  ", "B"], "A <wbr> B"),
    (["Use \\<tag  ", "next"], "Use \\<tag next"),
    (["Use <tag  ", "next"], "Use <tag next"),
    (["Use <tag\\  \r", "B > C"], "Use <tag\\\nB > C"),
    (["Use <tag/  \r", "B > C"], "Use <tag/\nB > C"),
    (["Use <tag  \r", "B < C > D"], "Use <tag\nB < C > D"),
    (["A\t", "B < C"], "A B < C"),
    (["A  \r", "B < C"], "A\nB < C"),
  ] {
    assert_eq(md_join_paragraph_lines(lines), expected)
  }
}

///|
test "legacy malformed tag join retains literal text rather than swallowing it" {
  let doc = @core.open_single(convert(b"Use <tag  \r\nB < C > D").bdf)
  assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "Use <tag B < C > D")
}

///|
test "task marker explicit backslash remains distinct from padding" {
  let doc = @core.open_single(convert(b"- [x]\\\n  B").bdf)
  assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "• [x]B")
}
