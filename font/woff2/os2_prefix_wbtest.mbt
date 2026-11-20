///|
fn os2_container(directory : Bytes, count : Int32, compressed : Bytes) -> Bytes {
  let bytes = Bytes::make(48, 0).to_array()
  put32(bytes, 0, 0x774f4632U)
  put32(bytes, 4, 0x00010000U)
  put32(bytes, 8, (48 + directory.length() + compressed.length()).to_uint())
  put16(bytes, 12, count)
  // The final reconstructed SFNT size does not bound the Brotli stream.
  put32(bytes, 16, 880U)
  put32(bytes, 20, compressed.length().to_uint())
  Bytes::from_array(bytes) + directory + compressed
}

///|
test "WOFF2 validated plan checks compressed and declared output bounds" {
  let os2 = Bytes::make(64, 0)
  let compressed = @brotli.compress(os2[:])
  let bdf = os2_container(b"\x06\x40", 1, compressed)
  guard plan_os2_prefix(bdf, max_member=compressed.length(), max_output=64)
    is Some(plan) else {
    fail()
  }
  assert_eq(plan.output_length(), 64)
  assert_eq(plan.read(max_window_bits=21), Some(os2))
  assert_true(
    plan_os2_prefix(bdf, max_member=compressed.length() - 1, max_output=64)
    is None,
  )
  assert_true(plan_os2_prefix(bdf, max_member=100, max_output=63) is None)
  let duplicate = os2_container(b"\x06\x40\x06\x40", 2, compressed)
  assert_true(
    plan_os2_prefix(duplicate, max_member=100, max_output=128) is None,
  )
  let transformed = os2_container(b"\x46\x40\x40", 1, compressed)
  assert_true(
    plan_os2_prefix(transformed, max_member=100, max_output=128) is None,
  )
}

///|
test "WOFF2 prefix rejects surplus, missing, truncated and trailing stream bytes" {
  let full = @brotli.compress(Bytes::make(64, 0)[:])
  for
    (directory, stream) in [
      (b"\x06\x41", full),
      (b"\x06\x40", @brotli.compress(Bytes::make(65, 0)[:])),
      (b"\x06\x40", full + b"\x00"),
      (b"\x06\x40", full[:full.length() - 1].to_owned()),
    ] {
    let data = os2_container(directory, 1, stream)
    guard plan_os2_prefix(data, max_member=128, max_output=96) is Some(plan) else {
      fail()
    }
    assert_true(plan.read(max_window_bits=21) is None)
  }
}

///|
test "WOFF2 prefix verifies Brotli window bits independently of output length" {
  // Standard Brotli streams for 64 zero bytes, windows 21 and 22.
  for
    (stream, accepted) in [
      (b"\x19\x3f\x00\xf8\x27\x00\xe2\x8c\x00\xc0\x00", true),
      (b"\x1b\x3f\x00\xf8\x27\x00\xe2\x8c\x00\xc0\x00", false),
    ] {
    let input = os2_container(b"\x06\x40", 1, stream)
    guard plan_os2_prefix(input, max_member=16, max_output=64) is Some(plan) else {
      fail()
    }
    assert_eq(plan.read(max_window_bits=21) is Some(_), accepted)
    assert_eq(plan.read(max_window_bits=22), Some(Bytes::make(64, 0)))
  }
}

///|
test "legacy WOFF2 reconstruction keeps its previous length clipping contract" {
  let valid = os2_container(
    b"\x06\x40",
    1,
    @brotli.compress(Bytes::make(64, 0)[:]),
  )
  let surplus = os2_container(
    b"\x06\x40",
    1,
    @brotli.compress(Bytes::make(65, 0)[:]),
  )
  assert_eq(decode(valid), decode(surplus))
  guard plan_os2_prefix(surplus, max_member=128, max_output=64) is Some(plan) else {
    fail()
  }
  assert_true(plan.read(max_window_bits=21) is None)
}
