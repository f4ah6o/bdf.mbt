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
  let (lines, flags, _) = md_footnote_prepare(
    source,
    source.map(md_source_line_protected),
  )
  assert_eq(lines.length(), flags.length())
  for index, line in lines {
    assert_eq(flags[index], line.contains("#fn-"))
  }
}

///|
test "removed SVG sprite carries source protection only to its output line" {
  for
    sprite in [
      "<svg style=\"display:none\"><defs></defs></svg>", "<svg style=\"display:none\">\n<defs></defs>\n</svg>",
    ] {
    let texts = review_paragraph_texts(
      md_parse("A  \nB " + sprite + "\n\nC  \nD").blocks,
    )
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
  assert_eq(doc._images.length(), 1)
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
  for
    source in [
      "- [x] first **[x]  \n  second**", "- [x]  \n  first **[x] second**",
    ] {
    let texts = review_paragraph_texts(md_parse(source).blocks)
    assert_eq(texts[0], "first second")
  }
}

///|
fn review_task_run(text : String) -> MdRun {
  { text, style: md_style(), link: "", image: None, soft_break: false, }
}

///|
test "task offsets survive CRLF CJK run merging" {
  let doc = md_parse("- [x] **日本**  \r\n  **語** *[x] later*")
  assert_eq(review_paragraph_texts(doc.blocks)[0], "日本\n語 later")
}

///|
test "task scalar offsets survive arbitrary run splitting and separator changes" {
  for marker in ["[x]", "[X]", "[ ]"] {
    for sep in [" ", "\n", "\r", "\t"] {
      for padded in [false, true] {
        let old = [
          review_task_run(marker + " 日本語 "),
          review_task_run(marker + " 😀𠮷"),
        ]
        let text = marker + sep + "日本\n語 " + marker + sep + "😀𠮷"
        let current = text
          .to_array()
          .map(ch => {
            ..review_task_run(ch.to_string()),
            style: md_style(bold=true),
            link: "kept",
          })
        let result = md_trim_task_marker(current, old, padded)
        assert_eq(md_runs_text(result), "日本\n語 😀𠮷")
        for run in result {
          assert_eq(run.link, "kept")
          assert_true(run.style.bold)
        }
      }
    }
  }
}

///|
test "task trim duplicate and adjacent intervals are atomic" {
  let old = [
    review_task_run("[x] "),
    review_task_run("[ ] "),
    review_task_run("body"),
  ]
  let current = [review_task_run("[x]\n[ ]\nbody")]
  assert_eq(md_runs_text(md_trim_task_marker(current, old, true)), "body")
  let old = [review_task_run("[x] [x] body")]
  assert_eq(
    md_runs_text(
      md_trim_task_marker([review_task_run("[x]\n[x] body")], old, true),
    ),
    "[x] body",
  )
}

///|
test "task mapping mismatch falls back entirely to legacy including NBSP" {
  let old = [{ ..review_task_run("[x] old"), link: "old-style", }]
  for text in ["[x]\nnew", "[x]\u00A0old", "[x]\nold changed", "[\n]\nold"] {
    let result = md_trim_task_marker([review_task_run(text)], old, false)
    assert_eq(md_runs_text(result), "old")
    assert_eq(result[0].link, "old-style")
  }
  // First interval is valid, second marker has different internal whitespace.
  let old = [review_task_run("[x] A "), review_task_run("[ ] B")]
  let result = md_trim_task_marker(
    [review_task_run("[x]\nA [\t]\nB")],
    old,
    false,
  )
  assert_eq(md_runs_text(result), "A B")
}

///|
test "image anchors are matched by identity count and position" {
  let img : MdImage = { data: b"image", width: 1.0, height: 2.0, fill: false, }
  let pic = { ..review_task_run(""), image: Some(img), }
  let old = [review_task_run("[x] A"), pic, review_task_run("[x] B"), pic]
  let current = [review_task_run("[x]\nA"), pic, review_task_run("[x]\nB"), pic]
  let result = md_trim_task_marker(current, old, false)
  assert_eq(md_runs_text(result), "AB")
  assert_eq(result.length(), 4)
  assert_true(result[1].image is Some(_))
  assert_true(result[3].image is Some(_))
  for
    bad in [
      [pic, review_task_run("[x]\nA[x]\nB"), pic],
      [review_task_run("[x]\nA"), pic, review_task_run("[x]\nB")],
      [
        review_task_run("[x]\nA"),
        { ..pic, image: Some({ ..img, width: 3.0, }), },
        review_task_run("[x]\nB"),
        pic,
      ],
    ] {
    let result = md_trim_task_marker(bad, old, false)
    assert_eq(md_runs_text(result), "AB")
    assert_eq(result.length(), 4)
    assert_true(result[1].image is Some(_))
    assert_true(result[3].image is Some(_))
  }
}

///|
test "task offset deterministic partition fuzz" {
  for seed in 0..<64 {
    let marker = ["[x]", "[X]", "[ ]"][seed % 3]
    let sep = [" ", "\n", "\t", "\r"][seed % 4]
    let old = [
      review_task_run(marker + " 😀日本語 "),
      review_task_run(marker + " fin"),
    ]
    let chars = (marker + sep + "😀日本\n語 " + marker + sep + "fin").to_array()
    let current : Array[MdRun] = []
    let mut index = 0
    while index < chars.length() {
      let end = Int32::min(chars.length(), index + 1 + (index * 17 + seed) % 7)
      current.push({
        ..review_task_run(String::from_array(chars[index:end])),
        link: "partition",
      })
      index = end
    }
    let result = md_trim_task_marker(current, old, seed % 2 == 0)
    assert_eq(md_runs_text(result), "😀日本\n語 fin")
    for run in result {
      assert_eq(run.link, "partition")
    }
  }
}

///|
test "task offset independent old and new partition property" {
  let chars = "[x] 😀 A [ ] B [X] 終 [x] Z".to_array()
  for old_width in 1..<10 {
    for new_width in 1..<10 {
      let old : Array[MdRun] = []
      let current : Array[MdRun] = []
      for (width, output) in [(old_width, old), (new_width, current)] {
        let mut index = 0
        while index < chars.length() {
          let end = Int32::min(chars.length(), index + width)
          output.push(review_task_run(String::from_array(chars[index:end])))
          index = end
        }
      }
      assert_eq(
        md_runs_text(md_trim_task_marker(current, old, false)),
        md_runs_text(md_task_legacy_trim(old)),
      )
    }
  }
}

///|
test "changed emphasis grouping does not create a new task classification" {
  for
    (source, marker) in [
      ("- **[x] A  \n  **B", "• "),
      ("1. **[x] A  \n   **B", "1. "),
    ] {
    match md_parse(source).blocks[0] {
      MdListItem(_, actual_marker, runs) => {
        assert_eq(actual_marker, marker)
        assert_eq(md_runs_text(runs), "*[x] A\n*B")
      }
      _ => fail("expected list item")
    }
  }
}

///|
test "protected paragraph and legacy parse cannot promote bare CR" {
  let source = "A  \rB < C"
  assert_eq(review_paragraph_texts(md_parse(source).blocks)[0], "A   B < C")
  let runs = md_inline_runs(source, md_style(), [], [], [], StringBuilder(), [])
  assert_eq(md_runs_text(runs), "A   B < C")
}

///|
test "bare CR is legacy scoped while LF and CRLF paragraph promotion remains isolated" {
  for source in ["A  \rB\n\nC  \nD", "A  \rB\n\nC  \r\nD"] {
    let texts = review_paragraph_texts(md_parse(source).blocks)
    assert_eq(texts[0], "A   B")
    assert_eq(texts[1], "C\nD")
  }
  // Even a later LF in the same mixed-newline paragraph keeps legacy behavior.
  let texts = review_paragraph_texts(md_parse("A  \rB  \nC").blocks)
  assert_eq(texts[0], "A   B C")
}

///|
test "split unchecked marker reaches legacy classification before new prefix check" {
  for
    (source, marker) in [
      ("- [  \n  ] item", ""),
      ("1. [  \n   ] item", ""),
      ("- [  \r\n  ] item", ""),
    ] {
    match md_parse(source).blocks[0] {
      MdListItem(_, actual_marker, runs) => {
        assert_eq(actual_marker, marker)
        assert_eq(md_runs_text(runs), "item")
      }
      _ => fail("expected list item")
    }
  }
}

///|
test "authorized hardbreak respects emphasis delimiter whitespace" {
  for newline in ["\n", "\r\n"] {
    let plain = md_parse("*A  " + newline + "*B")
    assert_eq(review_paragraph_texts(plain.blocks)[0], "*A\n*B")
    match plain.blocks[0] {
      MdParagraph(runs) =>
        for run in runs {
          assert_false(run.style.italic)
        }
      _ => fail("expected paragraph")
    }
    let emphasized = md_parse("*A  " + newline + "*B*")
    assert_eq(review_paragraph_texts(emphasized.blocks)[0], "A\n*B")
    match emphasized.blocks[0] {
      MdParagraph(runs) =>
        for run in runs {
          assert_true(run.style.italic)
        }
      _ => fail("expected paragraph")
    }
  }
}

///|
test "softbreak-only paragraphs keep the original inline parser" {
  for source in ["*A\n*B", "_A\n_B", "**A\n**B", "*A\r\n*B"] {
    let lines = source.split("\n").map(line => line.to_owned()).to_array()
    assert_false(md_has_two_space_boundary(lines))
    let legacy = md_inline_runs(
      md_join_paragraph_lines(lines, source_protected=true),
      md_style(),
      [],
      [],
      [],
      StringBuilder(),
      [],
    )
    match md_parse(source).blocks[0] {
      MdParagraph(runs) => {
        assert_eq(runs.length(), legacy.length())
        for index, run in runs {
          assert_eq(run.text, legacy[index].text)
          assert_eq(run.style.italic, legacy[index].style.italic)
          assert_eq(run.style.bold, legacy[index].style.bold)
        }
      }
      _ => fail("expected paragraph")
    }
  }
}

///|
test "mixed ordinary and promoted boundaries preserve unrelated emphasis" {
  let parsed = md_parse("*A\n*B\nC  \nD")
  match parsed.blocks[0] {
    MdParagraph(runs) => {
      assert_eq(md_runs_text(runs), "A B C\nD")
      assert_true(runs[0].style.italic)
    }
    _ => fail("expected paragraph")
  }
}

///|
test "link title boundary does not change unrelated emphasis" {
  for newline in ["\n", "\r\n"] {
    let parsed = md_parse(
      "*A" + newline + "*B [L](https://example.com  " + newline + "\"title\")",
    )
    match parsed.blocks[0] {
      MdParagraph(runs) => {
        assert_eq(md_runs_text(runs), "A B L")
        assert_true(runs[0].style.italic)
      }
      _ => fail("expected paragraph")
    }
  }
}

///|
test "ordinary newline image-like source remains literal without effects" {
  let parsed = md_parse("- [x] *A ![alt\n  *](x.png)\n  C  \n  D")
  assert_eq(parsed.warnings.length(), 0)
  assert_eq(parsed._images.length(), 0)
  match parsed.blocks[0] {
    MdListItem(_, _, runs) =>
      assert_eq(md_runs_text(runs), "A ![alt ](x.png) C D")
    _ => fail("expected item")
  }
}

///|
test "staged task retains other paragraphs and nested item effects exactly once" {
  let parsed = md_parse(
    "- [x] *A ![alt\n  *](x.png)\n  C  \n  D\n\n  ![kept](x.png)\n\n  - ![nested](y.png)\n\n![after](x.png)",
  )
  assert_eq(parsed._images.length(), 3)
  assert_eq(parsed._images[0].0, "kept")
  assert_eq(parsed._images[1].0, "nested")
  assert_eq(parsed._images[2].0, "after")
  assert_eq(parsed.warnings.length(), 2)
  assert_true(parsed.warnings[0].contains("x.png"))
  assert_true(parsed.warnings[1].contains("y.png"))
}

///|
test "discarded parser effects are isolated and only selected effects are accepted" {
  let parser : MdParser = {
    formulas: [],
    images: [],
    warnings: [],
    title: "",
    svgs: [],
    sprite: StringBuilder(),
  }
  let discarded = parser.stage()
  ignore(discarded.paragraph("![discarded](x.png)"))
  assert_eq(discarded.images.length(), 1)
  assert_eq(discarded.warnings.length(), 1)
  let selected = parser.stage()
  ignore(selected.paragraph("kept text"))
  parser.accept_effects(selected)
  assert_eq(parser.images.length(), 0)
  assert_eq(parser.warnings.length(), 0)
}

///|
test "destination and title boundaries keep legacy metadata" {
  for
    source in [
      "![alt](x.png  \n\"two  \nwords\")", "[link](path  \n\"two  \nwords\")", "![alt](x.png  \r\n\"title\")",
    ] {
    let lines = source.split("\n").map(x => x.to_owned()).to_array()
    let old_images = []
    let new_images = []
    let old = md_inline_runs(
      md_join_paragraph_lines(lines, source_protected=true),
      md_style(),
      [],
      old_images,
      [],
      StringBuilder(),
      [],
    )
    let current = md_inline_runs(
      md_join_paragraph_lines(lines),
      md_style(),
      [],
      new_images,
      [],
      StringBuilder(),
      [],
      promote_two_spaces=true,
    )
    assert_eq(md_runs_text(old), md_runs_text(current))
    assert_eq(old_images, new_images)
  }
}

///|
test "protected task keeps original image run finalization" {
  let parsed = md_parse(
    "- [x] A <svg width=\"10\" height=\"10\"><rect width=\"10\" height=\"10\"/></svg> B",
  )
  match parsed.blocks[0] {
    MdListItem(_, _, runs) => {
      assert_false(runs.any(run => run.image is Some(_)))
      assert_eq(md_runs_text(runs), "A  B")
    }
    _ => fail("expected task")
  }
}

///|
test "metadata-only task boundaries retain legacy image omission" {
  let gif = "data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7"
  for
    source in [
      "- [x] A ![L](" + gif + "  \n  \"title\") B",
      "- [x] A ![L](" + gif + " \"ti  \r\n  tle\") B",
    ] {
    match md_parse(source).blocks[0] {
      MdListItem(_, _, runs) => assert_false(runs.any(r => r.image is Some(_)))
      _ => fail("expected task")
    }
  }
}

///|
test "metadata boundary is restored before enclosing emphasis matching" {
  for suffix in ["", "\r\nC  \r\nD"] {
    let source = "*A [L](https://example.com \"title  \r\n*more\") Z*" + suffix
    match md_parse(source).blocks[0] {
      MdParagraph(runs) =>
        assert_eq(
          md_runs_text(runs),
          "A [L](https://example.com \"title more\") Z*" +
          (if suffix == "" { "" } else { " C D" }),
        )
      _ => fail("expected paragraph")
    }
  }
}

///|
test "task promotion counts only boundaries reaching selected text runs" {
  let gif = "data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7"
  // A decoded image does not render its alternative text.
  let hidden_alt = md_parse("- [x] A ![alt  \n  next](" + gif + ") B")
  match hidden_alt.blocks[0] {
    MdListItem(_, _, runs) => assert_false(runs.any(r => r.image is Some(_)))
    _ => fail("expected task")
  }
  // Paragraph-wide fallback also preserves a text boundary elsewhere.
  let real = md_parse("- [x] A ![L](" + gif + "  \n  \"title\") B  \n  C")
  match real.blocks[0] {
    MdListItem(_, _, runs) => {
      assert_false(runs.any(r => r.image is Some(_)))
      assert_true(md_runs_text(runs).contains("B C"))
    }
    _ => fail("expected task")
  }
}

///|
test "HTML first paragraph owns list task finalization" {
  let blocks = md_parse("- <div>A</div>\n\n  [x] B").blocks
  match blocks[0] {
    MdListItem(_, marker, runs) => {
      assert_eq(marker, "• ")
      assert_eq(md_runs_text(runs), "A")
    }
    _ => fail("expected list")
  }
  assert_eq(review_paragraph_texts(blocks), ["A", "[x] B"])
}

///|
test "ambiguous consumed label uses legacy paragraph fallback" {
  for newline in ["\n", "\r\n"] {
    let blocks = md_parse("*[x*](u  " + newline + "Z)").blocks
    assert_eq(review_paragraph_texts(blocks), ["[x](u Z)"])
  }
}

///|
test "only selected first HTML paragraph uses legacy task finalizer" {
  for
    (source, marker, expected) in [
      ("- <div>[x] A</div>\n\n  [x] B", "", ["A", "[x] B"]),
      (
        "- <div>A</div><div>[x] B</div>\n\n  [x] C",
        "• ",
        ["A", "[x] B", "[x] C"],
      ),
      ("- # Heading\n\n  <div>A</div>\n\n  [x] B", "• ", ["A", "[x] B"]),
    ] {
    let blocks = md_parse(source).blocks
    match blocks[0] {
      MdListItem(_, actual, _) => assert_eq(actual, marker)
      _ => fail("expected list")
    }
    assert_eq(review_paragraph_texts(blocks), expected)
  }
}

///|
test "flattened nested paragraph owns outer list task identity" {
  let blocks = md_parse("- - A\n\n    B\n\n  [x] C").blocks
  match blocks[0] {
    MdListItem(_, marker, runs) => {
      assert_eq(marker, "• ")
      assert_eq(md_runs_text(runs), "B")
    }
    _ => fail("expected outer list")
  }
  assert_eq(review_paragraph_texts(blocks), ["B", "A", "[x] C"])
}

///|
test "ambiguous alternate link and image openers retain legacy effects" {
  for
    (source, expected) in [
      ("*[* *[L](u  \r\n*z)*", "[ [L](u z)*"),
      ("*[* *![x](x.png \"t  \r\n*z\")*", "[ ![x](x.png \"t z\")*"),
    ] {
    let parsed = md_parse(source)
    assert_eq(review_paragraph_texts(parsed.blocks), [expected])
    assert_eq(parsed.warnings.length(), 0)
  }
}

///|
test "ambiguous truncated metadata is explicitly outside promotion scope" {
  for newline in ["\n", "\r\n"] {
    assert_eq(
      review_paragraph_texts(md_parse("~~[x](u  " + newline + "Y~~)").blocks),
      ["[x](u Y)"],
    )
  }
}

///|
test "flattened paragraphs retain legacy source and image finalization" {
  let gif = "data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7"
  for newline in ["\n", "\r\n"] {
    for suffix in ["", " ![L](" + gif + ")"] {
      let source = ["- - A", "", "    [x]  ", "    B" + suffix].join(newline)
      match md_parse(source).blocks[0] {
        MdListItem(_, marker, runs) => {
          assert_eq(marker, "")
          assert_eq(md_runs_text(runs).trim().to_owned(), "B")
          assert_false(runs.any(r => r.image is Some(_)))
        }
        _ => fail("expected outer list")
      }
    }
  }
}

///|
test "footnote rewriting preserves removed ambiguity markers" {
  for marker in ["_", "*", "~"] {
    let (lines, guards, _) = md_footnote_prepare(
      ["A  ", "B [L](url) [^" + marker + "]", "", "[^" + marker + "]: note"],
      [false, false, false, false],
    )
    assert_true(guards[1])
    assert_false(
      md_promotes_paragraph(lines[:2].to_array(), guards[0] || guards[1]),
    )
  }
}

///|
test "CRLF padded odd backslash keeps legacy hardbreak" {
  assert_eq(md_join_paragraph_lines(["A\\  \r", "B"]), "A\\\nB")
  assert_eq(md_join_paragraph_lines(["A\\\\\\  \r", "B"]), "A\\\\\\\nB")
  assert_eq(md_join_paragraph_lines(["A\\\\  \r", "B"]), "A\\\\  \r\nB")
  assert_eq(md_join_paragraph_lines(["A\\  \r", "B  \r", "C"]), "A\\\nB  \r\nC")
}

///|
fn md_trim_task_marker(
  runs : Array[MdRun],
  legacy : Array[MdRun],
  padded : Bool,
) -> Array[MdRun] {
  md_map_task_marker(runs, legacy, padded).unwrap_or_else(() => {
    md_task_legacy_trim(legacy)
  })
}

///|
/// Conservative all-or-nothing fallback: preserve legacy text and styling when
/// source transformations changed more than separator whitespace or image anchors.
fn md_task_legacy_trim(runs : Array[MdRun]) -> Array[MdRun] {
  let out : Array[MdRun] = []
  for run in runs {
    let text = if md_task_old_prefix(run.text) {
      run.text[4:].to_owned()
    } else {
      run.text
    }
    if text != "" || run.image is Some(_) {
      out.push({ ..run, text, })
    }
  }
  out
}
