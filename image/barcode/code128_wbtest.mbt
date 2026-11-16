///|
test "Code 128 module rows match pinned upstream" {
  assert_eq(
    code39_test_bits(encode("code128", "1234567890", quiet=-1)),
    "110100111001011001110010001011000111000101101100001010011011110110100111100101100011101011",
  )
  assert_eq(
    code39_test_bits(encode("code128", "AB12345", quiet=-1)),
    "11010010000101000110001000101100010011100110101110111101110110111010111011000100110001001100011101011",
  )
  assert_eq(
    code39_test_bits(encode("code128", "1234AB", quiet=-1)),
    "110100111001011001110010001011000101111011101010001100010001011000100100001101100011101011",
  )
  assert_eq(
    code39_test_bits(encode("code128", "A123456B", quiet=-1)),
    "1101001000010100011000101110111101011001110010001011000111000101101011110111010001011000101001111001100011101011",
  )
  assert_eq(
    code39_test_bits(encode("code128", "a\tb", quiet=-1)),
    "110100100001001011000011101011110100001101001011110111010010000110100111101001100011101011",
  )
  assert_eq(
    code39_test_bits(encode("code128", "\tA", quiet=-1)),
    "110100001001000011010010100011000101100010001100011101011",
  )
  assert_eq(
    code39_test_bits(encode("code128", "PJJ123C", quiet=-1)),
    "1101001000011101110110101101110001011011100010011100110110011100101100101110010001000110111010001101100011101011",
  )
  assert_eq(
    code39_test_bits(encode("gs1-128", "(01)04912345678904(10)AB", quiet=-1)),
    "1101001110011110101110110011011001001000110011110110110111011011101011101100010000101100110110111101001000110011001000100101111011101010001100010001011000110011001101100011101011",
  )
  assert_eq(
    code39_test_bits(encode("gs1-128", "(10)AB(21)1234", quiet=-1)),
    "1101001000011110101110100111001101001110110010100011000100010110001111010111010111011110110111001001011001110010001011000110100010001100011101011",
  )
  let raw = String::from_array([
    '1',
    '0',
    'A',
    'B',
    (29).unsafe_to_char(),
    '2',
    '1',
    '1',
    '2',
    '3',
    '4',
  ])
  assert_eq(
    code39_test_bits(encode("gs1-128", raw, quiet=-1)),
    code39_test_bits(encode("gs1-128", "(10)AB(21)1234", quiet=-1)),
  )
  let symbol = encode("EAN-128", "(10)AB(21)1234")
  assert_eq(symbol.text(), "(10)AB(21)1234")
  assert_eq(
    symbol.width(),
    encode("gs1-128", "(10)AB(21)1234", quiet=-1).width() + 20,
  )
  assert_eq(symbol.object(120.0F, 30.0F).bbox(), (0.0F, 0.0F, 120.0F, 30.0F))
}

///|
test "Code 128 validates data and quiet zones" {
  assert_eq(kind("GS1_128"), "gs1-128")
  assert_eq(kind("ean128"), "gs1-128")
  assert_eq(
    encode("code128", "AB", quiet=1).width(),
    encode("code128", "AB", quiet=-1).width() + 2,
  )
  assert_eq(
    encode("code128", "AB", quiet=100).width(),
    encode("code128", "AB", quiet=-1).width() + 128,
  )
  for
    (format, input) in [
      ("code128", ""),
      ("code128", "日本"),
      ("gs1-128", "(01"),
      ("gs1-128", "(01)(10)A"),
      ("gs1-128", "(A1)B"),
    ] {
    let rejected = try {
      ignore(encode(format, input))
      false
    } catch {
      _ => true
    }
    assert_true(rejected, msg=input)
  }
  let long = StringBuilder()
  for _ in 0..<MAX_TEXT {
    long.write_string("A")
  }
  let maximum = encode("code128", long.to_string(), quiet=-1)
  assert_eq(maximum.text().length(), MAX_TEXT)
  assert_eq(maximum.width(), 90147)
  let suffix = StringBuilder()
  for i in (maximum.width() - 24)..<maximum.width() {
    suffix.write_string(if maximum.at(i, 0) { "1" } else { "0" })
  }
  // The check character depends on all 8192 data characters.
  assert_eq(suffix.to_string(), "101101110001100011101011")
}
