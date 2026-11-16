///|
test "NW-7 module rows match the pinned upstream encoder" {
  let basic = encode("nw7", "123", quiet=-1)
  assert_eq(basic.text(), "A123A")
  assert_eq(basic.width(), 63)
  assert_eq(
    code39_test_bits(basic),
    "101110001000101010111000101010001011101110001010101011100010001",
  )
  let guards = encode("Co_da-bar", "b12d")
  assert_eq(guards.text(), "B12D")
  assert_eq(guards.width(), 71)
  assert_eq(
    code39_test_bits(guards),
    "00000000001000100010111010101110001010100010111010100011100010000000000",
  )
  let punctuation = encode("NW-7", "-.$/+:", quiet=-1)
  assert_eq(
    code39_test_bits(punctuation),
    "10111000100010101000111010111011101110101011100010101110111010111010111011101110111010111011101011100010001",
  )
  let obj = basic.object(126.0F, 20.0F)
  assert_eq(obj.bbox(), (0.0F, 0.0F, 126.0F, 20.0F))
}

///|
test "NW-7 guards and quiet zones are validated" {
  assert_eq(kind("codabar"), "nw7")
  assert_eq(encode("nw7", "123").width(), 83)
  assert_eq(encode("nw7", "123", quiet=1).width(), 65)
  assert_eq(encode("nw7", "123", quiet=100).width(), 191)
  assert_eq(encode("nw7", " b12d ").text(), "B12D")
  for text in ["", "1x", "12A3", "a123", "123b", "日本"] {
    let rejected = try {
      ignore(encode("nw7", text))
      false
    } catch {
      _ => true
    }
    assert_true(rejected, msg=text)
  }
}
