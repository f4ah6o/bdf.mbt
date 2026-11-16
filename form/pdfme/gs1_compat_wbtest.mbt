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
    "93617d774fac08a5a9883731ff518947fa11d7124994a90aa5a3d81098d73457", "4bc9b7161514de0e6e8e8d7245e3019997346e3df68a35441421156f545cfa7e",
    "4b1b3af37c1e25b4b3c699815b14bab960889888d6a90ba0836fe7f9438dca86", "982c1fe7969d2fffb913025cc33c88e7f2422de51504b2971972064307c18deb",
    "cfc53bc2b251ffd73f8548c5e4488a5382c5ce6303d50d745dc3ef2599de5de8", "befd2ff96bb21acc1b55666c53f72b3dbc4d2dbd4783720e794271c6f556de8d",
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
