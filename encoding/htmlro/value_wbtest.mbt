///|
test "Value strings equality triggers and generated characters" {
  assert_false(Value::new(b"plain", Text).needs_decoding())
  let unknown = Value::new(b"&bogus;", Text)
  assert_true(unknown.needs_decoding())
  assert_true(unknown.equal("&bogus;"))
  assert_false(unknown.equal("&bogus;x"))
  assert_eq(Value::new(b"\xef\xbb\xbf&amp;", Text).to_string(), "\u{FEFF}&")
  let invalid = Value::new(b"\xff&amp;\xfe", Text)
  assert_eq(invalid.decode(), b"\xff&\xfe")
  assert_eq(invalid.to_string(), "�&�")
  assert_false(invalid.equal("�&�"))
  assert_eq(
    Value::new(b"&#13;\n&#0;&amp;lt;", Attribute).to_string(),
    "\r\n�&lt;",
  )
  assert_eq(Value::new(b"\r\n\x00&amp;", Literal).decode(), b"\r\n\x00&amp;")
  assert_false(Value::new(b"\r\n\x00&amp;", Literal).needs_decoding())
  assert_eq(
    Value::new(b"&copy=1\r\n\x00", Attribute).to_string(),
    "&copy=1\n�",
  )
}

///|
test "reference-only strings preserve source lines NUL and BOM" {
  let input = "\u{FEFF}a\r\nb\rc\u{0}&copy=1&#13;"
  assert_eq(unescape_string(input), "\u{FEFF}a\r\nb\rc\u{0}©=1\r")
  assert_eq(
    unescape_string(input, attribute=true),
    "\u{FEFF}a\r\nb\rc\u{0}&copy=1\r",
  )
  assert_eq(unescape_string("\r\n\u{0}"), "\r\n\u{0}")
  assert_eq(unescape_string("&#38;#65; &amp;lt;"), "&#65; &lt;")
}

///|
test "value decoding handles huge numeric and bounded unknown names" {
  let numeric = "&#" + "9".repeat(10000) + ";tail"
  assert_eq(Value::new(@utf8.encode(numeric), Text).to_string(), "�tail")
  let unknown = "&" + "a".repeat(10000)
  assert_eq(Value::new(@utf8.encode(unknown), Attribute).to_string(), unknown)
  assert_eq(
    Value::new(b"&#128;&#x81;&#xD800;&#x110000;", Text).to_string(),
    "€\u{81}��",
  )
}
