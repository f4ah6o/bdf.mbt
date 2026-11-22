///|
fn cms_test_hex(hex : String) -> Bytes {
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
fn cms_priv1() -> Bytes {
  cms_test_hex(
    "e54b43612eadb6bf1262bf4745bfb04e3e09a63bda4e662d5b462940e245dae4",
  )
}

///|
fn cms_cert1() -> Bytes {
  cms_test_hex(
    "3082016030820106a00302010202141c9ceec7ddc3fd44ad1f0d823fdf5cc3154694f4300a06082a8648ce3d04030230163114301206035504030c0b546573745369676e657231301e170d3236313132323133343932355a170d3237313132323133343932355a30163114301206035504030c0b546573745369676e6572313059301306072a8648ce3d020106082a8648ce3d03010703420004dea15fd962912220c9e321f122c1051eedf39b9c3d3bdc89c891cc66897a061ddbc64659f2a6234debe2a226fbb5ba44d33854dfb726ecc0dc978ddc31b01a7aa3323030301d0603551d0e04160414d82a7682d5eba7d9e586d4aaf6830eb5044cfe4c300f0603551d130101ff040530030101ff300a06082a8648ce3d040302034800304502200fcdba9797100181045cf8f7381bd4ebfd95b9b1852af3b7b527f7fc08d6c7b4022100a709cc8f1975af590cc085abc2cf6cd60d5cadf004622adc72b14880f13c9cd3",
  )
}

///|
fn cms_cert2() -> Bytes {
  cms_test_hex(
    "3082015f30820106a003020102021412de819bc9d8ae4d4f9f1f9610c8abbc131ac8e3300a06082a8648ce3d04030230163114301206035504030c0b546573745369676e657232301e170d3236313132323133343932355a170d3237313132323133343932355a30163114301206035504030c0b546573745369676e6572323059301306072a8648ce3d020106082a8648ce3d03010703420004df47e6ee7352ec2fbb791950b276862c8887f8a2c55b52ebe46319d3a9492069e0219173b6046d214913a94757267a97ac361c323e3ce3681d28f19fa6aba3eba3323030301d0603551d0e04160414e97a6a463b145e9786162a86b6032a9ee5c4de6e300f0603551d130101ff040530030101ff300a06082a8648ce3d040302034700304402200ed6562f9157d34fa704121d71be661e87476ce81170516a643abe8a706cac1e0220038c7a077cc74d99d48250c6e386cb3356af17e88f301ea6a397582d789ee830",
  )
}

///|
fn cms_openssl_fixture() -> Bytes {
  cms_test_hex(
    "308202f806092a864886f70d010702a08202e9308202e5020101310d300b0609608648016503040201301c06092a864886f70d010701a00f040d68656c6c6f2062646620636d73a08201643082016030820106a00302010202141c9ceec7ddc3fd44ad1f0d823fdf5cc3154694f4300a06082a8648ce3d04030230163114301206035504030c0b546573745369676e657231301e170d3236313132323133343932355a170d3237313132323133343932355a30163114301206035504030c0b546573745369676e6572313059301306072a8648ce3d020106082a8648ce3d03010703420004dea15fd962912220c9e321f122c1051eedf39b9c3d3bdc89c891cc66897a061ddbc64659f2a6234debe2a226fbb5ba44d33854dfb726ecc0dc978ddc31b01a7aa3323030301d0603551d0e04160414d82a7682d5eba7d9e586d4aaf6830eb5044cfe4c300f0603551d130101ff040530030101ff300a06082a8648ce3d040302034800304502200fcdba9797100181045cf8f7381bd4ebfd95b9b1852af3b7b527f7fc08d6c7b4022100a709cc8f1975af590cc085abc2cf6cd60d5cadf004622adc72b14880f13c9cd33182014930820145020101302e30163114301206035504030c0b546573745369676e65723102141c9ceec7ddc3fd44ad1f0d823fdf5cc3154694f4300b0609608648016503040201a081ad301806092a864886f70d010903310b06092a864886f70d010701301c06092a864886f70d010905310f170d3236313132323133343932355a302f06092a864886f70d01090431220420bf255e5a23756cb04bd0aea4d7f319ed10282ef5f9b4ab7872ef5a1e5ae425c3304206092a864886f70d01090f31353033300b060960864801650304012a300b0609608648016503040116300b0609608648016503040102300a06082a864886f70d0307300a06082a8648ce3d04030204473045022100a45eee61c42bc64ce353b09728c5c9f32ce68190480e68f06e0eac82814104f7022045dec0e3925f8935fdedf9e1bff5c8fb454f449327485ac23f8f1c0c0829d568",
  )
}

///|
fn[A] expect_cms_err(
  f : () -> A raise CmsError,
  check : (CmsError) -> Bool,
) -> Unit raise {
  let caught : CmsError? = try {
    ignore(f())
    None
  } catch {
    err => Some(err)
  }
  guard caught is Some(err) else { fail("expected CmsError") }
  assert_true(check(err))
}

///|
test "OpenSSL 4.1.0 attached P-256 CMS fixture and MoonBit roundtrip verify cleanly" {
  let cert1 = cms_cert1()
  let priv1 = cms_priv1()
  let cert2 = cms_cert2()
  let openssl_cms = cms_openssl_fixture()

  let payload = verify_p256_attached(openssl_cms, [cert2, cert1])
  assert_eq(payload, b"hello bdf cms")
  expect_cms_err(() => verify_p256_attached(openssl_cms, [cert2]), err => {
    err is UntrustedSigner
  })

  let signed = sign_p256_attached(b"hello bdf cms", cert1, priv1)
  assert_eq(signed, sign_p256_attached(b"hello bdf cms", cert1, priv1))
  // Deterministic CMS DER verified by `openssl cms -verify -binary -inform DER`.
  assert_eq(
    signed,
    cms_test_hex(
      "3082029406092a864886f70d010702a082028530820281020101310d300b0609608648016503040201301c06092a864886f70d010701a00f040d68656c6c6f2062646620636d73a08201643082016030820106a00302010202141c9ceec7ddc3fd44ad1f0d823fdf5cc3154694f4300a06082a8648ce3d04030230163114301206035504030c0b546573745369676e657231301e170d3236313132323133343932355a170d3237313132323133343932355a30163114301206035504030c0b546573745369676e6572313059301306072a8648ce3d020106082a8648ce3d03010703420004dea15fd962912220c9e321f122c1051eedf39b9c3d3bdc89c891cc66897a061ddbc64659f2a6234debe2a226fbb5ba44d33854dfb726ecc0dc978ddc31b01a7aa3323030301d0603551d0e04160414d82a7682d5eba7d9e586d4aaf6830eb5044cfe4c300f0603551d130101ff040530030101ff300a06082a8648ce3d040302034800304502200fcdba9797100181045cf8f7381bd4ebfd95b9b1852af3b7b527f7fc08d6c7b4022100a709cc8f1975af590cc085abc2cf6cd60d5cadf004622adc72b14880f13c9cd33181e63081e3020101302e30163114301206035504030c0b546573745369676e65723102141c9ceec7ddc3fd44ad1f0d823fdf5cc3154694f4300b0609608648016503040201a04b301806092a864886f70d010903310b06092a864886f70d010701302f06092a864886f70d01090431220420bf255e5a23756cb04bd0aea4d7f319ed10282ef5f9b4ab7872ef5a1e5ae425c3300a06082a8648ce3d04030204483046022100a73c1216992fed33a06c1d7be8cabc21d1b3d7a3204b09a131b3726d9228954202210087e703b2cd911c80b019321a7cfbfc7fbce7b16c103e8b8138e5fe9b6fa9e7ab",
    ),
  )
  assert_eq(verify_p256_attached(signed, [cert1]), b"hello bdf cms")
}

///|
test "sign/cms integrates end-to-end with sign/document multi-signature chains" {
  let cert1 = cms_cert1()
  let priv1 = cms_priv1()
  let cert2 = cms_cert2()

  let writer = @core.DocumentWriter::new(
    meta=Json::object({ "title": Json::string("Signed BDF") }),
  )
  ignore(writer.add_part("data", b"neutral payload"))
  writer.add_view(
    Json::object({
      "id": Json::string("plain"),
      "kind": Json::string("fixed"),
      "pages": Json::array([]),
    }),
  )
  let bdf = writer.write_single()

  let signer = p256_signer(cert1, priv1)
  let verifier = p256_verifier([cert1])
  let once = @document.append_signature(
    bdf,
    sign_cms=signer,
    verify_cms=verifier,
    claims=Some(Json::object({ "role": Json::string("author") })),
  )
  let twice = @document.append_signature(
    once,
    sign_cms=signer,
    verify_cms=verifier,
    claims=Some(Json::object({ "role": Json::string("reviewer") })),
  )
  let verified = @document.verify_signatures(twice, verify_cms=verifier)
  assert_eq(verified.length(), 2)
  assert_eq(
    verified[0].claims,
    Some(Json::object({ "role": Json::string("author") })),
  )
  assert_eq(
    verified[1].claims,
    Some(Json::object({ "role": Json::string("reviewer") })),
  )

  let untrusted = p256_verifier([cert2])
  let untrusted_err = try {
    ignore(@document.verify_signatures(twice, verify_cms=untrusted))
    false
  } catch {
    @document.VerificationProviderRejected(0) => true
    _ => false
  }
  assert_true(untrusted_err)

  let tampered = twice.to_array()
  tampered[40] = (tampered[40].to_int() ^ 1).to_byte()
  let tampered_err = try {
    ignore(
      @document.verify_signatures(
        Bytes::from_array(tampered),
        verify_cms=verifier,
      ),
    )
    false
  } catch {
    _ => true
  }
  assert_true(tampered_err)
}

///|
test "CMS and DER verification reject tampering, detached payloads, and non-minimal DER" {
  let cert1 = cms_cert1()
  let priv1 = cms_priv1()
  let cert2 = cms_cert2()
  let signed = sign_p256_attached(b"hello bdf cms", cert1, priv1)

  expect_cms_err(() => sign_p256_attached(b"hello", cert2, priv1), err => {
    err is KeyCertificateMismatch
  })
  expect_cms_err(() => verify_p256_attached(signed, []), err => {
    err is UntrustedSigner
  })

  // Tamper final signature byte.
  let bad_sig = signed.to_array()
  let last = bad_sig.length() - 1
  bad_sig[last] = (bad_sig[last].to_int() ^ 1).to_byte()
  expect_cms_err(
    () => verify_p256_attached(Bytes::from_array(bad_sig), [cert1]),
    err => err is SignatureInvalid,
  )

  // Tamper attached payload byte ('h' -> 'i' in "hello bdf cms").
  let bad_payload = signed.to_array()
  let mut payload_pos = -1
  for i = 0; i + 5 <= bad_payload.length(); i = i + 1 {
    if bad_payload[i] == b'h' &&
      bad_payload[i + 1] == b'e' &&
      bad_payload[i + 2] == b'l' &&
      bad_payload[i + 3] == b'l' &&
      bad_payload[i + 4] == b'o' {
      payload_pos = i
      break
    }
  }
  assert_true(payload_pos > 0)
  bad_payload[payload_pos] = b'i'
  expect_cms_err(
    () => verify_p256_attached(Bytes::from_array(bad_payload), [cert1]),
    err => err is SignatureInvalid,
  )

  // Trailing byte after DER, indefinite length, non-minimal length, non-minimal int.
  expect_cms_err(() => verify_p256_attached(signed + b"\x00", [cert1]), err => {
    err is InvalidDer(_)
  })
  expect_cms_err(() => verify_p256_attached(b"\x30\x80\x00\x00", [cert1]), err => {
    err is InvalidDer(_)
  })
  expect_cms_err(
    () => verify_p256_attached(b"\x30\x81\x03\x02\x01\x01", [cert1]),
    err => err is InvalidDer(_),
  )
  expect_cms_err(
    () => ignore(der_read_nonneg_integer(der_parse_exact(b"\x02\x02\x00\x01"))),
    err => err is InvalidDer(_),
  )

  // Detached CMS (encapContentInfo without eContent).
  let sha256_alg = der_sequence([der_oid(oid_sha256)])
  let detached_sd = der_sequence([
    der_integer_uint(1),
    der_set_sorted([sha256_alg]),
    der_sequence([der_oid(oid_data)]),
    der_set_sorted([]),
  ])
  let detached_ci = der_sequence([
    der_oid(oid_signed_data),
    der_tlv(b'\xa0', detached_sd),
  ])
  expect_cms_err(() => verify_p256_attached(detached_ci, [cert1]), err => {
    err is InvalidCms(_)
  })
}

///|
fn replace_cms_sig_alg(
  cms_der : Bytes,
  new_sig_alg : Bytes,
) -> Bytes raise CmsError {
  let ci = der_expect_sequence(der_parse_exact(cms_der), 1, "ContentInfo")
  let sd_wrap = der_read_children(ci[1].value, 2)
  let sd = der_expect_sequence(sd_wrap[0], 3, "SignedData")
  let signer_infos = der_expect_set(sd[sd.length() - 1], 4, "signerInfos")
  let si = der_expect_sequence(signer_infos[0], 5, "SignerInfo")
  let new_si = der_sequence([
    si[0].raw.to_owned(),
    si[1].raw.to_owned(),
    si[2].raw.to_owned(),
    si[3].raw.to_owned(),
    new_sig_alg,
    si[5].raw.to_owned(),
  ])
  let sd_items : Array[Bytes] = []
  for i in 0..<(sd.length() - 1) {
    sd_items.push(sd[i].raw.to_owned())
  }
  sd_items.push(der_set_sorted([new_si]))
  der_sequence([ci[0].raw.to_owned(), der_tlv(b'\xa0', der_sequence(sd_items))])
}

///|
test "CMS rejects non-RFC5753 signatureAlgorithm OID substitution" {
  let cert1 = cms_cert1()
  let signed = sign_p256_attached(b"hello bdf cms", cert1, cms_priv1())

  // Control: ecdsa-with-SHA256 without parameters verifies cleanly.
  let control = replace_cms_sig_alg(
    signed,
    der_sequence([der_oid(oid_ecdsa_sha256)]),
  )
  assert_eq(verify_p256_attached(control, [cert1]), b"hello bdf cms")

  // Rejected: SPKI key-type OID id-ecPublicKey (bare or with curve param) and parameterized ecdsa-with-SHA256.
  for
    bad_alg in [
      der_sequence([der_oid(oid_ec_public_key)]),
      der_sequence([der_oid(oid_ec_public_key), der_oid(oid_prime256v1)]),
      der_sequence([der_oid(oid_ecdsa_sha256), der_tlv(b'\x05', b"")]),
    ] {
    let forged = replace_cms_sig_alg(signed, bad_alg)
    expect_cms_err(() => verify_p256_attached(forged, [cert1]), err => {
      err is UnsupportedAlgorithm(_)
    })
  }
}

///|
fn rebuild_cert_with_version(
  base_cert : Bytes,
  version : Int32?,
  opt_fields : Array[Bytes],
) -> Bytes raise CmsError {
  let top = der_expect_sequence(der_parse_exact(base_cert), 1, "Certificate")
  let tbs = der_expect_sequence(top[0], 2, "tbsCertificate")
  let start = if tbs[0].tag == b'\xa0' { 1 } else { 0 }
  let tbs_items : Array[Bytes] = []
  if version is Some(v) {
    tbs_items.push(der_tlv(b'\xa0', der_integer_uint(v)))
  }
  for i in start..<(start + 6) {
    tbs_items.push(tbs[i].raw.to_owned())
  }
  for opt in opt_fields {
    tbs_items.push(opt)
  }
  der_sequence([
    der_sequence(tbs_items),
    top[1].raw.to_owned(),
    top[2].raw.to_owned(),
  ])
}

///|
test "X.509 parser enforces version-gated TBSCertificate optional fields" {
  let cert1 = cms_cert1()
  let issuer_uid = der_tlv(b'\x81', b"\x00\x01")
  let subject_uid = der_tlv(b'\x82', b"\x00\x02")
  let ext_field = der_tlv(
    b'\xa3',
    der_sequence([
      der_sequence([
        der_oid(b"\x55\x1d\x13"),
        der_octet_string(der_sequence([])),
      ]),
    ]),
  )

  // Valid v1 (omitted version), v2 (unique IDs), and v3 (unique IDs + extensions).
  let v1 = rebuild_cert_with_version(cert1, None, [])
  let v2 = rebuild_cert_with_version(cert1, Some(1), [issuer_uid, subject_uid])
  let v3 = rebuild_cert_with_version(
    cert1,
    Some(2),
    [issuer_uid, subject_uid, ext_field],
  )
  assert_eq(parse_p256_certificate(v1).public_key, parse_p256_certificate(cert1).public_key)
  assert_eq(parse_p256_certificate(v2).public_key, parse_p256_certificate(cert1).public_key)
  assert_eq(parse_p256_certificate(v3).public_key, parse_p256_certificate(cert1).public_key)

  // Reject extensions in v1 (omitted & explicit) and v2, unique IDs in v1, and empty v3 extensions.
  let empty_ext = der_tlv(b'\xa3', der_sequence([]))
  for
    invalid in [
      rebuild_cert_with_version(cert1, None, [ext_field]),
      rebuild_cert_with_version(cert1, Some(0), [ext_field]),
      rebuild_cert_with_version(cert1, None, [issuer_uid]),
      rebuild_cert_with_version(cert1, None, [subject_uid]),
      rebuild_cert_with_version(cert1, Some(1), [ext_field]),
      rebuild_cert_with_version(cert1, Some(2), [empty_ext]),
    ] {
    expect_cms_err(() => parse_p256_certificate(invalid), err => {
      err is InvalidCertificate(_)
    })
  }
}

///|
test "X.509 parser validates IMPLICIT BIT STRING unused bits on unique IDs" {
  let cert1 = cms_cert1()
  let expected_key = parse_p256_certificate(cert1).public_key

  // Valid non-zero unusedBits with zeroed trailing padding bits, and empty 0-unused BIT STRING.
  let v2_padded = rebuild_cert_with_version(
    cert1,
    Some(1),
    [der_tlv(b'\x81', b"\x03\xa8"), der_tlv(b'\x82', b"\x07\x80")],
  )
  let v3_empty_uid = rebuild_cert_with_version(
    cert1,
    Some(2),
    [der_tlv(b'\x81', b"\x00")],
  )
  assert_eq(parse_p256_certificate(v2_padded).public_key, expected_key)
  assert_eq(parse_p256_certificate(v3_empty_uid).public_key, expected_key)

  // Reject non-zero unused padding bits, non-zero unusedBits with no octets, empty value, and unusedBits > 7.
  for
    bad_uid in [
      der_tlv(b'\x81', b"\x03\x01"),
      der_tlv(b'\x82', b"\x03\x01"),
      der_tlv(b'\x81', b"\x01"),
      der_tlv(b'\x82', b"\x01"),
      der_tlv(b'\x81', b""),
      der_tlv(b'\x81', b"\x08\x00"),
    ] {
    let invalid = rebuild_cert_with_version(cert1, Some(1), [bad_uid])
    expect_cms_err(() => parse_p256_certificate(invalid), err => {
      err is InvalidCertificate(_)
    })
  }
}
