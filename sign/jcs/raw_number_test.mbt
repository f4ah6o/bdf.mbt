///|
test "long decimal exponents cancel the significand before binary64 conversion" {
  let zeros = "0".repeat(100000)
  let cases = [
    ("0." + zeros + "1e100000", "0.1"),
    ("0." + zeros + "1e100001", "1"),
    ("0." + zeros + "1E+000100002", "10"),
    ("-0." + zeros + "125e100001", "-1.25"),
    ("1" + zeros + "0e-100000", "10"),
    ("1" + zeros + "0e-100001", "1"),
    ("-" + "12" + zeros + ".25E-100001", "-1.2"),
    ("1" + zeros + "25e-100002", "1"),
    ("0." + zeros + "1e99677", "0"),
    ("0." + zeros + "5e99677", "5e-324"),
  ]
  for pair in cases {
    let (source, expected) = pair
    assert_eq(@jcs.canonical(@utf8.encode(source)), @utf8.encode(expected))
  }
}

///|
test "long decimal conversion preserves late digits and extreme exponents" {
  let zeros = "0".repeat(100000)
  // 1 + 2^-53 is the midpoint between 1 and the next binary64 value.
  let halfway = "0." +
    zeros +
    "100000000000000011102230246251565404236316680908203125"
  let input = "[" +
    halfway +
    "e100001," +
    halfway +
    zeros +
    "1e100001,0e" +
    "9".repeat(1024) +
    ",1e-" +
    "9".repeat(1024) +
    "]"
  assert_eq(@jcs.canonical(@utf8.encode(input)), b"[1,1.0000000000000002,0,0]")

  let overflow = "0." + zeros + "2e100309"
  assert_eq(
    canonical_error(() => @jcs.canonical(@utf8.encode(overflow))),
    @jcs.NonFiniteNumber,
  )
  let huge_exponent = "1e" + "9".repeat(1024)
  assert_eq(
    canonical_error(() => @jcs.canonical(@utf8.encode(huge_exponent))),
    @jcs.NonFiniteNumber,
  )
}

///|
test "long number conversion retains strict JSON validation" {
  let number = "0." + "0".repeat(1100) + "1e1101"
  let duplicate = "{\"x\":" + number + ",\"\\u0078\":2}"
  match canonical_error(() => @jcs.canonical(@utf8.encode(duplicate))) {
    @jcs.InvalidJson(@json.DuplicateKey(_, _)) => ()
    _ => fail("expected duplicate decoded name")
  }
  for
    input in [
      number + "e3",
      "[" + number + "+2]",
      "[\"" + "\\ud800\"," + number + "]",
    ] {
    match canonical_error(() => @jcs.canonical(@utf8.encode(input))) {
      @jcs.InvalidJson(_) => ()
      _ => fail("expected invalid JSON")
    }
  }
  let value = Json::number(2.0, repr=number)
  assert_eq(@jcs.canonical_value(value), b"2")
}
