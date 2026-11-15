///|
test "barcode marks describe the drawn symbol and precede its bars" {
  let ean = encode("jan", "490123456789", quiet=-42, no_text=true)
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

///|
test "barcode marks parse and recreate the same modules" {
  for
    (name, text, quiet) in [
      ("ean13", "490123456789", 0),
      ("ean8", "9638507", 3),
      ("upca", "03600029145", -1),
      ("code39", "*A*", 0),
      ("code128", "a\"b12345", 4),
      ("gs1-128", "(10)AB(21)1234", 0),
      ("itf", "123", -1),
      ("itf14", "1490123456789", 0),
      ("nw7", "b12d", 2),
    ] {
    let source = encode(name, text, quiet~)
    let mark = parse_mark(source.mark(1.5F, 2.0F, 30.0F, 40.0F))
    assert_eq(mark.kind, name)
    assert_eq(mark.text, source.text())
    assert_eq(mark.box, (1.5F, 2.0F, 30.0F, 40.0F))
    let restored = mark.symbol()
    assert_eq(code39_test_bits(restored), code39_test_bits(source))
    assert_eq(
      @json.parse(restored.mark(1.5F, 2.0F, 30.0F, 40.0F)),
      @json.parse(source.mark(1.5F, 2.0F, 30.0F, 40.0F)),
    )
  }
  let canonical_alias = parse_mark(
    "{\"kind\":\"EAN-128\",\"text\":\"abc\",\"level\":\"M\",\"quiet\":2,\"noText\":true,\"box\":[0,0,10,20]}",
  )
  assert_eq(canonical_alias.kind, "gs1-128")
  assert_eq(
    @json.parse(canonical_alias.symbol().mark(0.0F, 0.0F, 10.0F, 20.0F)),
    @json.parse(
      "{\"kind\":\"gs1-128\",\"text\":\"abc\",\"level\":\"M\",\"quiet\":2,\"noText\":true,\"box\":[0,0,10,20]}",
    ),
  )
}

///|
test "barcode mark parsing rejects invalid and unsupported input" {
  for
    payload in [
      "", "{}", "[]", "{\"kind\":\"qr\",\"text\":\"x\",\"box\":[0,0,1,1]}", "{\"kind\":\"code39\",\"text\":\"A\",\"box\":[0,0,0,1]}",
      "{\"kind\":\"code39\",\"box\":[0,0,1,1e100]}", "{\"kind\":\"code39\",\"box\":[0,0,1,1],\"quiet\":1.5}",
      "{\"kind\":\"code39\",\"box\":[0,0,1,1],\"noText\":\"yes\"}",
    ] {
    let rejected = try {
      ignore(parse_mark(payload))
      false
    } catch {
      _ => true
    }
    assert_true(rejected, msg=payload)
  }
  let readable = parse_mark(
    "{\"kind\":\"ean13\",\"text\":\"4901234567894\",\"box\":[0,0,1,1]}",
  )
  assert_false(readable.no_text)
  assert_eq(readable.symbol().text(), "4901234567894")
  let long = StringBuilder()
  for _ in 0..<(MAX_TEXT * 2 + 257) {
    long.write_string("a")
  }
  let too_large = try {
    ignore(parse_mark(long.to_string()))
    false
  } catch {
    _ => true
  }
  assert_true(too_large)
}

///|
test "a mark too large for the BDF reader cannot partially change the object" {
  let controls : Array[Char] = []
  for _ in 0..<MAX_TEXT {
    controls.push((0).unsafe_to_char())
  }
  let symbol = encode("code128", String::from_array(controls))
  let object = @core.ObjectBuilder::new()
  let before = object.encode()
  let rejected = try {
    symbol.fill(object, 0.0F, 0.0F, 100.0F, 10.0F)
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
  assert_eq(object.encode(), before)
}
