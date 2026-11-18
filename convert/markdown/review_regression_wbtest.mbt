///|
test "review task marker boundary" {
  let doc = @core.open_single(convert(b"- [x]  \n  B").bdf)
  inspect(markdown_text_of_view(doc, doc.manifest.views[0]), content="B")
}

///|
test "HTML and angle-containing paragraphs keep exact legacy join" {
  for
    (lines, expected) in [
      (["A <wbr  ", "class=\"x\">B"], "A <wbr class=\"x\">B"),
      (["A <wbr  \r", "class=\"x\">B"], "A <wbr\nclass=\"x\">B"),
      (
        ["A <wbr title=\">\"  ", "class=\"x\">B"],
        "A <wbr title=\">\" class=\"x\">B",
      ),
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
  assert_eq(
    markdown_text_of_view(doc, doc.manifest.views[0]),
    "Use <tag B < C > D",
  )
}

///|
test "task marker explicit backslash remains distinct from padding" {
  let doc = @core.open_single(convert(b"- [x]\\\n  B").bdf)
  assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "• [x]B")
}

///|
test "preprocessed math and SVG paragraphs retain legacy source boundaries" {
  for marker in ["\uE0000\uE001", "\uE0020\uE003"] {
    assert_eq(md_join_paragraph_lines(["A  ", "B " + marker]), "A B " + marker)
    assert_eq(
      md_join_paragraph_lines(["A  \r", "B " + marker]),
      "A\nB " + marker,
    )
  }
  for
    (source, expected) in [
      ("A  \nB $x<y$", "A B x<y"),
      ("A  \nB $`x`$", "A B x"),
    ] {
    let doc = @core.open_single(convert(@utf8.encode(source)).bdf)
    assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), expected)
  }
}

///|
fn review_paragraph_texts(blocks : Array[MdBlock]) -> Array[String] {
  let texts : Array[String] = []
  for block in blocks {
    match block {
      MdParagraph(runs) | MdListItem(_, _, runs) =>
        if md_runs_text(runs) != "" {
          texts.push(md_runs_text(runs))
        }
      MdQuote(children) =>
        for text in review_paragraph_texts(children) {
          texts.push(text)
        }
      _ => ()
    }
  }
  texts
}

///|
test "source protection survives footnote rewriting and recursive block slicing" {
  for
    source in [
      "A  \nB[^a<b]\n\n[^a<b]: note", "> A  \n> B[^a<b]\n\n[^a<b]: note", "- A  \n  B[^a<b]\n\n[^a<b]: note",
      "> - A  \n>   B[^a<b]\n\n[^a<b]: note", "- > A  \n  > B[^a<b]\n\n[^a<b]: note",
      "[^a<b]: note\n\nA  \nB[^a<b]", "[^unused]: <removed>\n\n[^a<b]: note\n\nA  \r\nB[^a<b]",
    ] {
    let texts = review_paragraph_texts(md_parse(source).blocks)
    assert_eq(texts[0], "A B 1")
  }
}

///|
test "protected footnotes do not affect other paragraphs or removed definitions" {
  for
    source in [
      "A  \nB[^a<b]\n\nC  \nD\n\n[^a<b]: note", "> A  \n> B[^a<b]\n>\n>\n> C  \n> D\n\n[^a<b]: note",
      "- A  \n  B[^a<b]\n\n\n  C  \n  D\n\n[^a<b]: note",
    ] {
    let texts = review_paragraph_texts(md_parse(source).blocks)
    assert_eq(texts[0], "A B 1")
    assert_eq(texts[1], if source.has_prefix(">") { "C D" } else { "C\nD" })
  }
  let texts = review_paragraph_texts(
    md_parse("[^unused]: <removed>\n\nC  \nD").blocks,
  )
  assert_eq(texts[0], "C\nD")
}

///|
test "tab padded task markers retain task semantics but explicit slash does not" {
  for
    source in [
      "- [x]\t  \n  B", "- [ ]\t  \n  B", "1. [X]\t  \n   B", "1. [ ]\t  \n   B",
      "- [X]\t  \r\n  B",
    ] {
    let doc = @core.open_single(convert(@utf8.encode(source)).bdf)
    assert_eq(markdown_text_of_view(doc, doc.manifest.views[0]), "B")
  }
}

///|
test "footnote source metadata length remains aligned through skipped definitions" {
  let source = [
    "[^removed]: <body>", "", "A", "B[^a<b]", "", "[^a<b]: note", "    continuation",
    "", "C",
  ]
  let (lines, flags, _) = md_footnote_prepare(source, source.map(md_source_line_protected))
  assert_eq(lines.length(), flags.length())
  for index, line in lines {
    assert_eq(flags[index], line.contains("#fn-"))
  }
}

///|
test "removed SVG sprite carries source protection only to its output line" {
  for sprite in [
    "<svg style=\"display:none\"><defs></defs></svg>",
    "<svg style=\"display:none\">\n<defs></defs>\n</svg>",
  ] {
    let texts = review_paragraph_texts(md_parse("A  \nB " + sprite + "\n\nC  \nD").blocks)
    assert_eq(texts[0], "A B")
    assert_eq(texts[1], "C\nD")
  }
}

///|
test "task fallback does not borrow heading source padding for later paragraph" {
  let doc = md_parse("- [x]  \n  ===\n\n  [x]\\\n  B")
  match doc.blocks[0] {
    MdListItem(_, marker, runs) => {
      assert_eq(marker, "• ")
      assert_eq(md_runs_text(runs), "[x]\nB")
    }
    _ => fail("expected list item")
  }
  // An empty list item has no selected paragraph and must not index its blocks.
  ignore(md_parse("- "))
}

///|
test "formatted task-like literal retains baseline runs" {
  let texts = review_paragraph_texts(md_parse("- **[x]** B").blocks)
  assert_eq(texts[0], "[x] B")
}

///|
test "new hardbreak does not change legacy marker suppression for formatted literal" {
  for source in ["- **[x]**  \n  B", "1. **[x]**  \n   B"] {
    let doc = md_parse(source)
    match doc.blocks[0] {
      MdListItem(_, marker, runs) => {
        assert_eq(marker, "")
        assert_eq(md_runs_text(runs), "[x]\nB")
      }
      _ => fail("expected list item")
    }
  }
  let doc = md_parse("- **[x]**  \n  B ![alt](x.png)")
  assert_eq(doc.images.length(), 1)
}

///|
test "legacy same-run task trimming survives new newline including paragraph after heading" {
  for source in ["- **[x]  \n  B**", "- title\n  ===\n\n  [x]  \n  B"] {
    match md_parse(source).blocks[0] {
      MdListItem(_, marker, runs) => {
        assert_eq(marker, "")
        assert_eq(md_runs_text(runs), "B")
      }
      _ => fail("expected list item")
    }
  }
}

///|
test "all legacy task runs retain trimming decisions with new hardbreaks" {
  for source in ["- [x] first **[x]  \n  second**", "- [x]  \n  first **[x] second**"] {
    let texts = review_paragraph_texts(md_parse(source).blocks)
    assert_eq(texts[0], "first second")
  }
}
