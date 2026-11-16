///|
test "ITF module rows match the pinned upstream encoder" {
  let short = encode("ITF", "12", quiet=-1)
  assert_eq(short.text(), "12")
  assert_eq(short.width(), 49)
  assert_eq(
    code39_test_bits(short),
    "1100110011111001100000110011001111100000111110011",
  )
  let object = short.object(98.0F, 30.0F)
  assert_eq(object.bbox(), (0.0F, 0.0F, 98.0F, 30.0F))
  let decoded = @core.decode_object_resources(object.encode())
  let mut fills = 0
  for command in @render.compile_object(decoded.object) {
    match command {
      @render.FillPath(_, _) => fills += 1
      _ => ()
    }
  }
  assert_eq(fills, 1)
  let odd = encode("itf", "123")
  assert_eq(odd.text(), "0123")
  assert_eq(odd.width(), 121)
  assert_eq(
    code39_test_bits(odd),
    "0000000000000000000011001100110000011001111100111110011000001100000111110000011001100111110011111001100000000000000000000",
  )
  let gtin = encode("ITF-14", "1490123456789", quiet=-1)
  assert_eq(gtin.text(), "14901234567891")
  assert_eq(gtin.width(), 241)
  assert_eq(
    code39_test_bits(gtin),
    "1100110011111001100110000011001111100000110011111001100000111110000011001111100110000011001100111110000011111001111100110000011001100000111110011000001111100000110011001100000110011001111100000111110011000001111100110011111001100000111110011",
  )
  assert_eq(
    code39_test_bits(encode("itf14", "14901234567891", quiet=-1)),
    code39_test_bits(gtin),
  )
}

///|
test "ITF quiet zones and validation" {
  assert_eq(kind(" ITF_14 "), "itf14")
  assert_eq(encode("itf", "12").width(), 89)
  assert_eq(encode("itf", "12", quiet=1).width(), 53)
  assert_eq(encode("itf", "12", quiet=99).width(), 305)
  assert_eq(encode("itf", " 12 ").text(), "12")
  for text in ["", "  ", "12a", "１２", "1\n2"] {
    let rejected = try {
      ignore(encode("itf", text))
      false
    } catch {
      _ => true
    }
    assert_true(rejected, msg=text)
  }
  for text in ["1", "14901234567890", "149012345678912", "abcdefghijklm"] {
    let rejected = try {
      ignore(encode("itf14", text))
      false
    } catch {
      _ => true
    }
    assert_true(rejected, msg=text)
  }
}
