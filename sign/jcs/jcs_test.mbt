///|
test "RFC 8785 primitive serialization and UTF-8 bytes" {
  let input =
    #| { "numbers": [333333333.33333329, 1E30, 4.50, 2e-3, 0.000000000000000000000000001],
    #| "string": "\u20ac$\u000F\u000aA'\u0042\u0022\u005c\\\"\/",
    #| "literals": [null, true, false] }
  let expected =
    #|{"literals":[null,true,false],"numbers":[333333333.3333333,1e+30,4.5,0.002,1e-27],"string":"€$\u000f\nA'B\"\\\\\"/"}
  let result = @jcs.canonical(@utf8.encode(input))
  assert_eq(result, @utf8.encode(expected))
  assert_eq(@jcs.canonical(result), result)
}

///|
test "RFC 8785 UTF-16 ordering also applies inside arrays" {
  let input =
    #|[{"\u20ac":1,"\r":2,"\ufb33":3,"1":4,"\ud83d\ude00":5,"\u0080":6,"\u00f6":7},{"b":8,"aa":9,"a":10}]
  let expected =
    #|[{"\r":2,"1":4,"
  let expected = expected +
    "\u0080\":6,\"ö\":7,\"€\":1,\"😀\":5,\"\uFB33\":3},{\"a\":10,\"aa\":9,\"b\":8}]"
  assert_eq(@jcs.canonical(@utf8.encode(input)), @utf8.encode(expected))
}

///|
test "strings retain Unicode spelling and escape only required characters" {
  let input =
    #|["\u0000\u0008\u0009\u000a\u000b\u000c\u000d\u001f\u0022\u005c\/\u2028\u2029\uFEFF","é","e\u0301","😀"]
  let expected =
    #|["\u0000\b\t\n\u000b\f\r\u001f\"\\/
  let expected = expected + "\u2028\u2029\uFEFF\",\"é\",\"e\u0301\",\"😀\"]"
  assert_eq(@jcs.canonical(@utf8.encode(input)), @utf8.encode(expected))
}

///|
test "RFC 8785 Appendix B binary64 bit patterns" {
  let samples : Array[(UInt64, String)] = [
    (0x0000000000000000, "0"),
    (0x8000000000000000, "0"),
    (0x0000000000000001, "5e-324"),
    (0x8000000000000001, "-5e-324"),
    (0x7fefffffffffffff, "1.7976931348623157e+308"),
    (0xffefffffffffffff, "-1.7976931348623157e+308"),
    (0x4340000000000000, "9007199254740992"),
    (0xc340000000000000, "-9007199254740992"),
    (0x4430000000000000, "295147905179352830000"),
    (0x44b52d02c7e14af5, "9.999999999999997e+22"),
    (0x44b52d02c7e14af6, "1e+23"),
    (0x44b52d02c7e14af7, "1.0000000000000001e+23"),
    (0x444b1ae4d6e2ef4e, "999999999999999700000"),
    (0x444b1ae4d6e2ef4f, "999999999999999900000"),
    (0x444b1ae4d6e2ef50, "1e+21"),
    (0x3eb0c6f7a0b5ed8c, "9.999999999999997e-7"),
    (0x3eb0c6f7a0b5ed8d, "0.000001"),
    (0x41b3de4355555553, "333333333.3333332"),
    (0x41b3de4355555554, "333333333.33333325"),
    (0x41b3de4355555555, "333333333.3333333"),
    (0x41b3de4355555556, "333333333.3333334"),
    (0x41b3de4355555557, "333333333.33333343"),
    (0xbecbf647612f3696, "-0.0000033333333333333333"),
    (0x43143ff3c1cb0959, "1424953923781206.2"),
  ]
  for sample in samples {
    let (bits, spelling) = sample
    let want = @utf8.encode(spelling)
    let value = Json::number(bits.reinterpret_as_double(), repr="1.00")
    assert_eq(@jcs.canonical_value(value), want, msg=spelling)
    assert_eq(@jcs.canonical(want), want, msg=spelling)
  }
  for bits in [0x7fffffffffffffffUL, 0x7ff0000000000000UL, 0xfff0000000000000UL] {
    let value = Json::array([Json::number(bits.reinterpret_as_double())])
    assert_eq(
      canonical_error(() => @jcs.canonical_value(value)),
      @jcs.NonFiniteNumber,
    )
  }
}

///|
test "decimal inputs round to binary64 before formatting" {
  let input = b"[1e20,1e-6,1e-7,-0,9007199254740993,1424953923781206.25,2.4703282292062327e-324,2.4703282292062328e-324,1e-400]"
  let expected = b"[100000000000000000000,0.000001,1e-7,0,9007199254740992,1424953923781206.2,0,5e-324,0]"
  assert_eq(@jcs.canonical(input), expected)
}

