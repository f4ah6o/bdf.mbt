///|
test "EAN and UPC module rows match the pinned upstream encoder" {
  let ean13 = encode("JAN", "490123456789")
  assert_eq(ean13.text(), "4901234567894")
  assert_eq(ean13.width(), 113)
  assert_eq(
    code39_test_bits(ean13),
    "00000000000101000101101001110011001001001101000010011101010101001110101000010001001001000111010010111001010000000",
  )
  let ean8 = encode("EAN-8", "9638507")
  assert_eq(ean8.text(), "96385074")
  assert_eq(ean8.width(), 81)
  assert_eq(
    code39_test_bits(ean8),
    "000000010100010110101111011110101101110101010011101110010100010010111001010000000",
  )
  let upca = encode("upc", "03600029145", quiet=-1)
  assert_eq(upca.text(), "036000291452")
  assert_eq(upca.width(), 95)
  assert_eq(
    code39_test_bits(upca),
    "10100011010111101010111100011010001101000110101010110110011101001100110101110010011101101100101",
  )
  assert_eq(
    code39_test_bits(encode("upca", "036000291452", quiet=-1)),
    code39_test_bits(upca),
  )
  let object = ean13.object(226.0F, 40.0F)
  assert_eq(object.bbox(), (0.0F, 0.0F, 226.0F, 40.0F))
}

///|
test "EAN and UPC aliases, quiet zones and check digits" {
  assert_eq(kind("JAN_13"), "ean13")
  assert_eq(kind("jan8"), "ean8")
  assert_eq(kind("UPC-A"), "upca")
  assert_eq(encode("ean13", " 490123456789 ", quiet=-1).width(), 95)
  assert_eq(encode("ean13", "490123456789", quiet=1).width(), 97)
  assert_eq(encode("ean13", "490123456789", quiet=100).width(), 223)
  assert_eq(encode("ean8", "9638507", quiet=-1).width(), 67)
  assert_eq(encode("upc", "03600029145").width(), 113)
  for
    (kind, input) in [
      ("ean13", "4901234567890"),
      ("ean13", "49012345"),
      ("ean8", "96385075"),
      ("upc", "1"),
      ("ean8", "１２３４５６７"),
      ("ean8", "12a4567"),
    ] {
    let rejected = try {
      ignore(encode(kind, input))
      false
    } catch {
      _ => true
    }
    assert_true(rejected, msg=kind + ":" + input)
  }
}
