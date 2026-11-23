///|
fn ed_test_hex(hex : String) -> Bytes {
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
test "RFC 8032 Ed25519 official test vectors 1-3 match" {
  // TEST 1: empty message
  let s1 = ed_test_hex(
    "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
  )
  let p1 = ed_test_hex(
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
  )
  let sig1 = ed_test_hex(
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
  )
  assert_eq(ed25519_public_key(s1), p1)
  assert_true(ed25519_validate_public_key(p1))
  assert_eq(ed25519_sign(s1, b""), sig1)
  assert_true(ed25519_verify(p1, b"", sig1))

  // TEST 2: single byte 0x72
  let s2 = ed_test_hex(
    "4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb",
  )
  let p2 = ed_test_hex(
    "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c",
  )
  let sig2 = ed_test_hex(
    "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00",
  )
  assert_eq(ed25519_public_key(s2), p2)
  assert_eq(ed25519_sign(s2, b"\x72"), sig2)
  assert_true(ed25519_verify(p2, b"\x72", sig2))

  // TEST 3: two bytes 0xaf 0x82
  let s3 = ed_test_hex(
    "c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7",
  )
  let p3 = ed_test_hex(
    "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025",
  )
  let sig3 = ed_test_hex(
    "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a",
  )
  assert_eq(ed25519_public_key(s3), p3)
  assert_eq(ed25519_sign(s3, b"\xaf\x82"), sig3)
  assert_true(ed25519_verify(p3, b"\xaf\x82", sig3))
}

///|
test "Ed25519 verification rejects tampered inputs, malleable S, and non-canonical points" {
  let seed = ed_test_hex(
    "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
  )
  let pub_key = ed25519_public_key(seed)
  let sig = ed25519_sign(seed, b"hello ed25519")

  assert_false(ed25519_verify(pub_key, b"hello ed25518", sig))
  let bad_sig = sig.to_array()
  bad_sig[63] = (bad_sig[63].to_int() ^ 1).to_byte()
  assert_false(
    ed25519_verify(pub_key, b"hello ed25519", Bytes::from_array(bad_sig)),
  )
  assert_false(ed25519_verify(pub_key, b"hello ed25519", sig[:63].to_owned()))

  // Non-canonical S >= L (set S = L exact little-endian) must reject.
  let l_le = ed_bigint_to_le(ed_l)
  let s_ge_l = Array::make(64, b'\x00')
  for i in 0..<32 {
    s_ge_l[i] = sig[i]
    s_ge_l[32 + i] = l_le[i]
  }
  assert_false(
    ed25519_verify(pub_key, b"hello ed25519", Bytes::from_array(s_ge_l)),
  )

  // Non-canonical y = p (2^255 - 19 little-endian) and negative zero (y=1, sign=1) must reject.
  let non_canon_y = ed_test_hex(
    "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
  )
  assert_false(ed25519_validate_public_key(non_canon_y))
  let neg_zero = ed_test_hex(
    "0100000000000000000000000000000000000000000000000000000000000080",
  )
  assert_false(ed25519_validate_public_key(neg_zero))
}

///|
test "Ed25519 rejects identity, low-order, and mixed-order public keys and small-order R" {
  // Exact forgery pair reported on PR #290: identity A with R = B, S = 1.
  let id_pk = ed_test_hex(
    "0100000000000000000000000000000000000000000000000000000000000000",
  )
  let forged_sig = ed_test_hex(
    "58666666666666666666666666666666666666666666666666666666666666660100000000000000000000000000000000000000000000000000000000000000",
  )
  assert_true(ed_point_decode(id_pk[:]) is Some(_))
  assert_false(ed25519_validate_public_key(id_pk))
  let forged_msgs : Array[Bytes] = [
    b"",
    b"first message",
    b"second message",
    b"arbitrary forged payload",
  ]
  for msg in forged_msgs {
    assert_false(ed25519_verify(id_pk, msg, forged_sig))
  }

  // All 8 canonical small-order torsion points in E[8] (orders 1, 2, 4, 8).
  let torsion_hexes = [
    "0100000000000000000000000000000000000000000000000000000000000000",
    "ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
    "0000000000000000000000000000000000000000000000000000000000000000",
    "0000000000000000000000000000000000000000000000000000000000000080",
    "c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac037a",
    "c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac03fa",
    "26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc05",
    "26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc85",
  ]
  let torsion_pts : Array[EdPoint] = []
  for h in torsion_hexes {
    let pk = ed_test_hex(h)
    guard ed_point_decode(pk[:]) is Some(pt) else { abort("expected curve point") }
    assert_true(ed_point_is_small_order(pt))
    assert_false(ed25519_validate_public_key(pk))
    assert_false(ed25519_verify(pk, b"test", forged_sig))
    torsion_pts.push(pt)
  }

  // Mixed-order (orders 2L, 4L, 8L): B + T for T in E[2], E[4], E[8].
  let mixed_indices = [1, 2, 4]
  for idx in mixed_indices {
    let mixed_pt = ed_point_add(ed_base_point(), torsion_pts[idx])
    let mixed_pk = ed_point_encode(mixed_pt)
    guard ed_point_decode(mixed_pk[:]) is Some(decoded_mixed) else {
      abort("expected mixed-order curve point")
    }
    assert_false(ed_point_is_small_order(decoded_mixed))
    assert_false(ed25519_validate_public_key(mixed_pk))
    assert_false(ed25519_verify(mixed_pk, b"test", forged_sig))
  }

  // Algebraically valid cofactorless equation R' + [k]A' == [S]B for mixed-order A' = [s]B + T_2
  // (and R' = B + T_2, odd k) must still be rejected.
  let seed = ed_test_hex(
    "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
  )
  let (s, _) = ed25519_clamp_scalar_prefix(seed)
  let t2 = torsion_pts[1]
  let a_prime = ed_point_add(ed_scalarmult(s, ed_base_point()), t2)
  let a_prime_bytes = ed_point_encode(a_prime)
  let r_prime = ed_point_add(ed_base_point(), t2)
  let r_prime_bytes = ed_point_encode(r_prime)
  let mut matched_odd_k = false
  for i in 0..<64 {
    let msg = Bytes::from_array([b'\x6d', i.to_byte()])
    let k_hash = sha512_bytes(concat_bytes([r_prime_bytes, a_prime_bytes, msg]))
    let k = ed_le_to_bigint(k_hash[:]) % ed_l
    if (k % @bigint.BigInt::from_int(2)).compare_int(1) == 0 {
      let s_sig = (@bigint.BigInt::from_int(1) + k * s) % ed_l
      let lhs = ed_scalarmult(s_sig, ed_base_point())
      let rhs = ed_point_add(r_prime, ed_scalarmult(k, a_prime))
      assert_true(ed_sub(ed_mul(lhs.x, rhs.z), ed_mul(rhs.x, lhs.z)).is_zero())
      assert_true(ed_sub(ed_mul(lhs.y, rhs.z), ed_mul(rhs.y, lhs.z)).is_zero())
      let sig_prime = concat_bytes(
        [r_prime_bytes, Bytes::from_array(ed_bigint_to_le(s_sig))],
      )
      assert_false(ed25519_validate_public_key(a_prime_bytes))
      assert_false(ed25519_verify(a_prime_bytes, msg, sig_prime))
      matched_odd_k = true
      break
    }
  }
  assert_true(matched_odd_k)

  // Small-order R paired with a valid prime-order public key must be rejected.
  let valid_pk = ed25519_public_key(seed)
  let zero32 = Bytes::from_array(Array::make(32, b'\x00'))
  let small_r_sig = concat_bytes([id_pk, zero32])
  assert_false(ed25519_verify(valid_pk, b"test", small_r_sig))
}
