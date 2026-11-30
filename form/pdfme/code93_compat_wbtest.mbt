///|
test "Code93 retains PDFMe document bytes" {
  let template =
    #|{"basePdf":{"width":80,"height":50},"schemas":[[{"name":"code","type":"barcode","format":"code93","position":{"x":10,"y":10},"width":60,"height":20}]]}
  let hashes : Array[String] = []
  for
    value in [
      "ABC123", "lower-case", "12345678901234", "123456789012345", "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
      "-. $/+%", "",
    ] {
    let data = Json::object({ "code": Json::string(value) }).stringify()
    hashes.push(
      @core.sha256_hex(fill(@utf8.encode(template), @utf8.encode(data)).bdf),
    )
  }
  assert_eq(hashes, [
    "2c8681d8c33036ed22aae8e8ad831902e30a535d1764eda24b986181387dbbc4", "67a65132a9a3803683da4608a78ca71a05629264bc4d65e263e706108d1813a8",
    "ae30b1b697551ea9030a1fec4c6c25665d52e18c2de1ec7ff6e76f003b9da66d", "5f2fbeaabb7d00427f0326cc9a7431a763ed3d9b4b0bafb0e77788bb397e4fe1",
    "c299e53af045f03125cc0e7ce0d6dbdc3fb6981ad988384198dd0e4eb5e2d370", "358e6cd820d96b08aac3ec35d881a95f05cc0ef3f9b9b8b3c4bf5a3b54aa74e7",
    "befd2ff96bb21acc1b55666c53f72b3dbc4d2dbd4783720e794271c6f556de8d",
  ])
}

///|
fn code93_legacy_test_bits(text : String) -> String {
  let values = text.to_array().map(ch => code93_index(ch).unwrap())
  values.push(code93_check(values))
  values.push(code93_check(values))
  let patterns = code93_patterns()
  let bits = StringBuilder()
  bits.write_string(patterns[47])
  for value in values {
    bits.write_string(patterns[value])
  }
  bits.write_string(patterns[47])
  bits.write_char('1')
  bits.to_string()
}

///|
test "Code93 shares only exact modules and preserves legacy K fallback" {
  let bits = code93_legacy_test_bits("CODE93")
  assert_true(code93_shared_symbol("CODE93", bits).is_some())
  assert_true(code93_shared_symbol("CODE94", bits).is_none())
  for size in 1..<=14 {
    let text = String::from_array(Array::make(size, 'A'))
    assert_true(
      code93_shared_symbol(text, code93_legacy_test_bits(text)).is_some(),
    )
  }
  for size in [15, 16, 21, 26] {
    let text = String::from_array(Array::make(size, 'A'))
    assert_true(
      code93_shared_symbol(text, code93_legacy_test_bits(text)).is_none(),
    )
  }
  let long = String::from_array(Array::make(@barcode.MAX_TEXT + 1, 'A'))
  assert_true(
    code93_shared_symbol(long, code93_legacy_test_bits(long)).is_none(),
  )
}

///|
test "Code93 preserves PDFMe input errors" {
  let template =
    #|{"basePdf":{"width":80,"height":50},"schemas":[[{"name":"code","type":"barcode","format":"code93","position":{"x":10,"y":10},"width":60,"height":20}]]}
  for value in ["*", "日本", "A\nB"] {
    let data = Json::object({ "code": Json::string(value) }).stringify()
    let message = try {
      ignore(fill(@utf8.encode(template), @utf8.encode(data)))
      "accepted"
    } catch {
      PdfmeError(message) => message
      _ => "other error"
    }
    assert_eq(message, "pdfme: Code 93 takes digits, A-Z and - . space $ / + %")
  }
}
