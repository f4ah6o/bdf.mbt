///|
fn ecdsa_test_hex(hex : String) -> Bytes {
  let chars = hex.to_array()
  let out : Array[Byte] = []
  let nibble = (c : Char) => {
    let code = c.to_int()
    if code >= 48 && code <= 57 {
      code - 48
    } else if code >= 97 && code <= 102 {
      code - 87
    } else if code >= 65 && code <= 70 {
      code - 55
    } else {
      abort("invalid hex")
    }
  }
  for i = 0; i + 1 < chars.length(); i = i + 2 {
    out.push(((nibble(chars[i]) << 4) | nibble(chars[i + 1])).to_byte())
  }
  Bytes::from_array(out)
}

///|
test "RFC 6979 Appendix A.2.5 P-256 SHA-256 deterministic signatures match" {
  let priv_key = ecdsa_test_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let pub_key = p256_public_key(priv_key)
  assert_true(p256_validate_public_key(pub_key))

  let (r1, s1) = p256_ecdsa_sign(priv_key, b"sample")
  assert_eq(
    r1,
    ecdsa_test_hex(
      "efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716",
    ),
  )
  assert_eq(
    s1,
    ecdsa_test_hex(
      "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
    ),
  )
  assert_true(p256_ecdsa_verify(pub_key, b"sample", r1, s1))

  let (r1b, s1b) = p256_ecdsa_sign(priv_key, b"sample")
  assert_eq(r1b, r1)
  assert_eq(s1b, s1)

  let (r2, s2) = p256_ecdsa_sign(priv_key, b"test")
  assert_eq(
    r2,
    ecdsa_test_hex(
      "f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367",
    ),
  )
  assert_eq(
    s2,
    ecdsa_test_hex(
      "019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
    ),
  )
  assert_true(p256_ecdsa_verify(pub_key, b"test", r2, s2))
}

///|
test "ECDSA P-256 verification rejects tampered inputs and invalid keys or scalars" {
  let priv_key = ecdsa_test_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let other_priv = ecdsa_test_hex(
    "0000000000000000000000000000000000000000000000000000000000000007",
  )
  let pub_key = p256_public_key(priv_key)
  let other_pub = p256_public_key(other_priv)
  let (r, s) = p256_ecdsa_sign(priv_key, b"hello bdf")

  assert_false(p256_ecdsa_verify(pub_key, b"hello bdg", r, s))
  assert_false(p256_ecdsa_verify(other_pub, b"hello bdf", r, s))
  assert_false(p256_ecdsa_verify(pub_key, b"hello bdf", Bytes::make(32, 0), s))
  assert_false(p256_ecdsa_verify(pub_key, b"hello bdf", r, Bytes::make(32, 0)))
  assert_false(
    p256_ecdsa_verify(pub_key, b"hello bdf", Bytes::make(33, 1), s),
  )
  assert_false(
    p256_ecdsa_verify(pub_key, b"hello bdf", b"", s),
  )
  assert_false(
    p256_ecdsa_verify(pub_key, b"hello bdf", r, p256_n.to_octets(length=32)),
  )

  let bad_pub = pub_key.to_array()
  bad_pub[1] = (bad_pub[1].to_int() ^ 1).to_byte()
  let off_curve = Bytes::from_array(bad_pub)
  assert_false(p256_validate_public_key(off_curve))
  assert_false(p256_validate_public_key(Bytes::make(64, 1)))
  assert_false(p256_ecdsa_verify(off_curve, b"hello bdf", r, s))
}
