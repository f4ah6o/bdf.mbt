///|
test "GS1-128 retains PDFMe document output" {
  let template =
    #|{"basePdf":{"width":80,"height":50},"schemas":[[{"name":"code","type":"barcode","format":"gs1","position":{"x":10,"y":10},"width":60,"height":20}]]}
  let hashes : Array[String] = []
  for
    value in [
      "(10)AB", "(01)04912345678904(10)ABC", "(10)AB(21)XYZ", "ABCD", "(10)123",
      "",
    ] {
    let data = Json::object({ "code": Json::string(value) }).stringify()
    hashes.push(
      @core.sha256_hex(fill(@utf8.encode(template), @utf8.encode(data)).bdf),
    )
  }
  assert_eq(hashes, [
    "5973eeab07e57d333ed165e735b45b5037bf555ecaf8303e65a31b6299e4dd0d", "3f6595064e9171d7e847f9dcaffe1ecee83ff8966cc0ebde52a8b0c7f7a7fe1c",
    "884742d05764e5891ffc35010a60741ea9bcd8e85461ce0c6729b01a064f5648", "8569a2ac8c955b84274ad3b94792bc56fc1f14abee449be17a431468bf6c65ea",
    "03109e373d64e30bc4bb2c700d6af4529002b18ed9709f997146e5b2a5440396", "befd2ff96bb21acc1b55666c53f72b3dbc4d2dbd4783720e794271c6f556de8d",
  ])
}

///|
test "GS1 module comparison chooses shared encoding only when identical" {
  let short = @barcode.encode("gs1-128", "(10)AB", quiet=-1)
  assert_true(code128_symbol_matches([104, 102, 17, 16, 33, 34], short))
  let different = @barcode.encode("gs1-128", "(10)AC", quiet=-1)
  assert_eq(short.width(), different.width())
  assert_false(code128_symbol_matches([104, 102, 17, 16, 33, 34], different))
  let optimized = @barcode.encode(
    "gs1-128",
    "(01)04912345678904(10)ABC",
    quiet=-1,
  )
  let values : Array[Int32] = [104, 102]
  for c in "010491234567890410ABC" {
    values.push(c.to_int() - 32)
  }
  assert_false(code128_symbol_matches(values, optimized))
}

///|
test "GS1-128 retains PDFMe's invalid input error" {
  let template =
    #|{"basePdf":{"width":80,"height":50},"schemas":[[{"name":"code","type":"barcode","format":"gs1","position":{"x":10,"y":10},"width":60,"height":20}]]}
  let data = Json::object({ "code": Json::string("(10)A\nB") }).stringify()
  let message = try {
    ignore(fill(@utf8.encode(template), @utf8.encode(data)))
    "accepted"
  } catch {
    PdfmeError(message) => message
    _ => "other error"
  }
  assert_eq(message, "pdfme: GS1-128 takes printable ASCII only")
}
