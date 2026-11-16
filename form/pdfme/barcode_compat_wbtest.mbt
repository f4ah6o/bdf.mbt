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
    "e399d62d08931c269d112760aef2247f486f9b9f49a8446b724cdcbd53189b5b", "4bef0977d67583d9b2e0b2ec0ca7a8b34ef349a56afac7353ff0db80f835901f",
    "c1ff7c86ac21ea03e914477e28f65963ee582e01a578fe3532f3f468b57a25ea", "befd2ff96bb21acc1b55666c53f72b3dbc4d2dbd4783720e794271c6f556de8d",
    "b45e77851d2d27d3db8290ecaec866ec6d221fd001f7c3c35902348071ef88c0",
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
    "760749b7bbf7dd2e2cc427cb75873ae1dba3f042fbbbdb336c952cf58c048fba", "34257dbfbda692313c447af08d2033653fe00aaffde8e578b2b23b10e8b9b5cb",
    "726855630760a00e3319f5ee14670dc8870360e123a615d4baea66772c68a705", "73b6cc06d95abd42df4e9de5809d861a84e369856b6cab9ea6af245925de3e7e",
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
    "a13a52abe2bfb7b9c391745dae421dfcd2df48df0e5f453038b35d0d003ec4ea", "a13a52abe2bfb7b9c391745dae421dfcd2df48df0e5f453038b35d0d003ec4ea",
    "d1d043f7e626a055bc9af4e01cd37f46ba04d7d5e45b2a83f55e40a7349daaa6", "7f0494eaffd763bbc52d07af23defae30dcce66531b8c1b67f1e2ec372c484c5",
    "7f0494eaffd763bbc52d07af23defae30dcce66531b8c1b67f1e2ec372c484c5", "232660d56511facdf66a1dc9d3d0a53b9dcc4448d7fff50b8369286fef37ea18",
    "c111a9d96942dec38588b65fb1dfa9023981f3705181c3e8f4adab2c17bbb51e", "c111a9d96942dec38588b65fb1dfa9023981f3705181c3e8f4adab2c17bbb51e",
    "b71e5d4bc427fe5da375849287e722386f0cab414c8455a752503ce23ed8b035",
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
