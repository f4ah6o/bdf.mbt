///|
test "wrapped lines preserve spaces and indicate explicit breaks" {
  let advance = (_ : Char, _ : Bool) => 1.0
  let lines = wrap_text("abc def\r\nx\n", 4.0, advance~)
  assert_eq(lines.length(), 4)
  assert_eq(lines[0].text, "abc ")
  assert_eq(lines[0].width, 3.0)
  assert_eq(lines[1].text, "def")
  assert_true(lines[1].wrapped)
  assert_true(lines[2].explicit)
  assert_eq(lines[3].text, "")
  assert_true(lines[3].explicit)
}

///|
test "Japanese punctuation stays with the preceding character" {
  let advance = (_ : Char, _ : Bool) => 1.0
  let lines = wrap_text("日本語、", 2.0, advance~)
  assert_eq(lines.length(), 2)
  assert_eq(lines[0].text, "日本")
  assert_eq(lines[1].text, "語、")
  assert_true(lines[1].cjk_wrap)
}

///|
test "measured rich wrapping joins only a forced split without source whitespace" {
  let make = (text : String, width : Double, join : Bool) => {
    let items = rich_wrap_items(
      [{ text, size: 10.0, vertical: "" }],
      (_, _, _) => 1.0,
    )
    rich_wrap_lines(items, width, 10.0, None, join_forced_breaks=join)
  }
  assert_true(make("abcdef", 3.0, true)[1].cjk_wrap)
  assert_false(make("abcdef", 3.0, false)[1].cjk_wrap)
  assert_false(make("abc def", 3.0, true)[1].cjk_wrap)
  assert_false(make("abc\tdef", 3.0, true)[1].cjk_wrap)
  assert_false(make("abc\u{a0}def", 3.0, true)[1].cjk_wrap)
  assert_false(make("ab-cde", 3.0, true)[1].cjk_wrap)
  let authored = make("abc\ndef", 3.0, true)
  assert_true(authored[1].explicit)
  assert_false(authored[1].cjk_wrap)
  assert_true(make("日本語", 2.0, true)[1].cjk_wrap)
}
