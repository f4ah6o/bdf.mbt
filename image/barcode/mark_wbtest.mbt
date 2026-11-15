///|
test "barcode marks describe the drawn symbol and precede its bars" {
  let ean = encode("jan", "490123456789", quiet=-42)
  let mark = @json.parse(ean.mark(1.5F, 2.0F, 30.0F, 40.0F))
  assert_eq(
    mark,
    @json.parse(
      "{\"kind\":\"ean13\",\"text\":\"4901234567894\",\"quiet\":-1,\"noText\":true,\"box\":[1.5,2,30,40]}",
    ),
  )
  let symbol = encode("gs1-128", "(10)AB(21)1234", quiet=3)
  let builder = @core.ObjectBuilder::new()
  symbol.fill(builder, 1.5F, 2.0F, 30.0F, 40.0F)
  let decoded = @core.decode_object_resources(builder.encode())
  assert_eq(decoded.object.ops, b"\x71\x0d\x00\x22\x00\x00")
  assert_eq(decoded.paths.length(), 1)
  assert_eq(
    @json.parse(decoded.object.strings[0]),
    @json.parse(
      "{\"kind\":\"gs1-128\",\"text\":\"(10)AB(21)1234\",\"quiet\":3,\"box\":[1.5,2,30,40]}",
    ),
  )
  let (x, y, width, height) = builder.bbox()
  assert_true(x > 1.5F && x + width < 31.5F)
  assert_eq(y, 2.0F)
  assert_eq(height, 40.0F)
}

///|
test "invalid barcode mark boxes leave the object untouched" {
  let symbol = encode("code128", "A")
  for
    box in [
      (0.0F, 0.0F, 0.0F, 1.0F),
      (0.0F, 0.0F, 1.0F, -1.0F),
      (0.0F, 0.0F, @float.infinity, 1.0F),
      (0.0F, 0.0F, Float::reinterpret_from_int(1), 1.0F),
    ] {
    let (x, y, width, height) = box
    let object = @core.ObjectBuilder::new()
    let before = object.encode()
    let rejected = try {
      symbol.fill(object, x, y, width, height)
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
    assert_eq(object.encode(), before)
  }
}

///|
test "barcode mark kind and canonical payload follow every encoder" {
  for
    (name, text, expected_kind, expected_text) in [
      ("code39", "*A*", "code39", "A"),
      ("itf", "123", "itf", "0123"),
      ("itf14", "1490123456789", "itf14", "14901234567891"),
      ("nw7", "123", "nw7", "A123A"),
      ("ean8", "9638507", "ean8", "96385074"),
      ("upca", "03600029145", "upca", "036000291452"),
      ("code128", "a\"b", "code128", "a\"b"),
    ] {
    let json = @json.parse(encode(name, text).mark(0.0F, 0.0F, 10.0F, 10.0F))
    match json {
      Json::Object(fields) => {
        assert_eq(fields.get("kind"), Some(Json::string(expected_kind)))
        assert_eq(fields.get("text"), Some(Json::string(expected_text)))
      }
      _ => fail("expected a BARCODE mark object")
    }
  }
}
