///|
test "newline is whitespace before an emphasis closer" {
  for newline in ["\n", "\r", "\r\n"] {
    for marker in ["*", "_"] {
      let nodes = parse_inlines(marker + "A  " + newline + marker + "B")
      assert_eq(nodes.length(), 3)
      assert_true(nodes[0] is @types.Inline::Text(_))
      assert_true(nodes[1] is @types.Inline::SoftBreak)
      assert_true(nodes[2] is @types.Inline::Text(_))
    }
  }
}

///|
test "emphasis crosses newline without consuming the following literal delimiter" {
  for newline in ["\n", "\r", "\r\n"] {
    let nodes = parse_inlines("*A  " + newline + "*B*")
    assert_eq(nodes.length(), 1)
    match nodes[0] {
      @types.Inline::Emphasis(children) => {
        assert_eq(children.length(), 3)
        match children[2] {
          @types.Inline::Text(text) => assert_eq(text, "*B")
          _ => fail("expected literal delimiter")
        }
      }
      _ => fail("expected outer emphasis")
    }
  }
}

///|
test "ordinary CR opener retains pinned parser behavior" {
  let nodes = parse_inlines("*\rA*")
  assert_eq(nodes.length(), 1)
  assert_true(nodes[0] is @types.Inline::Emphasis(_))
}

///|
test "ordinary newline closer retains pinned parser behavior in mixed input" {
  let nodes = parse_inlines("*A\n*B\nC  \nD")
  assert_true(nodes[0] is @types.Inline::Emphasis(_))
}

///|
test "metadata spans are classified before delimiter matching" {
  let text = "A [label  \r\nmore](url \"t  \r\nitle\") tail  \nlast"
  let p = InlineParser::new(text, @types.MarkdownOptions::gfm(), [])
  assert_eq(p.text, text)
  assert_eq(p.promoted_ends.length(), 3)
  let title_at = p.text.find("itle").unwrap()
  assert_false(p.after_promoted_boundary(title_at))
}

///|
test "metadata classification preserves escaped brackets code and incomplete destinations" {
  for
    text in [
      "\\[L](url  \n title)", "`[L](url  \n title)`", "[L](url  \n title",
    ] {
    let p = InlineParser::new(text, @types.MarkdownOptions::gfm(), [])
    assert_eq(p.text, text)
  }
  let valid = InlineParser::new(
    "[L](outer(inner)  \n title) [M](url  \n title)",
    @types.MarkdownOptions::gfm(),
    [],
  )
  assert_eq(valid.metadata.length(), 2)
}

///|
test "metadata ownership commits only with successful constructs" {
  for newline in ["\n", "\r\n"] {
    for (open, close) in [("*", "*"), ("**", "**"), ("_", "_"), ("~~", "~~")] {
      let source = open + "[x" + close + "](u  " + newline + "Z)"
      let p = InlineParser::new(source, @types.MarkdownOptions::gfm(), [])
      let boundary = source.find("Z").unwrap()
      assert_eq(p.metadata.length(), 1)
      assert_false(p.after_promoted_boundary(boundary))
      let _ = p.parse()
      assert_eq(p.text, source)
      assert_true(p.after_promoted_boundary(boundary))
      assert_eq(p.metadata.length(), 0)
    }
    let source = "*[L](u  " + newline + "Z)"
    let p = InlineParser::new(source, @types.MarkdownOptions::gfm(), [])
    let original = p.metadata.to_array()
    assert_true(p.try_emphasis('*') is None)
    assert_eq(p.pos, 0)
    assert_eq(p.metadata.to_array(), original)
    let _ = p.parse()
    assert_eq(p.text, source)
  }
}

///|
test "recursive ownership keeps only an opener in the selected slice" {
  let source = "*A [L](url \"title  \r\n*more\") Z*"
  let p = InlineParser::new(source, @types.MarkdownOptions::gfm(), [])
  let boundary = source.find("*more").unwrap()
  let label = source.find("[L]").unwrap()
  assert_eq(p.metadata.get(boundary), Some(label))
  let nodes = p.parse_child(1, boundary)
  // The destination is truncated by the enclosing delimiter. It still shares
  // the source opener in this slice, so this is a legacy soft newline.
  match nodes[nodes.length() - 2] {
    @types.Inline::Text(text) => assert_false(text.has_suffix("  "))
    _ => fail("expected metadata text")
  }
  assert_true(nodes[nodes.length() - 1] is @types.Inline::SoftBreak)
  // A separate speculative child must not mutate its parent's ownership.
  assert_eq(p.metadata.get(boundary), Some(label))
}
