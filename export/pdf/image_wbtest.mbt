///|
fn jpeg_test_insert(data : Bytes, payload : Bytes, marker : Byte) -> Bytes {
  let out : Array[Byte] = [b'\xff', b'\xd8', b'\xff', marker]
  let n = payload.length() + 2
  out.push((n >> 8).to_byte())
  out.push((n & 255).to_byte())
  for b in payload {
    out.push(b)
  }
  for i in 2..<data.length() {
    out.push(data[i])
  }
  Bytes::from_array(out)
}

///|
fn jpeg_test_marker(data : Bytes, marker : Byte) -> Int32 {
  for i in 0..<(data.length() - 1) {
    if data[i] == b'\xff' && data[i + 1] == marker {
      return i
    }
  }
  -1
}

///|
test "JPEG structural metadata rejects truncation unsupported and malformed frames" {
  let data = jpeg_test_rgb()
  match jpeg_info(data) {
    Ok(i) => {
      assert_eq(i.width, 16)
      assert_eq(i.height, 16)
      assert_eq(i.components, 3)
    }
    Err(e) => fail(e)
  }
  for n in 0..<data.length() {
    assert_true(
      jpeg_info(Bytes::from_array(Array::makei(n, i => data[i]))) is Err(_),
    )
  }
  let sof = jpeg_test_marker(data, b'\xc0')
  assert_true(sof >= 0)
  for
    (offset, value) in [
      (sof + 1, b'\xc3'),
      (sof + 4, b'\x0c'),
      (sof + 9, b'\x04'),
      (sof + 10, b'\x02'),
      (sof + 11, b'\x00'),
      (sof + 12, b'\x04'),
    ] {
    let a = data.to_array()
    a[offset] = value
    assert_true(jpeg_info(Bytes::from_array(a)) is Err(_))
  }
  let a = data.to_array()
  a[sof + 5] = b'\x00'
  a[sof + 6] = b'\x00'
  assert_true(jpeg_info(Bytes::from_array(a)) is Err(_))
  let tail = data.to_array()
  tail.push(b'\x00')
  assert_true(jpeg_info(Bytes::from_array(tail)) is Err(_))
  // Mutation probes exercise bounded marker/table/SOS readers without decoding.
  for i in 0..<data.length() {
    for b in [b'\x00', b'\xff'] {
      let a = data.to_array()
      a[i] = b
      match jpeg_info(Bytes::from_array(a)) {
        Ok(info) => {
          assert_true(info.width > 0 && info.height > 0)
          assert_true(info.components == 1 || info.components == 3)
        }
        Err(_) => ()
      }
    }
  }
}

///|
test "JPEG EXIF byte orders bounds orientation and Adobe metadata are explicit" {
  let data = jpeg_test_rgb()
  let exif = b"Exif\x00\x00II\x2a\x00\x08\x00\x00\x00\x01\x00\x12\x01\x03\x00\x01\x00\x00\x00\x01\x00\x00\x00\x00\x00\x00\x00"
  assert_true(jpeg_info(jpeg_test_insert(data, exif, b'\xe1')) is Ok(_))
  let big = b"Exif\x00\x00MM\x00\x2a\x00\x00\x00\x08\x00\x01\x01\x12\x00\x03\x00\x00\x00\x01\x00\x01\x00\x00\x00\x00\x00\x00"
  assert_true(jpeg_info(jpeg_test_insert(data, big, b'\xe1')) is Ok(_))
  for
    (at, value) in [
      (24, b'\x06'),
      (20, b'\x02'),
      (10, b'\xff'),
      (11, b'\xff'),
      (14, b'\xff'),
    ] {
    let a = exif.to_array()
    a[at] = value
    assert_true(
      jpeg_info(jpeg_test_insert(data, Bytes::from_array(a), b'\xe1')) is Err(_),
    )
  }
  let bad = b"Exif\x00\x00II\x2a\x00\xff\xff\xff\xff"
  assert_true(jpeg_info(jpeg_test_insert(data, bad, b'\xe1')) is Err(_))
  assert_true(
    jpeg_info(
      jpeg_test_insert(data, b"Adobe\x00\x64\x00\x00\x00\x00\x02", b'\xee'),
    )
    is Err(_),
  )
  // JFIF + Adobe RGB conflicts rather than silently producing wrong colors.
  assert_true(
    jpeg_info(
      jpeg_test_insert(data, b"Adobe\x00\x64\x00\x00\x00\x00\x00", b'\xee'),
    )
    is Err(_),
  )
  assert_true(
    jpeg_info(
      jpeg_test_insert(data, b"Adobe\x00\x64\x00\x00\x00\x00\x01", b'\xee'),
    )
    is Ok(_),
  )
}

