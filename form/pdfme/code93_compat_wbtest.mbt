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
    "0fd0dcc459177e375dac504edf7e4abc7dc04f3eb2fe320f39d7308a953f7995", "667c1f96ad79d9b13d72878b80e9cfe4561b0352e6808c345d56a13996fcba6d",
    "92134a4bebe70e3fbf4ffe5646221b3364a166193e5335674d102f8121511e5f", "c49e036c2ca2f9ed229962b65caa95faae3de6dc546bc5e377520ff9b51a92ba",
    "7d4ca092b5776912ae74888956aa2d01fc7ffcb2f6f3bf553ddcd3bf46df3010", "d06f1ed7d7d0c5b941c0abbee826824448b42ae1bcdd36ae215de8ec61eff909",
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
