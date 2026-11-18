///|
test "UPC-E MSI strict inputs and quiet boundaries" {
  assert_eq(kind("UPC-E"), "upce")
  assert_eq(kind("MSI"), "msi")
  for name in ["upce", "msi"] {
    for text in ["", " 123456", "123456 ", "123456\n", "１２３４５６", "12a456", "\u0000"] {
      assert_true(try { ignore(encode(name, text)); false } catch { _ => true })
    }
    let value = "0123456"
    let bare = encode(name, value, quiet=-1)
    assert_eq(encode(name, value, quiet=-2147483648).width(), bare.width())
    assert_eq(encode(name, value, quiet=64).width(), bare.width() + 128)
    assert_eq(encode(name, value, quiet=2147483647).width(), bare.width() + 128)
    assert_eq(encode(name, value, quiet=1).width(), bare.width() + 2)
  }
  for value in ["12345", "2012345", "9012345", "01234560", "012345678"] {
    assert_true(try { ignore(encode("upce", value)); false } catch { _ => true })
  }
  let upce = encode("upce", "0123456")
  assert_eq(upce.text(), "01234565")
  assert_eq(upce.width(), 67)
  for x in 0..<9 { assert_true(!upce.at(x, 0)) }
  assert_true(upce.at(9, 0))
  for x in 60..<67 { assert_true(!upce.at(x, 0)) }
  let long = String::from_array(Array::make(MAX_TEXT, '9'))
  assert_eq(encode("msi", long, quiet=-1).width(), 7 + 12 * MAX_TEXT)
  assert_true(try { ignore(encode("msi", long + "9")); false } catch { _ => true })
  assert_eq(encode("msi", "000").text(), "000")
  assert_eq(encode("msi", "0").width(), 39)
}

///|
test "UPC-E MSI paths objects and MARK preserve normalized text and modes" {
  for name in ["upce", "msi"] {
    for quiet in [-1, 0, 3, 999] {
      for no_text in [false, true] {
        let symbol = encode(name, "0123456", quiet~, no_text~)
        let mark = parse_mark(symbol.mark(1.0F, 2.0F, 100.0F, 25.0F))
        assert_eq(mark.kind, name)
        assert_eq(mark.text, symbol.text())
        assert_eq(mark.no_text, no_text)
        let restored = mark.symbol()
        assert_eq(code39_test_bits(restored), code39_test_bits(symbol))
        let actual = restored.path(1.0F, 2.0F, 100.0F, 25.0F)
        let expected = symbol.path(1.0F, 2.0F, 100.0F, 25.0F)
        assert_eq(actual.verbs, expected.verbs)
        assert_eq(actual.coordinates, expected.coordinates)
        assert_eq(symbol.object(100.0F, 25.0F).bbox(), (0.0F, 0.0F, 100.0F, 25.0F))
        let builder = @core.ObjectBuilder::new()
        symbol.fill(builder, 1.0F, 2.0F, 100.0F, 25.0F)
        let decoded = @core.decode_object_resources(builder.encode())
        assert_eq(decoded.object.ops, b"\x71\x0d\x00\x22\x00\x00")
        assert_eq(decoded.paths.length(), 1)
      }
    }
  }
  let bars = encode("upce", "0123456", no_text=true).path(0.0F, 0.0F, 100.0F, 25.0F)
  let digits = encode("upce", "0123456").path(0.0F, 0.0F, 100.0F, 25.0F)
  assert_true(digits.verbs.length() > bars.verbs.length())
  let msi = encode("msi", "123").path(0.0F, 0.0F, 100.0F, 25.0F)
  let msi_no_text = encode("msi", "123", no_text=true).path(0.0F, 0.0F, 100.0F, 25.0F)
  assert_eq(msi.verbs, msi_no_text.verbs)
  assert_eq(msi.coordinates, msi_no_text.coordinates)
}

///|
test "UPC-E MSI invalid drawing boxes do not mutate objects" {
  for name in ["upce", "msi"] {
    let symbol = encode(name, "0123456")
    for (w, h) in [(0.0F, 1.0F), (-1.0F, 1.0F), (@float.infinity, 1.0F), (Float::reinterpret_from_int(1), 1.0F)] {
      let object = @core.ObjectBuilder::new()
      let before = object.encode()
      assert_true(try { ignore(symbol.fill(object, 0.0F, 0.0F, w, h)); false } catch { _ => true })
      assert_eq(object.encode(), before)
    }
  }
  let symbol = encode("upce", "0123456")
  assert_true(try { ignore(symbol.path(0.0F, 0.0F, 100.0F, Float::reinterpret_from_int(1))); false } catch { _ => true })
  let mark = parse_mark("{\"kind\":\"msi\",\"text\":\"123\",\"level\":\"mod10\",\"box\":[0,0,100,20]}")
  assert_true(try { ignore(mark.symbol()); false } catch { _ => true })
}
