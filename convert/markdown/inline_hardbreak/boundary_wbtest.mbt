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
  assert_eq(p.text, "A [label  \r\nmore](url \"t\nitle\") tail  \nlast")
  assert_eq(p.promoted_ends.length(), 2)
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
  assert_eq(valid.text, "[L](outer(inner)  title) [M](url  title)")
}
