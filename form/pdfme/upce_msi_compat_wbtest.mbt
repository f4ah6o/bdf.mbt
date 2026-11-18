// BDF SHA256 captured before runtime changes at 287ae8b5.

///|
test "UPC-E MSI compatibility baseline" {
  let hashes : Array[String] = []
  for
    (format, values) in [
      (
        "upce",
        [
          "123450", "123453", "123454", "123455", "0123456", "1123456", "01234565",
          "01234560", "11234562", "",
        ],
      ),
      (
        "msi",
        ["0", "1234567890", "00000", "123456789012345678901234567890", ""],
      ),
    ] {
    let template = "{\"basePdf\":{\"width\":80,\"height\":50},\"schemas\":[[{\"name\":\"code\",\"type\":\"barcode\",\"format\":\"" +
      format +
      "\",\"position\":{\"x\":10,\"y\":10},\"width\":60,\"height\":20}]]}"
    for value in values {
      let data = Json::object({ "code": Json::string(value) }).stringify()
      hashes.push(
        @core.sha256_hex(fill(@utf8.encode(template), @utf8.encode(data)).bdf),
      )
    }
  }
  assert_eq(hashes, [
    "561cc997bf285e6aa7890f364057f6dec900381a40416b77b546fc26d41a7ed9", "f7f601e648e278952be367a3400a2eb31406fecb15ca56dde3162ea05e71c7a8",
    "8024923b7a33cd97c898861fc1e8fe4ffedb9d18d338e98cd21df506c4311395", "4f65a3b6abbf6949f686498e7697326cc558601b0828a95f6f86a7c4367df239",
    "02ed9d206515c516d8a57c4c090430f9376e94932ac434cd8e61cb8e75130cbc", "f3858cea8de4b7dcd9d239b93b7d99d461800b0f42eda45f65793bf3c518f853",
    "02ed9d206515c516d8a57c4c090430f9376e94932ac434cd8e61cb8e75130cbc", "f1530dd584f891e36d45720fe2b2271c9165e7ced6254dbc5e02f91f7830a206",
    "f3858cea8de4b7dcd9d239b93b7d99d461800b0f42eda45f65793bf3c518f853", "befd2ff96bb21acc1b55666c53f72b3dbc4d2dbd4783720e794271c6f556de8d",
    "df6e0610b1c4b9cdffd693ddc3470f5ca2e79c8ef4441ba64fccbf0fb1f122f8", "fed066976e959d10d0ab4cd635a3b955f750f39bab03923542545ffed98a6255",
    "50b481f1aa4fefe8dd05d5613e7664d16d038543ba07f67cfe97f459c15e2465", "b1def6de994f0da12fb76fe7a66975968a137ea89f07e6d96eb641793a0a1370",
    "befd2ff96bb21acc1b55666c53f72b3dbc4d2dbd4783720e794271c6f556de8d",
  ])
}

///|
test "UPC-E MSI reuse requires every legacy module to match" {
  assert_true(
    upce_msi_shared_symbol("upce", "1123456", upce_bits("1123456")).is_some(),
  )
  assert_true(
    upce_msi_shared_symbol("upce", "0123456", upce_bits("0123456")).is_none(),
  )
  assert_true(
    upce_msi_shared_symbol("upce", "11234560", upce_bits("11234560")).is_none(),
  )
  for value in ["01234567", "8", "9", "0123456789"] {
    let bits = StringBuilder()
    bits.write_string("110")
    for ch in value {
      bits.write_string(msi_digit_bits(ch).unwrap())
    }
    bits.write_string("1001")
    let legacy = bits.to_string()
    assert_eq(
      upce_msi_shared_symbol("msi", value, legacy).is_some(),
      value == "01234567",
    )
    assert_true(upce_msi_shared_symbol("msi", "00000000", legacy).is_none())
  }
  let long = String::from_array(Array::make(@barcode.MAX_TEXT + 1, '0'))
  assert_true(upce_msi_shared_symbol("msi", long, "").is_none())
}

///|
test "UPC-E MSI PDFMe legacy errors remain unchanged" {
  for format in ["upce", "msi"] {
    let template = "{\"basePdf\":{\"width\":80,\"height\":50},\"schemas\":[[{\"name\":\"code\",\"type\":\"barcode\",\"format\":\"" +
      format +
      "\",\"position\":{\"x\":10,\"y\":10},\"width\":60,\"height\":20}]]}"
    for value in ["a", "１２３４５６", " 123456"] {
      let data = Json::object({ "code": Json::string(value) }).stringify()
      let message = try {
        ignore(fill(@utf8.encode(template), @utf8.encode(data)))
        "accepted"
      } catch {
        PdfmeError(message) => message
        _ => "other"
      }
      assert_eq(
        message,
        if format == "upce" {
          "pdfme: UPC-E takes digits only"
        } else {
          "pdfme: MSI takes digits only"
        },
      )
    }
  }
}