///|
fn jpeg_test_document(data : Bytes, mode : Int32) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let image = writer.add_part("img", data)
  let index = object.add_image(image)
  object.smoothing(false, 0)
  if mode == 1 {
    object.alpha(0.5F)
  }
  if mode == 2 {
    object.transform(1.0F / 0.0F, 0.0F, 0.0F, 1.0F, 0.0F, 0.0F)
  }
  if mode == 3 {
    object.image(index, 0.0F / 0.0F, 0.0F, 20.0F, 20.0F)
  } else {
    object.image(index, 10.0F, 20.0F, 30.0F, 40.0F)
  }
  object.save()
  object.smoothing(true, 0)
  object.image_sub(index, 8.0F, 0.0F, 8.0F, 16.0F, 50.0F, 20.0F, 30.0F, 40.0F)
  object.restore()
  object.fill_color(0x00ff00ffU)
  object.fill_rect(1.0F, 2.0F, 3.0F, 4.0F)
  let hash = writer.add_part("obj", object.encode())
  let page = Json::object({
    "w": Json::number(100.0),
    "h": Json::number(100.0),
    "layers": Json::array([
      Json::object({ "role": Json::string("body"), "obj": Json::string(hash) }),
    ]),
  })
  writer.add_view(
    Json::object({
      "id": Json::string("page"),
      "kind": Json::string("fixed"),
      "pages": Json::array([page, page]),
    }),
  )
  writer.write_single()
}

///|
test "JPEG PDF stream resource cache crop orientation alpha and finite geometry" {
  let result = write_bytes(
    jpeg_test_document(jpeg_test_rgb(), 1),
    PdfOptions::new(),
  )
  assert_eq(result.warnings.length(), 0)
  assert_eq(result.pages, 2)
  let text = @utf8.decode_lossy(result.bytes)
  assert_eq(text.split("/Subtype /Image").count(), 2)
  assert_true(text.contains("/Filter /DCTDecode"))
  assert_true(text.contains("/ColorSpace /DeviceRGB"))
  assert_false(text.contains("/Interpolate true"))
  assert_true(text.contains("30 0 0 -40 10 60 cm\n/Im0 Do\nQ"))
  assert_true(text.contains("50 20 30 40 re W n\n60 0 0 -40 20 60 cm"))
  assert_true(text.contains("/ca 0.5"))
  let bad = write_bytes(
    jpeg_test_document(jpeg_test_rgb(), 2),
    PdfOptions::new(),
  )
  assert_true(
    bad.warnings.contains("a non-finite or overflowing transform is ignored"),
  )
  assert_false(bad.bytes.to_string().contains("Infinity"))
  let bad = write_bytes(
    jpeg_test_document(jpeg_test_rgb(), 3),
    PdfOptions::new(),
  )
  assert_true(
    bad.warnings.contains(
      "an image with non-finite geometry or alpha is omitted",
    ),
  )
  assert_false(bad.bytes.to_string().contains("NaN"))
  let unsupported = write_bytes(
    jpeg_test_document(b"not jpeg", 0),
    PdfOptions::new(),
  )
  assert_eq(unsupported.warnings.length(), 1)
  assert_false(unsupported.bytes.to_string().contains("/Subtype /Image"))
}

///|
test "Gray JPEG permits Adobe zero without RGB color conversion" {
  let gray = jpeg_test_insert(
    jpeg_test_gray(),
    b"Adobe\x00\x64\x00\x00\x00\x00\x00",
    b'\xee',
  )
  match jpeg_info(gray) {
    Ok(info) => {
      assert_eq(info.components, 1)
      assert_true(info.color_transform is None)
    }
    Err(e) => fail(e)
  }
  let result = write_bytes(jpeg_test_document(gray, 0), PdfOptions::new())
  assert_eq(result.warnings.length(), 0)
  assert_true(result.bytes.to_string().contains("/DeviceGray"))
}
