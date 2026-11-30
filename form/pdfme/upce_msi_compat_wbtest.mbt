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
    "61f3c8c2a75e72fde06fc6b1f85c4ae03f0ff9159d3832adf45ccec89f571d49", "bb8d82867008e00737310f9a48ca70b4c363ec048b970c10066af8524530603e",
    "f5eb9171916dec0d024715d704508b1ef411bcb3c78dea2a172f78a1cd6dbcca", "b2aff3030d9574cbce236fedf0c37b3b29b31954f17a637d12a39d1cbd24c28f",
    "42ece20aff0cecc4a4461b39cabf6a20f2f0cf0334ca84e5c22225817428091b", "09b584e85448749b34fe5cbfa458b5ae5738377a8201a52cb3a3ed68f533e895",
    "42ece20aff0cecc4a4461b39cabf6a20f2f0cf0334ca84e5c22225817428091b", "cc6110eee9d4de5faafea92b227cb582d16f2cd9f71f3c7752c08e256a77a345",
    "09b584e85448749b34fe5cbfa458b5ae5738377a8201a52cb3a3ed68f533e895", "befd2ff96bb21acc1b55666c53f72b3dbc4d2dbd4783720e794271c6f556de8d",
    "d90f556240020f2ba53335d94dbc706bb22e6ac34ff59f2ab5361cbb72c65a34", "15532f6622f3ee537659fcea8de5c635ddae7a4d2c12ac2d8f60dab34aaab481",
    "284a37442fce174c1ebc00a4097c71ca82c8cabf5404a1f3668f3582cffb4e2b", "1dbc37596fbd6b330ca5d55a1eccec9319ba5993e6c32f1b0cda5a0fd0db7ed7",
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