///|
test "raw input rejects ambiguous or malformed JSON" {
  let duplicates = [
    "{\"x\":1,\"x\":2}", "[{\"x\":1,\"\\u0078\":2}]", "{\"😀\":0,\"\\ud83d\\ude00\":1}",
  ]
  for input in duplicates {
    match canonical_error(() => @jcs.canonical(@utf8.encode(input))) {
      @jcs.InvalidJson(@json.DuplicateKey(_, _)) => ()
      _ => fail("expected duplicate key for \{input}")
    }
  }
  let malformed = [
    "", "[", "01", "[1,]", "{\"x\":1,}", "true null", "true]", "\uFEFFnull", "\"\u0000\"",
    "\"\\ud800\"", "{\"\\ud800\\u0041\":0}", "\"\\udc00\"",
  ]
  for input in malformed {
    match canonical_error(() => @jcs.canonical(@utf8.encode(input))) {
      @jcs.InvalidJson(_) => ()
      _ => fail("expected invalid JSON for \{input}")
    }
  }
  for input in [b"1e309", b"[-1e999]"] {
    assert_eq(
      canonical_error(() => @jcs.canonical(input)),
      @jcs.NonFiniteNumber,
    )
  }
}

///|
test "invalid UTF-8 and Unicode are rejected before serialization" {
  for input in [b"\"\xc0\x80\"", b"\"\xed\xa0\x80\"", b"\"\xf0\x9f\""] {
    assert_eq(canonical_error(() => @jcs.canonical(input)), @jcs.InvalidUtf8)
  }
  for input in [b"\"\\ufdd0\"", b"{\"\\uffff\":0}", b"[\"\\ud83f\\udffe\"]"] {
    assert_eq(canonical_error(() => @jcs.canonical(input)), @jcs.InvalidUnicode)
  }
  // Substring boundaries are UTF-16 code units and can bisect a pair.
  let high = "😀".unsafe_substring(start=0, end=1)
  let low = "😀".unsafe_substring(start=1, end=2)
  for invalid in [high, low, high + "x"] {
    let value = Json::string(invalid)
    assert_eq(
      canonical_error(() => @jcs.canonical_value(value)),
      @jcs.InvalidUnicode,
    )
  }
  let bad_key = Json::object(Map([(low, Json::null())]))
  assert_eq(
    canonical_error(() => @jcs.canonical_value(bad_key)),
    @jcs.InvalidUnicode,
  )
}

///|
test "nesting bounds raw and constructed containers, including cycles" {
  let nested = "[".repeat(512) + "0" + "]".repeat(512)
  let expected = @utf8.encode(nested)
  assert_eq(@jcs.canonical(expected), expected)
  let empty_at_513 = @utf8.encode("[".repeat(513) + "]".repeat(513))
  assert_eq(
    canonical_error(() => @jcs.canonical(empty_at_513)),
    @jcs.DepthLimitExceeded,
  )

  let mut value = Json::number(0.0)
  for _ in 0..<512 {
    value = Json::array([value])
  }
  assert_eq(@jcs.canonical_value(value), expected)
  for empty in [Json::array([]), Json::empty_object()] {
    let mut nested = empty
    for _ in 0..<512 {
      nested = Json::array([nested])
    }
    assert_eq(
      canonical_error(() => @jcs.canonical_value(nested)),
      @jcs.DepthLimitExceeded,
    )
  }
  let children = []
  let cycle = Json::array(children)
  children.push(cycle)
  assert_eq(
    canonical_error(() => @jcs.canonical_value(cycle)),
    @jcs.DepthLimitExceeded,
  )
}

///|
test "byte limits accept exact boundaries and count UTF-8 and escapes" {
  let limit = 8 * 1024 * 1024
  let input = @utf8.encode("null" + " ".repeat(limit - 4))
  assert_eq(@jcs.canonical(input), b"null")
  let oversized = @utf8.encode("null" + " ".repeat(limit - 3))
  assert_eq(
    canonical_error(() => @jcs.canonical(oversized)),
    @jcs.InputTooLarge,
  )

  let text = "😀".repeat((limit - 2) / 4) + "\n"
  assert_eq(@jcs.canonical_value(Json::string(text)).length(), limit)
  let oversized = Json::string(text + "a")
  assert_eq(
    canonical_error(() => @jcs.canonical_value(oversized)),
    @jcs.OutputTooLarge,
  )
}

///|
fn canonical_error(
  run : () -> Bytes raise @jcs.CanonicalError,
) -> @jcs.CanonicalError raise {
  ignore(run()) catch {
    error => return error
  }
  fail("expected canonicalization to fail")
}
