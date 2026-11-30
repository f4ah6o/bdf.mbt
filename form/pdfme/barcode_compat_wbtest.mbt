///|
test "Code 39 retains PDFMe document output" {
  let template =
    #|{"basePdf":{"width":80,"height":50},"schemas":[[{"name":"code","type":"barcode","format":"code39","position":{"x":10,"y":10},"width":60,"height":20}]]}
  let hashes : Array[String] = []
  for
    value in [
      "ABC123", "lower-case 09", "A*B", "", "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%",
    ] {
    let data = Json::object({ "code": Json::string(value) }).stringify()
    let result = fill(@utf8.encode(template), @utf8.encode(data))
    assert_eq(result.warnings.length(), 0)
    hashes.push(@core.sha256_hex(result.bdf))
  }
  assert_eq(hashes, [
    "261315222df56ef34c74968416733679a542ac191da89dbd238c32ebfc74bd25", "4aa23fe93930fe9e37a3db671ce1dcf75965554175a6627fe594118ac5df15c3",
    "49af703fbb64b0d44d6fd7b345783d3de41ea91c2120460e107e6112a0c72b65", "befd2ff96bb21acc1b55666c53f72b3dbc4d2dbd4783720e794271c6f556de8d",
    "dddcb91873f161ec5e95b5375178562edfd6b5613575249360306ac34d6b2fd1",
  ])
}

///|
test "Code 39 unsupported input keeps the PDFMe error" {
  let template =
    #|{"basePdf":{"width":80,"height":50},"schemas":[[{"name":"code","type":"barcode","format":"code39","position":{"x":10,"y":10},"width":60,"height":20}]]}
  for value in ["A@B", "日本"] {
    let data = Json::object({ "code": Json::string(value) }).stringify()
    let message = try {
      ignore(fill(@utf8.encode(template), @utf8.encode(data)))
      "accepted"
    } catch {
      PdfmeError(message) => message
      _ => "other error"
    }
    assert_eq(message, "pdfme: the character cannot be encoded as Code 39")
  }
}

///|
test "Code 128 retains PDFMe document output" {
  let template =
    #|{"basePdf":{"width":80,"height":50},"schemas":[[{"name":"code","type":"barcode","format":"code128","position":{"x":10,"y":10},"width":60,"height":20}]]}
  let hashes : Array[String] = []
  for value in ["HELLO", "Abc!@12", "1234567890", "A123456B", ""] {
    let data = Json::object({ "code": Json::string(value) }).stringify()
    let result = fill(@utf8.encode(template), @utf8.encode(data))
    hashes.push(@core.sha256_hex(result.bdf))
  }
  assert_eq(hashes, [
    "e329fcab8ec82fe5380cd1b89e1d6474edb8002fed5593b8e4d470b24049ce1b", "f677e3472f77452d4d6ca8261c5449b84ccb3854f16f02773141bcaac8407a24",
    "247253550dcd2c4682545b2b96a765c67f7f9ae105491eaeef8a7ba062834e35", "221d8c2342f4ca6193ed9fffd1c4d843a79d4a10124917c67efb274b644893d4",
    "befd2ff96bb21acc1b55666c53f72b3dbc4d2dbd4783720e794271c6f556de8d",
  ])
}

///|
test "EAN and UPC retain PDFMe document output" {
  let hashes : Array[String] = []
  for
    (format, value) in [
      ("ean13", "490123456789"),
      ("ean13", "4901234567894"),
      ("ean13", "4901234567890"),
      ("ean8", "9638507"),
      ("ean8", "96385074"),
      ("ean8", "96385075"),
      ("upca", "03600029145"),
      ("upca", "036000291452"),
      ("upca", "036000291453"),
    ] {
    let template = "{\"basePdf\":{\"width\":80,\"height\":50},\"schemas\":[[{\"name\":\"code\",\"type\":\"barcode\",\"format\":\"\{format}\",\"position\":{\"x\":10,\"y\":10},\"width\":60,\"height\":20}]]}"
    let data = Json::object({ "code": Json::string(value) }).stringify()
    hashes.push(
      @core.sha256_hex(fill(@utf8.encode(template), @utf8.encode(data)).bdf),
    )
  }
  assert_eq(hashes, [
    "993d56171e88655f57204b90f5094d4a44376d78d64ba9e071cfb9a854e0295a", "993d56171e88655f57204b90f5094d4a44376d78d64ba9e071cfb9a854e0295a",
    "6112d7a655fe6d2229db1f589201e40882ea5fb72f57b8256b0ab5813f261da4", "816940ebe763d0d29fa266d88bda005ad3eb540c672005a4708d9d789d62ef81",
    "816940ebe763d0d29fa266d88bda005ad3eb540c672005a4708d9d789d62ef81", "551e5ecb3ab432ec5da3ce1cc07c02f29f9e9936c7166fe728e3c69d9f903021",
    "65082b7ac79c1d30ba75cde56435ad31602cfa24c91a8b218aa3de39c29fe603", "65082b7ac79c1d30ba75cde56435ad31602cfa24c91a8b218aa3de39c29fe603",
    "9ec76bec82618f8e46e53ae124ad545948bf06563cb29b6ac9a2a32c3ff003b5",
  ])
}

///|
test "PDFMe GTIN and Code 128 keep their input errors" {
  for
    (format, value, expected) in [
      ("ean13", " 490123456789 ", "pdfme: EAN-13 takes digits only"),
      ("ean8", "9638X07", "pdfme: EAN-8 takes digits only"),
      ("upca", "0360002914X", "pdfme: EAN-13 takes digits only"),
      ("code128", "A\tB", "pdfme: Code 128 takes printable ASCII only"),
    ] {
    let template = "{\"basePdf\":{\"width\":80,\"height\":50},\"schemas\":[[{\"name\":\"code\",\"type\":\"barcode\",\"format\":\"\{format}\",\"position\":{\"x\":10,\"y\":10},\"width\":60,\"height\":20}]]}"
    let data = Json::object({ "code": Json::string(value) }).stringify()
    let message = try {
      ignore(fill(@utf8.encode(template), @utf8.encode(data)))
      "accepted"
    } catch {
      PdfmeError(message) => message
      _ => "other error"
    }
    assert_eq(message, expected)
  }
}
