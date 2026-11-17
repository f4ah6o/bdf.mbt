///|
test "named references longest match text and attribute context" {
  assert_eq(html_named_entities.length(), 2231)
  assert_eq(html_entity("&copy; &NotEqualTilde; &Afr;"), "© ≂̸ 𝔄")
  assert_eq(
    html_entity("&copy &copy=1 &copyx &notin &notin;"),
    "© ©=1 ©x ¬in ∉",
  )
  assert_eq(
    html_entity("&copy &copy=1 &copyx &notin &notin;", attribute=true),
    "© &copy=1 &copyx &notin ∉",
  )
  assert_eq(
    html_entity("&copy! &copy;=1 &notin;", attribute=true),
    "©! ©=1 ∉",
  )
  assert_eq(html_entity("&amp;copy; &AMP;#65;"), "&copy; &#65;")
  assert_eq(
    html_entity("&unknown; &Copy; &NotEqualTilde &; &"),
    "&unknown; &Copy; &NotEqualTilde &; &",
  )
  assert_eq(html_entity("&" + "a".repeat(10000)), "&" + "a".repeat(10000))
  assert_eq(html_entity("&CounterClockwiseContourIntegral;"), "∳")
}

///|
test "all fixed named references roundtrip including legacy attribute boundaries" {
  for name, expected in html_named_entities {
    assert_eq(html_entity("&" + name), expected)
    assert_eq(html_entity("&" + name, attribute=true), expected)
    if !name.has_suffix(";") {
      assert_eq(
        html_entity("&" + name + "=x", attribute=true),
        "&" + name + "=x",
      )
      assert_eq(html_entity("&" + name + "0", attribute=true), "&" + name + "0")
    }
  }
}

///|
test "named NBSP aliases preserve nonbreaking scalar consistently" {
  assert_eq(
    html_entity("&nbsp;&nbsp&NonBreakingSpace;&#160;&#xA0;"),
    "\u{A0}".repeat(5),
  )
  assert_eq(html_run_clean("a&nbsp;b", false), "a\u{A0}b")
}

///|
test "named references keep alt case context and adjacent text separate" {
  let (title, blocks, _) = html_blocks(
    "<title>&NotEqualTilde;</title><p>before<img ALT='UPPER &NotEqualTilde; &copyx &amp;copy;'>after &copyx</p>",
    "",
    [],
  )
  assert_eq(title, "≂̸")
  let texts = blocks.map(fn(block) {
    match block {
      @reader.Paragraph(runs, _) => @reader.runs_text(runs)
      _ => "unexpected"
    }
  })
  assert_eq(texts, ["beforeUPPER ≂̸ &copyx &copy;after ©x"])
  let (_, blocks2, _) = html_blocks("<img alt=&COPY;>", "", [])
  match blocks2[0] {
    @reader.Paragraph(runs, _) => assert_eq(@reader.runs_text(runs), "©")
    _ => fail("expected alt paragraph")
  }
}
