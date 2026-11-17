///|
// Fixed vectors independently calculated from ZXing's integer patterns and
// C20/K15 algorithm; see image/barcode/README.md for pinned source.
test "Code93 standard module vectors" {
  assert_eq(
    code39_test_bits(encode("code93", "CODE93", quiet=-1)),
    "1010111101101000101001011001100101001100100101000010101010000101000101101100110101010111101",
  )
  assert_eq(
    code39_test_bits(encode("code93", "123456789012345", quiet=-1)),
    "1010111101010010001010001001010000101001010001001001001001000101010100001000100101000010101000101001010010001010001001010000101001010001001001001000101001110101101010111101",
  )
  assert_eq(
    code39_test_bits(
      encode("code93", "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%", quiet=-1),
    ),
    "1010111101000101001010010001010001001010000101001010001001001001001000101010100001000100101000010101101010001101001001101000101100101001100100101100010101011010001011001001011000101001101001000110101010110001010011001010001101001011001000101101101101001101100101101011001101001101100101101100110101011011001011001101001101101001110101001011101110101001110100101110010101011011101011101101101011101011011101101001001010111101",
  )
}

///|
test "Code93 validates basic alphabet and bounded quiet zones" {
  assert_eq(kind("Code-93"), "code93")
  assert_true(kinds().contains("code93"))
  let plain = encode("code93", "A", quiet=-1)
  assert_eq(plain.width(), 46)
  assert_eq(encode("code93", "A").width(), 66)
  assert_eq(encode("code93", "A", quiet=2).width(), 50)
  assert_eq(encode("code93", "A", quiet=999).width(), 174)
  assert_eq(encode("code93", " ").text(), " ")
  for input in ["", "lower", "*", "a", "日本", "\n"] {
    let rejected = try {
      ignore(encode("code93", input))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
  let long = String::from_array(Array::make(MAX_TEXT, 'A'))
  assert_eq(encode("code93", long, quiet=-1).width(), (MAX_TEXT + 4) * 9 + 1)
  let rejected = try {
    ignore(encode("code93", long + "A"))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}

///|
test "Code93 paths objects and BARCODE mark round trip" {
  for quiet in [-1, 0, 3, 999] {
    let symbol = encode("code93", "HELLO-93", quiet~)
    let payload = symbol.mark(1.0F, 2.0F, 100.0F, 25.0F)
    let restored = parse_mark(payload).symbol()
    assert_eq(code39_test_bits(restored), code39_test_bits(symbol))
    assert_eq(restored.text(), symbol.text())
    assert_eq(symbol.object(100.0F, 25.0F).bbox(), (0.0F, 0.0F, 100.0F, 25.0F))
    let actual = restored.path(1.0F, 2.0F, 100.0F, 25.0F)
    let expected = symbol.path(1.0F, 2.0F, 100.0F, 25.0F)
    assert_eq(actual.verbs, expected.verbs)
    assert_eq(actual.coordinates, expected.coordinates)
  }
}
