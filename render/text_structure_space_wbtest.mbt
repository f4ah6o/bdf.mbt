///|
test "MARK fields follow Go strings.Fields whitespace" {
  let separators = [
    "\u{0009}", "\u{000A}", "\u{000B}", "\u{000C}", "\u{000D}", "\u{0020}", "\u{0085}",
    "\u{00A0}", "\u{1680}", "\u{2000}", "\u{2001}", "\u{2002}", "\u{2003}", "\u{2004}",
    "\u{2005}", "\u{2006}", "\u{2007}", "\u{2008}", "\u{2009}", "\u{200A}", "\u{2028}",
    "\u{2029}", "\u{202F}", "\u{205F}", "\u{3000}",
  ]
  for separator in separators {
    assert_eq(words("quote" + separator + "quote"), ["quote", "quote"])
  }
  let nonseparators = [
    "\u{0000}", "\u{0008}", "\u{000E}", "\u{001C}", "\u{001F}", "\u{0021}", "\u{007F}",
    "\u{0084}", "\u{0086}", "\u{009F}", "\u{00A1}", "\u{167F}", "\u{1681}", "\u{180E}",
    "\u{1FFF}", "\u{200B}", "\u{2027}", "\u{202A}", "\u{202E}", "\u{2030}", "\u{205E}",
    "\u{2060}", "\u{2FFF}", "\u{3001}", "\u{FEFF}",
  ]
  for separator in nonseparators {
    let payload = "quote" + separator + "quote"
    assert_eq(words(payload), [payload])
  }
  assert_eq(words("quote\u{FEFF}"), ["quote\u{FEFF}"])
}
