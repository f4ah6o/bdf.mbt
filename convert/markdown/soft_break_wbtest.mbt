///|
test "CJK source soft breaks cross inline styles without adding spaces" {
  for (source, expected) in [
    ("日本\n語", "日本語"),
    ("日本**語**\n文章", "日本語文章"),
    ("日本\n**語**", "日本語"),
    ("**日本\n語**", "日本語"),
    ("[日本](https://example.com)\n語", "日本語"),
    ("日本\n[語](https://example.com)", "日本語"),
    ("한\n글", "한글"),
    ("かな\nカナ", "かなカナ"),
    ("English\ntext", "English text"),
    ("日本\ntext", "日本 text"),
    ("text\n日本", "text 日本"),
    ("日本 語", "日本 語"),
    ("`日本 語`", "日本 語"),
  ] {
    let runs = md_inline_runs(source, md_style(), [], [], [], StringBuilder(), [], promote_two_spaces=true)
    assert_eq(md_runs_text(runs), expected)
    let doc = @core.open_single(convert(@utf8.encode(source)).bdf)
    assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), expected)
  }
}

///|
test "soft break resolution preserves hard breaks explicit spaces and code" {
  for (source, expected) in [
    ("日本  \n語", "日本\n語"),
    ("日本\\\n語", "日本\n語"),
    ("日本 \n語", "日本  語"),
    ("`日本\n語`", "日本\n語"),
  ] {
    let runs = md_inline_runs(source, md_style(), [], [], [], StringBuilder(), [], promote_two_spaces=true)
    assert_eq(md_runs_text(runs), expected)
  }
}

///|
test "soft-break scalar boundaries and explicit hard-break node" {
  let runs : Array[MdRun] = []
  md_collect_inlines(
    [@mmtypes.Inline::Text("𠀀"), @mmtypes.Inline::SoftBreak, @mmtypes.Inline::Text("𰀀")],
    md_style(), "", runs, [], [], [], StringBuilder(), [],
  )
  assert_eq(md_runs_text(md_resolve_soft_breaks(runs)), "𠀀𰀀")
  let hard : Array[MdRun] = []
  md_collect_inlines(
    [@mmtypes.Inline::Text("日本"), @mmtypes.Inline::HardBreak, @mmtypes.Inline::Text("語")],
    md_style(), "", hard, [], [], [], StringBuilder(), [],
  )
  assert_eq(md_runs_text(md_resolve_soft_breaks(hard)), "日本\n語")
  assert_false(md_soft_break_cjk('😀'))
  assert_false(md_soft_break_cjk('é'))
  assert_false(md_soft_break_cjk('\u{40000}'))
  assert_true(md_soft_break_cjk('\u{3FFFF}'))
}

///|
test "paragraph reader retains existing explicit trailing space boundary" {
  for source in ["日本 \n語", "日本\t\n語"] {
    let doc = @core.open_single(convert(@utf8.encode(source)).bdf)
    assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "日本 語")
  }
}

///|
test "inline code source newline after explicit space keeps CJK separator" {
  let doc = @core.open_single(convert(@utf8.encode("`日本 \n語`")).bdf)
  assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "日本 語")
}

///|
test "inline code source newline after explicit space keeps Latin separator" {
  let doc = @core.open_single(convert(b"`abc \ndef`").bdf)
  assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "abc def")
}

///|
test "two-space and backslash hard breaks preserve line layout" {
  for source in ["A  \nB", "A   \nB", "A  \r\nB", "A\\\nB", "A\\\r\nB", "**A  \nB**", "[A](https://example.com)  \nB"] {
    let joined = md_join_paragraph_lines(source.split("\n").map(x => x.to_owned()).to_array())
    let runs = md_inline_runs(joined, md_style(), [], [], [], StringBuilder(), [], promote_two_spaces=true)
    assert_eq(md_runs_text(runs), "A\nB")
    let lines = md_wrap_chars(md_runs_to_chars(runs), 1000.0)
    assert_eq(lines.length(), 2)
    let doc = @core.open_single(convert(@utf8.encode(source)).bdf)
    assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "AB")
  }
}

///|
test "hard break syntax stays literal inside code spans and honors escapes" {
  for (source, expected) in [
    ("`A  \nB`", "A B"),
    ("`  \nB`", "B"),
    ("`A  \n`", "A"),
    ("A  \n`B`", "A B"),
    ("A\\\\\nB", "A\\ B"),
    ("A\\  \nB", "A\\\nB"),
  ] {
    let joined = md_join_paragraph_lines(source.split("\n").map(x => x.to_owned()).to_array())
    let runs = md_inline_runs(joined, md_style(), [], [], [], StringBuilder(), [], promote_two_spaces=true)
    assert_eq(md_runs_text(runs), expected)
  }
}

///|
test "single trailing space on CRLF retains previous CJK behavior" {
  let lines = ["日本 \r", "語"]
  let joined = md_join_paragraph_lines(lines)
  let runs = md_inline_runs(joined, md_style(), [], [], [], StringBuilder(), [], promote_two_spaces=true)
  assert_eq(md_runs_text(runs), "日本語")
}

///|
test "conservative inline scope has an explicit source boundary" {
  for
    source in [
      "*[x*](u  \nZ)", "~~[x](u  \nY~~)", "[A](u_name) B  \nC", "[A](u  \n title)",
      "[A](unfinished",
    ] {
    let lines = source.split("\n").map(x => x.to_owned()).to_array()
    assert_true(md_ambiguous_inline_paragraph(lines))
    assert_eq(
      md_join_paragraph_lines(lines),
      md_join_paragraph_lines(lines, source_protected=true),
    )
  }
  for
    source in [
      "日本  \n語", "*A  \n*B", "[A  \nB](url)", "[A  \r\nB](url)", "A  \nB [L](outer(inner))",
      "- [x] A  \nB",
    ] {
    assert_false(
      md_ambiguous_inline_paragraph(
        source.split("\n").map(x => x.to_owned()).to_array(),
      ),
    )
  }
}

///|
test "nested destination guard stays linear for bounded large sources" {
  let out = StringBuilder()
  out.write_string("[A](")
  for _ in 0..<30000 { out.write_string("x](") }
  for _ in 0..<30001 { out.write_string(")") }
  let source = out.to_string()
  assert_false(md_promotes_paragraph([source], false))
  assert_false(md_ambiguous_inline_paragraph([source]))
  let lines = [source + " B  ", "C"]
  assert_true(md_promotes_paragraph(lines, false))
  assert_true(md_join_paragraph_lines(lines).has_suffix("B  \nC"))
  assert_true(md_ambiguous_inline_paragraph([source + " [L](unterminated"]))
}
