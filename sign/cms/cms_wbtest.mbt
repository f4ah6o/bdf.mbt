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

///|
fn cms_openssl_chain_root() -> Bytes {
  cms_test_hex(
    "308201773082011da00302010202144edd77bb5900085f831ee64cd48d26aace8b5524300a06082a8648ce3d04030230183116301406035504030c0d42444654657374526f6f744341301e170d3236313132323135353435385a170d3237313132323135353435385a30183116301406035504030c0d42444654657374526f6f7443413059301306072a8648ce3d020106082a8648ce3d0301070342000490d2d27e7bb7debcb45bb60cf8d25627460d4fb717bdc7f799c87b44b5ee29efce780ea942e52e5de3b5edc243270e179b9ac81897ccd67c53151928ce84a5f2a345304330120603551d130101ff040830060101ff020101300e0603551d0f0101ff040403020106301d0603551d0e0416041495e7449ba2aa2fd5f09996ce5dd32b8caefd7001300a06082a8648ce3d0403020348003045022100b2d52e6fba3dc940181f98a4b6f177370e934103d149b3b634c3a18412c3b8ce022028d08c351942d070ac6591ec3aa4c27e382e41d19a330c452bb8516a3ef1fafe",
  )
}

///|
fn cms_openssl_chain_inter() -> Bytes {
  cms_test_hex(
    "308201773082011ea00302010202145df32b02d831207824a5e298f6c8a55c0f81d1c5300a06082a8648ce3d04030230183116301406035504030c0d42444654657374526f6f744341301e170d3236313132323135353435385a170d3237313132323135353435385a30193117301506035504030c0e42444654657374496e74657243413059301306072a8648ce3d020106082a8648ce3d03010703420004aacddc446e5aeed32399281be4bf932475990ba7a7880238894afc0babefa8ccbca49efef890c87f213466c5c86b728d1650bb55291a4b9f9d7656fefc3dfa2aa345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e04160414a4f4d0fca023504377b6dfd02aa91dd27d4abda9300a06082a8648ce3d040302034700304402202791fcd7d247e82c682a35cd5d687296341f3adf67ae3d825e9ac5983f8a8f6f02201568001bb3c7b9aef02faa9713224b8904e474f66797c785a27b683f8da1f101",
  )
}

///|
fn cms_openssl_chain_leaf() -> Bytes {
  cms_test_hex(
    "308201743082011aa00302010202146988d09fb64368b5ed14cc378861a2e77c727948300a06082a8648ce3d04030230193117301506035504030c0e42444654657374496e7465724341301e170d3236313132323135353435385a170d3237313132323135353435385a301d311b301906035504030c1242444654657374436861696e5369676e65723059301306072a8648ce3d020106082a8648ce3d0301070342000404d4c2573178d03f58ed0d6447f9d53dc240f43622a7bc9330b8f70364c227903e0eed6a0e8e23041a069d7d87e69382676bed6a2e4e382f96c664db07afedd0a33c303a30090603551d1304023000300e0603551d0f0101ff040403020780301d0603551d0e0416041459d2a4729a5c4bf1b892be52a1d3c6a548d42039300a06082a8648ce3d0403020348003045022100a0e01d19c9a2e0721ed6bd337046fee2a51c1b923042e7de7a3dff122dc826bb02204338a0bea72cfd19e1952b3f0ca780610e0977072496fae1280c4f9665282bd2",
  )
}

///|
fn cms_openssl_chain_priv() -> Bytes {
  cms_test_hex(
    "a6ae6615c95b17ebb884ee5d4eec3765e8955c4fddafee71df4e875b04a3e192",
  )
}

///|
fn cms_openssl_chain_msg() -> Bytes {
  cms_test_hex(
    "3082048d06092a864886f70d010702a082047e3082047a020101310d300b0609608648016503040201301e06092a864886f70d010701a011040f68656c6c6f2062646620636861696ea08202f3308201743082011aa00302010202146988d09fb64368b5ed14cc378861a2e77c727948300a06082a8648ce3d04030230193117301506035504030c0e42444654657374496e7465724341301e170d3236313132323135353435385a170d3237313132323135353435385a301d311b301906035504030c1242444654657374436861696e5369676e65723059301306072a8648ce3d020106082a8648ce3d0301070342000404d4c2573178d03f58ed0d6447f9d53dc240f43622a7bc9330b8f70364c227903e0eed6a0e8e23041a069d7d87e69382676bed6a2e4e382f96c664db07afedd0a33c303a30090603551d1304023000300e0603551d0f0101ff040403020780301d0603551d0e0416041459d2a4729a5c4bf1b892be52a1d3c6a548d42039300a06082a8648ce3d0403020348003045022100a0e01d19c9a2e0721ed6bd337046fee2a51c1b923042e7de7a3dff122dc826bb02204338a0bea72cfd19e1952b3f0ca780610e0977072496fae1280c4f9665282bd2308201773082011ea00302010202145df32b02d831207824a5e298f6c8a55c0f81d1c5300a06082a8648ce3d04030230183116301406035504030c0d42444654657374526f6f744341301e170d3236313132323135353435385a170d3237313132323135353435385a30193117301506035504030c0e42444654657374496e74657243413059301306072a8648ce3d020106082a8648ce3d03010703420004aacddc446e5aeed32399281be4bf932475990ba7a7880238894afc0babefa8ccbca49efef890c87f213466c5c86b728d1650bb55291a4b9f9d7656fefc3dfa2aa345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e04160414a4f4d0fca023504377b6dfd02aa91dd27d4abda9300a06082a8648ce3d040302034700304402202791fcd7d247e82c682a35cd5d687296341f3adf67ae3d825e9ac5983f8a8f6f02201568001bb3c7b9aef02faa9713224b8904e474f66797c785a27b683f8da1f1013182014d30820149020101303130193117301506035504030c0e42444654657374496e746572434102146988d09fb64368b5ed14cc378861a2e77c727948300b0609608648016503040201a081ad301806092a864886f70d010903310b06092a864886f70d010701301c06092a864886f70d010905310f170d3236313132323135353435385a302f06092a864886f70d01090431220420e9b406032882fe8eccf9239dc4b8f7fa71470781fe8bfb0e6b5906569e260ad9304206092a864886f70d01090f31353033300b060960864801650304012a300b0609608648016503040116300b0609608648016503040102300a06082a864886f70d0307300a06082a8648ce3d04030204483046022100e33ef74d8b9a039d4b3c0d18548ee673cd81cb12b3f91d13069e6c9efc60124e022100c68409dc552a7828a78b747f77315ec8336c659f53d4944da76869b867566e15",
  )
}

///|
fn test_ascii_bytes(s : String) -> Bytes {
  Bytes::from_array(s.to_array().map(c => c.to_int().to_byte()))
}

///|
fn make_test_dn(cn : String) -> Bytes {
  der_sequence([
    der_set_sorted([
      der_sequence([
        der_oid(b"\x55\x04\x03"),
        der_tlv(b'\x0c', test_ascii_bytes(cn)),
      ]),
    ]),
  ])
}

///|
fn make_test_ext(
  oid : Bytes,
  value : Bytes,
  critical~ : Bool = false,
) -> Bytes {
  let items : Array[Bytes] = [der_oid(oid)]
  if critical {
    items.push(der_tlv(b'\x01', b"\xff"))
  }
  items.push(der_octet_string(value))
  der_sequence(items)
}

///|
fn make_test_ext_bc(
  ca : Bool,
  pathlen : Int32?,
  critical~ : Bool = true,
) -> Bytes {
  let bc_items : Array[Bytes] = []
  if ca {
    bc_items.push(der_tlv(b'\x01', b"\xff"))
    if pathlen is Some(limit) {
      bc_items.push(der_integer_uint(limit))
    }
  }
  make_test_ext(oid_basic_constraints, der_sequence(bc_items), critical~)
}

///|
fn make_test_ext_ku(
  dig_sig : Bool,
  content_commit : Bool,
  cert_sign : Bool,
  critical~ : Bool = true,
) -> Bytes {
  let byte = (if dig_sig { 0x80 } else { 0 }) |
    (if content_commit { 0x40 } else { 0 }) |
    (if cert_sign { 0x04 } else { 0 })
  let mut unused = 0
  if byte != 0 {
    while unused < 8 && ((byte >> unused) & 1) == 0 {
      unused += 1
    }
  } else {
    unused = 0
  }
  let bit_string = der_tlv(
    b'\x03',
    Bytes::from_array([unused.to_byte(), byte.to_byte()]),
  )
  make_test_ext(oid_key_usage, bit_string, critical~)
}

///|
fn make_test_x509_cert(
  subject_cn : String,
  subject_pub : Bytes,
  issuer_cn : String,
  issuer_priv : Bytes,
  serial : Int32,
  not_before_tag : Byte,
  not_before_str : String,
  not_after_tag : Byte,
  not_after_str : String,
  extensions : Array[Bytes],
) -> Bytes raise {
  let alg = der_sequence([der_oid(oid_ecdsa_sha256)])
  let spki = der_sequence([
    der_sequence([der_oid(oid_ec_public_key), der_oid(oid_prime256v1)]),
    der_tlv(b'\x03', b"\x00" + subject_pub),
  ])
  let validity = der_sequence([
    der_tlv(not_before_tag, test_ascii_bytes(not_before_str)),
    der_tlv(not_after_tag, test_ascii_bytes(not_after_str)),
  ])
  let tbs_items : Array[Bytes] = [
    der_tlv(b'\xa0', der_integer_uint(2)),
    der_integer_uint(serial),
    alg,
    make_test_dn(issuer_cn),
    validity,
    make_test_dn(subject_cn),
    spki,
  ]
  if !extensions.is_empty() {
    tbs_items.push(der_tlv(b'\xa3', der_sequence(extensions)))
  }
  let tbs = der_sequence(tbs_items)
  let (r, s) = @crypto.p256_ecdsa_sign(issuer_priv, tbs)
  let sig_der = der_sequence([
    der_integer_unsigned_bytes(r),
    der_integer_unsigned_bytes(s),
  ])
  der_sequence([tbs, alg, der_tlv(b'\x03', b"\x00" + sig_der)])
}

///|
fn test_priv(tag : Byte) -> Bytes {
  let arr = Array::make(32, b'\x00')
  arr[31] = tag
  Bytes::from_array(arr)
}

///|
test "OpenSSL 4.1.0 3-tier P-256 CA chain CMS verifies and encodes embedded chains" {
  let root = cms_openssl_chain_root()
  let inter = cms_openssl_chain_inter()
  let leaf = cms_openssl_chain_leaf()
  let leaf_priv = cms_openssl_chain_priv()
  let openssl_cms = cms_openssl_chain_msg()
  let now = 1795362950L

  assert_eq(
    verify_p256_attached_with_ca(openssl_cms, [root], now_unix_seconds=Some(now)),
    b"hello bdf chain",
  )
  // Negative checks against the same OpenSSL chain fixture.
  expect_cms_err(
    () => verify_p256_attached_with_ca(openssl_cms, [cms_cert1()]),
    err => err is UntrustedSigner,
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        openssl_cms,
        [root],
        now_unix_seconds=Some(1795362897L),
      ),
    err => err is CertificateNotYetValid,
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        openssl_cms,
        [root],
        now_unix_seconds=Some(1795362898L + 31536000L + 1L),
      ),
    err => err is CertificateExpired,
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        openssl_cms,
        [root],
        now_unix_seconds=Some(now),
        max_chain_depth=1,
      ),
    err => err is InvalidChain(_),
  )

  // MoonBit chain-embedding signing matches the same trust anchor verification.
  let moon_cms = sign_p256_attached_with_chain(
    b"hello bdf chain",
    leaf,
    [inter],
    leaf_priv,
  )
  assert_eq(
    verify_p256_attached_with_ca(moon_cms, [root], now_unix_seconds=Some(now)),
    b"hello bdf chain",
  )
}

///|
test "sign/cms CA verifier integrates with sign/document and caller-supplied intermediates" {
  let root_priv = test_priv(b'\x11')
  let inter_priv = test_priv(b'\x22')
  let leaf_priv = test_priv(b'\x33')
  let root_pub = @crypto.p256_public_key(root_priv)
  let inter_pub = @crypto.p256_public_key(inter_priv)
  let leaf_pub = @crypto.p256_public_key(leaf_priv)

  let root = make_test_x509_cert(
    "SynthRoot",
    root_pub,
    "SynthRoot",
    root_priv,
    1,
    b'\x17',
    "260101000000Z",
    b'\x18',
    "20550101000000Z",
    [make_test_ext_bc(true, Some(1)), make_test_ext_ku(false, false, true)],
  )
  let inter = make_test_x509_cert(
    "SynthInter",
    inter_pub,
    "SynthRoot",
    root_priv,
    2,
    b'\x17',
    "260101000000Z",
    b'\x18',
    "20550101000000Z",
    [make_test_ext_bc(true, Some(0)), make_test_ext_ku(false, false, true)],
  )
  let leaf = make_test_x509_cert(
    "SynthLeaf",
    leaf_pub,
    "SynthInter",
    inter_priv,
    3,
    b'\x17',
    "260101000000Z",
    b'\x18',
    "20550101000000Z",
    [make_test_ext_bc(false, None), make_test_ext_ku(true, false, false)],
  )

  let writer = @core.DocumentWriter::new(
    meta=Json::object({ "title": Json::string("CA Chain BDF") }),
  )
  ignore(writer.add_part("data", b"chain body"))
  writer.add_view(
    Json::object({
      "id": Json::string("plain"),
      "kind": Json::string("fixed"),
      "pages": Json::array([]),
    }),
  )
  let bdf = writer.write_single()

  // GeneralizedTime 2055-01-01T00:00:00Z = 2682374400L; test near end of 2054 and 1s past 2055.
  let near_end = 2682374399L
  let signed = @document.append_signature(
    bdf,
    sign_cms=p256_chain_signer(leaf, [inter], leaf_priv),
    verify_cms=p256_ca_verifier([root], now_unix_seconds=Some(near_end)),
    claims=Some(Json::object({ "scope": Json::string("chain") })),
  )
  let verified = @document.verify_signatures(
    signed,
    verify_cms=p256_ca_verifier([root], now_unix_seconds=Some(near_end)),
  )
  assert_eq(verified.length(), 1)
  assert_eq(
    verified[0].claims,
    Some(Json::object({ "scope": Json::string("chain") })),
  )

  let expired_doc = try {
    ignore(
      @document.verify_signatures(
        signed,
        verify_cms=p256_ca_verifier([root], now_unix_seconds=Some(2682374401L)),
      ),
    )
    false
  } catch {
    @document.VerificationProviderRejected(0) => true
    _ => false
  }
  assert_true(expired_doc)

  // Caller-supplied intermediate when CMS does not embed intermediate cert.
  let no_embed_cms = sign_p256_attached(b"no embed", leaf, leaf_priv)
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        no_embed_cms,
        [root],
        now_unix_seconds=Some(near_end),
      ),
    err => err is UntrustedSigner,
  )
  assert_eq(
    verify_p256_attached_with_ca(
      no_embed_cms,
      [root],
      intermediate_certs_der=[inter],
      now_unix_seconds=Some(near_end),
    ),
    b"no embed",
  )
}

///|
test "X.509 CA chain enforces BasicConstraints, pathlen, KeyUsage, critical extensions, and signatures" {
  let root_priv = test_priv(b'\x11')
  let inter_priv = test_priv(b'\x22')
  let leaf_priv = test_priv(b'\x33')
  let root_pub = @crypto.p256_public_key(root_priv)
  let inter_pub = @crypto.p256_public_key(inter_priv)
  let leaf_pub = @crypto.p256_public_key(leaf_priv)
  let valid_now = 1795362950L
  let nb = "260101000000Z"
  let na = "350101000000Z"

  let root_ok = make_test_x509_cert(
    "R1",
    root_pub,
    "R1",
    root_priv,
    1,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(true, Some(1)), make_test_ext_ku(false, false, true)],
  )
  let root_pathlen0 = make_test_x509_cert(
    "R1",
    root_pub,
    "R1",
    root_priv,
    1,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(true, Some(0)), make_test_ext_ku(false, false, true)],
  )
  let inter_ok = make_test_x509_cert(
    "I1",
    inter_pub,
    "R1",
    root_priv,
    2,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(true, Some(0)), make_test_ext_ku(false, false, true)],
  )
  let inter_expired = make_test_x509_cert(
    "I1",
    inter_pub,
    "R1",
    root_priv,
    2,
    b'\x17',
    "250101000000Z",
    b'\x17',
    "251231235959Z",
    [make_test_ext_bc(true, Some(0)), make_test_ext_ku(false, false, true)],
  )
  let inter_non_ca = make_test_x509_cert(
    "I1",
    inter_pub,
    "R1",
    root_priv,
    2,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(false, None), make_test_ext_ku(false, false, true)],
  )
  let inter_no_cert_sign_ku = make_test_x509_cert(
    "I1",
    inter_pub,
    "R1",
    root_priv,
    2,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(true, Some(0)), make_test_ext_ku(true, false, false)],
  )
  let unknown_crit_ext = make_test_ext(
    b"\x2a\x03\x04\x05",
    b"\x05\x00",
    critical=true,
  )
  let unknown_noncrit_ext = make_test_ext(
    b"\x2a\x03\x04\x05",
    b"\x05\x00",
    critical=false,
  )
  let inter_crit_unknown = make_test_x509_cert(
    "I1",
    inter_pub,
    "R1",
    root_priv,
    2,
    b'\x17',
    nb,
    b'\x17',
    na,
    [
      make_test_ext_bc(true, Some(0)),
      make_test_ext_ku(false, false, true),
      unknown_crit_ext,
    ],
  )
  let leaf_ok = make_test_x509_cert(
    "L1",
    leaf_pub,
    "I1",
    inter_priv,
    3,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(false, None), make_test_ext_ku(false, true, false)],
  )
  let leaf_direct = make_test_x509_cert(
    "L1D",
    leaf_pub,
    "R1",
    root_priv,
    4,
    b'\x17',
    nb,
    b'\x17',
    na,
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      unknown_noncrit_ext,
    ],
  )
  let leaf_bad_ku = make_test_x509_cert(
    "L1",
    leaf_pub,
    "I1",
    inter_priv,
    5,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(false, None), make_test_ext_ku(false, false, true)],
  )
  let leaf_crit_unknown = make_test_x509_cert(
    "L1",
    leaf_pub,
    "I1",
    inter_priv,
    6,
    b'\x17',
    nb,
    b'\x17',
    na,
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      unknown_crit_ext,
    ],
  )

  let cms_ok = sign_p256_attached_with_chain(
    b"policy test",
    leaf_ok,
    [inter_ok],
    leaf_priv,
  )
  assert_eq(
    verify_p256_attached_with_ca(
      cms_ok,
      [root_ok],
      now_unix_seconds=Some(valid_now),
    ),
    b"policy test",
  )

  // pathLenConstraint=0 rejects 3-tier chain, accepts 2-tier direct leaf.
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_ok,
        [root_pathlen0],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is InvalidChain(_),
  )
  let cms_direct = sign_p256_attached(b"direct", leaf_direct, leaf_priv)
  assert_eq(
    verify_p256_attached_with_ca(
      cms_direct,
      [root_pathlen0],
      now_unix_seconds=Some(valid_now),
    ),
    b"direct",
  )

  // Expired / non-CA / KeyUsage / critical-ext intermediate checks.
  for
    pair in [
      (inter_expired, "expired"),
      (inter_non_ca, "non-ca"),
      (inter_no_cert_sign_ku, "bad-ku"),
      (inter_crit_unknown, "crit"),
    ] {
    let cms_bad_inter = sign_p256_attached_with_chain(
      b"policy test",
      leaf_ok,
      [pair.0],
      leaf_priv,
    )
    expect_cms_err(
      () =>
        verify_p256_attached_with_ca(
          cms_bad_inter,
          [root_ok],
          now_unix_seconds=Some(valid_now),
        ),
      err =>
        if pair.1 == "expired" {
          err is CertificateExpired
        } else {
          err is InvalidChain(_)
        },
    )
  }

  // Leaf KeyUsage & critical unknown extension checks.
  let cms_bad_leaf_ku = sign_p256_attached_with_chain(
    b"policy test",
    leaf_bad_ku,
    [inter_ok],
    leaf_priv,
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_bad_leaf_ku,
        [root_ok],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is InvalidChain(_),
  )
  let cms_crit_leaf = sign_p256_attached_with_chain(
    b"policy test",
    leaf_crit_unknown,
    [inter_ok],
    leaf_priv,
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_crit_leaf,
        [root_ok],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is InvalidChain(_),
  )

  // Tampered intermediate signature byte fails verification.
  let inter_tampered = inter_ok.to_array()
  let last = inter_tampered.length() - 1
  inter_tampered[last] = (inter_tampered[last].to_int() ^ 1).to_byte()
  let cms_forged_inter = sign_p256_attached_with_chain(
    b"policy test",
    leaf_ok,
    [Bytes::from_array(inter_tampered)],
    leaf_priv,
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_forged_inter,
        [root_ok],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is InvalidChain(_),
  )

  // Direct trust-anchor leaf succeeds without requiring BasicConstraints cA=TRUE on self-signed leaf.
  assert_eq(
    verify_p256_attached_with_ca(
      cms_direct,
      [leaf_direct],
      now_unix_seconds=Some(valid_now),
    ),
    b"direct",
  )

  // Duplicate/non-canonical critical=FALSE and out-of-range dates reject cleanly.
  let bad_date_cert = make_test_x509_cert(
    "BadDate",
    leaf_pub,
    "BadDate",
    leaf_priv,
    7,
    b'\x17',
    "260230000000Z",
    b'\x17',
    "270101000000Z",
    [],
  )
  expect_cms_err(
    () => ignore(parse_p256_certificate(bad_date_cert)),
    err => err is InvalidCertificate(_),
  )
  let dup_ext_cert = make_test_x509_cert(
    "DupExt",
    leaf_pub,
    "DupExt",
    leaf_priv,
    8,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(false, None), make_test_ext_bc(false, None)],
  )
  expect_cms_err(
    () => ignore(parse_p256_certificate(dup_ext_cert)),
    err => err is InvalidCertificate(_),
  )
}

///|
fn replace_cms_certificates(
  cms_der : Bytes,
  certs_der : Array[Bytes],
) -> Bytes raise CmsError {
  let root = der_parse_exact(cms_der)
  let content_info = der_expect_sequence(root, 1, "ContentInfo")
  let sd_elems = der_read_children(content_info[1].value, 2)
  let sd = der_expect_sequence(sd_elems[0], 3, "SignedData")
  if sd.length() < 4 {
    raise InvalidCms("incomplete SignedData")
  }
  let rebuilt : Array[Bytes] = [
    sd[0].raw.to_owned(),
    sd[1].raw.to_owned(),
    sd[2].raw.to_owned(),
    der_tlv(b'\xa0', der_set_body_sorted(certs_der)),
  ]
  for i in 3..<(sd.length() - 1) {
    if sd[i].tag == b'\xa1' {
      rebuilt.push(sd[i].raw.to_owned())
    }
  }
  rebuilt.push(sd[sd.length() - 1].raw.to_owned())
  der_sequence([der_oid(oid_signed_data), der_tlv(b'\xa0', der_sequence(rebuilt))])
}

///|
test "pinned verifier allows >16 embedded certs while CA verifier enforces 16-cert cap" {
  let root = cms_openssl_chain_root()
  let inter = cms_openssl_chain_inter()
  let leaf = cms_openssl_chain_leaf()
  let leaf_priv = cms_openssl_chain_priv()
  let valid_now = 1795362950L
  let extra_priv = test_priv(b'\x44')
  let extra_pub = @crypto.p256_public_key(extra_priv)
  let extras : Array[Bytes] = []
  for i in 0..<15 {
    extras.push(
      make_test_x509_cert(
        "Extra" + i.to_string(),
        extra_pub,
        "ExtraCA",
        extra_priv,
        100 + i,
        b'\x17',
        "260101000000Z",
        b'\x17',
        "350101000000Z",
        [],
      ),
    )
  }

  let base_cms = sign_p256_attached(b"many embedded certs", leaf, leaf_priv)
  let certs_16 : Array[Bytes] = [leaf, inter]
  for i in 0..<14 {
    certs_16.push(extras[i])
  }
  let cms_16 = replace_cms_certificates(base_cms, certs_16)
  assert_eq(verify_p256_attached(cms_16, [leaf]), b"many embedded certs")
  assert_eq(
    verify_p256_attached_with_ca(cms_16, [root], now_unix_seconds=Some(valid_now)),
    b"many embedded certs",
  )

  let certs_17 : Array[Bytes] = [leaf, inter]
  for extra in extras {
    certs_17.push(extra)
  }
  let cms_17 = replace_cms_certificates(base_cms, certs_17)
  assert_eq(verify_p256_attached(cms_17, [leaf]), b"many embedded certs")
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_17,
        [root],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is InvalidCms(_),
  )
}

///|
test "CMS signing enforces DerMaxBytes on full ContentInfo for sign -> verify round-trip" {
  let root = cms_openssl_chain_root()
  let inter = cms_openssl_chain_inter()
  let leaf = cms_openssl_chain_leaf()
  let leaf_priv = cms_openssl_chain_priv()
  let valid_now = 1795362950L

  // Payload > 65535 already triggers 3-byte DER lengths (83 xx yy zz) matching ~1 MiB.
  let probe = Bytes::make(70_000, b'\x41')
  let single_overhead = sign_p256_attached(probe, leaf, leaf_priv).length() -
    70_000
  let chain_overhead = sign_p256_attached_with_chain(
      probe,
      leaf,
      [inter],
      leaf_priv,
    ).length() -
    70_000

  let single_ok_payload = Bytes::make(DerMaxBytes - single_overhead - 4, b'\x41')
  let cms_single_ok = sign_p256_attached(single_ok_payload, leaf, leaf_priv)
  assert_true(cms_single_ok.length() <= DerMaxBytes)
  assert_eq(verify_p256_attached(cms_single_ok, [leaf]), single_ok_payload)
  expect_cms_err(
    () =>
      sign_p256_attached_with_chain(
        single_ok_payload,
        leaf,
        [inter],
        leaf_priv,
      ),
    err => err is InvalidCms(_),
  )

  let chain_ok_payload = Bytes::make(DerMaxBytes - chain_overhead - 4, b'\x42')
  let cms_chain_ok = sign_p256_attached_with_chain(
    chain_ok_payload,
    leaf,
    [inter],
    leaf_priv,
  )
  assert_true(cms_chain_ok.length() <= DerMaxBytes)
  assert_eq(
    verify_p256_attached_with_ca(
      cms_chain_ok,
      [root],
      now_unix_seconds=Some(valid_now),
    ),
    chain_ok_payload,
  )

  let chain_over_payload = Bytes::make(DerMaxBytes - chain_overhead + 4, b'\x42')
  expect_cms_err(
    () =>
      sign_p256_attached_with_chain(
        chain_over_payload,
        leaf,
        [inter],
        leaf_priv,
      ),
    err => err is InvalidCms(_),
  )
  let single_over_payload = Bytes::make(
    DerMaxBytes - single_overhead + 4,
    b'\x41',
  )
  expect_cms_err(
    () => sign_p256_attached(single_over_payload, leaf, leaf_priv),
    err => err is InvalidCms(_),
  )

  let near_limit_payload = Bytes::make(DerMaxBytes - 100, b'\x43')
  expect_cms_err(
    () => sign_p256_attached(near_limit_payload, leaf, leaf_priv),
    err => err is InvalidCms(_),
  )
  expect_cms_err(
    () =>
      sign_p256_attached_with_chain(
        near_limit_payload,
        leaf,
        [inter],
        leaf_priv,
      ),
    err => err is InvalidCms(_),
  )
}

///|
fn cms_openssl_crl_root() -> Bytes {
  cms_test_hex(
    "3082019230820139a0030201020214321223689c707cb4fbed1ea6b234d492a2451912300a06082a8648ce3d04030230173115301306035504030c0c4244462043524c20526f6f74301e170d3236313132333035333030365a170d3336313132303035333030365a30173115301306035504030c0c4244462043524c20526f6f743059301306072a8648ce3d020106082a8648ce3d03010703420004929c3e1c6ab9a20ddd5473daba6fc2a91fcd24e6107bfb6775cca58b4015071d015d97478b59f03a287d5d6f657fe9a3b013892045d2736cd192e595a5222b32a3633061300f0603551d130101ff040530030101ff300e0603551d0f0101ff040403020106301d0603551d0e041604149e06004835ba8885117fe634bda9b3761bfd0df7301f0603551d230418301680149e06004835ba8885117fe634bda9b3761bfd0df7300a06082a8648ce3d0403020347003044022075376659d8c50d7db41f484d5de846c6f1a375a3beb43c8f84b75dab6f9cee28022047cc69ef7ba723e4d819bb3de98bbc982588bd7333ba46aa439a4450a2c0d321",
  )
}

///|
fn cms_openssl_crl_inter() -> Bytes {
  cms_test_hex(
    "308201843082012aa003020102020101300a06082a8648ce3d04030230173115301306035504030c0c4244462043524c20526f6f74301e170d3236313132333035333030365a170d3331313132323035333030365a30183116301406035504030c0d4244462043524c20496e7465723059301306072a8648ce3d020106082a8648ce3d03010703420004ecf71bd042ee8a903033b1a82743098827c905c5c9f3c8adafc27a62a5d411b75d0a52c0ba3097f067f5056476fc5909df578ebe157e80783d1949d6f676b866a366306430120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e041604141999c40472b1aedf53f6d00d3000f42ee41e1bda301f0603551d230418301680149e06004835ba8885117fe634bda9b3761bfd0df7300a06082a8648ce3d040302034800304502201def1a24e5e5f324545adeb811b1764c151d8cfabcd1c6f9cb43dcb35075407c022100ecbe62fc603ba61280f481bd7ad968102c52da42058bb30066fd1ff7d5de5a93",
  )
}

///|
fn cms_openssl_crl_leaf() -> Bytes {
  cms_test_hex(
    "3082019330820139a003020102020101300a06082a8648ce3d04030230183116301406035504030c0d4244462043524c20496e746572301e170d3236313132333035333030365a170d3237313132333035333030365a30173115301306035504030c0c4244462043524c204c6561663059301306072a8648ce3d020106082a8648ce3d03010703420004608c6c77b4deb6aafb32994bb79b65446799824a1fd83b592ae9e30d00a3145d38ee3079c84dac10472ee971bedcab99eeb025cb3e943b60261a5fc10f4974faa3753073300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e041604143f5937287396f2ce239365bf6992bb78fac140bb301f0603551d230418301680141999c40472b1aedf53f6d00d3000f42ee41e1bda300a06082a8648ce3d04030203480030450220507ffa71494c65a03b06415ddb794578cd87179e0409882283aef27225e47f1a022100cd983c53c649519d13c531bb194d012f2b1bf1a20d4b93d5321a46010729a4f0",
  )
}

///|
fn cms_openssl_crl_leaf_priv() -> Bytes {
  cms_test_hex(
    "55d5d74a559fcfee0206b0496f0fc1df4c0d26a1477b729cb8ef57717b5fe288",
  )
}

///|
fn cms_openssl_crl_cms() -> Bytes {
  cms_test_hex(
    "3082045f06092a864886f70d010702a08204503082044c020101310d300b0609608648016503040201302006092a864886f70d010701a013041168656c6c6f206264662063726c20656b75a082031f308201843082012aa003020102020101300a06082a8648ce3d04030230173115301306035504030c0c4244462043524c20526f6f74301e170d3236313132333035333030365a170d3331313132323035333030365a30183116301406035504030c0d4244462043524c20496e7465723059301306072a8648ce3d020106082a8648ce3d03010703420004ecf71bd042ee8a903033b1a82743098827c905c5c9f3c8adafc27a62a5d411b75d0a52c0ba3097f067f5056476fc5909df578ebe157e80783d1949d6f676b866a366306430120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e041604141999c40472b1aedf53f6d00d3000f42ee41e1bda301f0603551d230418301680149e06004835ba8885117fe634bda9b3761bfd0df7300a06082a8648ce3d040302034800304502201def1a24e5e5f324545adeb811b1764c151d8cfabcd1c6f9cb43dcb35075407c022100ecbe62fc603ba61280f481bd7ad968102c52da42058bb30066fd1ff7d5de5a933082019330820139a003020102020101300a06082a8648ce3d04030230183116301406035504030c0d4244462043524c20496e746572301e170d3236313132333035333030365a170d3237313132333035333030365a30173115301306035504030c0c4244462043524c204c6561663059301306072a8648ce3d020106082a8648ce3d03010703420004608c6c77b4deb6aafb32994bb79b65446799824a1fd83b592ae9e30d00a3145d38ee3079c84dac10472ee971bedcab99eeb025cb3e943b60261a5fc10f4974faa3753073300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e041604143f5937287396f2ce239365bf6992bb78fac140bb301f0603551d230418301680141999c40472b1aedf53f6d00d3000f42ee41e1bda300a06082a8648ce3d04030203480030450220507ffa71494c65a03b06415ddb794578cd87179e0409882283aef27225e47f1a022100cd983c53c649519d13c531bb194d012f2b1bf1a20d4b93d5321a46010729a4f03181f23081ef020101301d30183116301406035504030c0d4244462043524c20496e746572020101300b0609608648016503040201a069301806092a864886f70d010903310b06092a864886f70d010701301c06092a864886f70d010905310f170d3236313132333035333030365a302f06092a864886f70d010904312204203c1e7509a9f6ce6414c57778fc8ec4162a3cf21c4d9e8e87602ba920ef5c1cf9300a06082a8648ce3d04030204473045022030b9d16b9dd89cd104ef82e52b5f3203157a37577aa1be8688389c012cf1594b02210083bf20cb9a1b1f71894587289244ea9709e4990acf6a72c202f22c62069ed53d",
  )
}

///|
fn cms_openssl_root_crl_clean() -> Bytes {
  cms_test_hex(
    "3081cf3077020101300a06082a8648ce3d04030230173115301306035504030c0c4244462043524c20526f6f74170d3236313132333035333030365a170d3237313132333035333030365aa02f302d301f0603551d230418301680149e06004835ba8885117fe634bda9b3761bfd0df7300a0603551d140403020101300a06082a8648ce3d040302034800304502206dc6051277485bd49829b0beacc3eef8bc4b7ea26b0b095bb4ebf08bd4fbff9f022100955702cbeedf42f1fa50ced5c8c72b601235b44e7c99355b531330272891dbb2",
  )
}

///|
fn cms_openssl_root_crl_rev_inter() -> Bytes {
  cms_test_hex(
    "3081e730818d020101300a06082a8648ce3d04030230173115301306035504030c0c4244462043524c20526f6f74170d3236313132333035333030365a170d3237313132333035333030365a30143012020101170d3236313132333035333030365aa02f302d301f0603551d230418301680149e06004835ba8885117fe634bda9b3761bfd0df7300a0603551d140403020102300a06082a8648ce3d0403020349003046022100f00b39a79d518fb26f41635fa5523ed68f9ca0c74b95b55ac3f1cd46afa5dd4a02210089d638587f8cd58794435cf18076cf13efa55094f7cbc22a69419ea83cec5a97",
  )
}

///|
fn cms_openssl_inter_crl_clean() -> Bytes {
  cms_test_hex(
    "3081d03078020101300a06082a8648ce3d04030230183116301406035504030c0d4244462043524c20496e746572170d3236313132333035333030365a170d3237313132333035333030365aa02f302d301f0603551d230418301680141999c40472b1aedf53f6d00d3000f42ee41e1bda300a0603551d140403020101300a06082a8648ce3d0403020348003045022078e13ebf68b100e3b14c49820310f78f83a0026de2145ed414bb9dbdacfa5268022100914bd4cb6953c05b275c294f9529b926f1d8cfd679b02e14e598309f74e14518",
  )
}

///|
fn cms_openssl_inter_crl_rev_leaf() -> Bytes {
  cms_test_hex(
    "3081e830818e020101300a06082a8648ce3d04030230183116301406035504030c0d4244462043524c20496e746572170d3236313132333035333030365a170d3237313132333035333030365a30143012020101170d3236313132333035333030365aa02f302d301f0603551d230418301680141999c40472b1aedf53f6d00d3000f42ee41e1bda300a0603551d140403020102300a06082a8648ce3d040302034900304602210083e3055420148b5c50983ee32dabc76c7c32b249a6e64b30ebc58c4fafbfc559022100eaf9dbfcbd325eeac45c43e357eb0dbe109ee2288fbecf81c20d5d0bb9c2b192",
  )
}

///|
fn make_test_ext_eku(
  oids : Array[Bytes],
  critical~ : Bool = false,
) -> Bytes {
  make_test_ext(
    oid_ext_key_usage,
    der_sequence(oids.map(der_oid)),
    critical~,
  )
}

///|
fn make_test_crl(
  issuer_cn : String,
  issuer_priv : Bytes,
  version~ : Int32? = Some(1),
  this_update_tag : Byte,
  this_update_str : String,
  next_update~ : (Byte, String)? = None,
  revoked~ : Array[(Int32, Byte, String, Array[Bytes])]? = None,
  crl_extensions~ : Array[Bytes] = [],
) -> Bytes raise {
  let alg = der_sequence([der_oid(oid_ecdsa_sha256)])
  let tbs_items : Array[Bytes] = []
  if version is Some(v) {
    tbs_items.push(der_integer_uint(v))
  }
  tbs_items.push(alg)
  tbs_items.push(make_test_dn(issuer_cn))
  tbs_items.push(der_tlv(this_update_tag, test_ascii_bytes(this_update_str)))
  if next_update is Some(pair) {
    tbs_items.push(der_tlv(pair.0, test_ascii_bytes(pair.1)))
  }
  if revoked is Some(entries) {
    let encoded_entries : Array[Bytes] = []
    for entry in entries {
      let fields : Array[Bytes] = [
        der_integer_uint(entry.0),
        der_tlv(entry.1, test_ascii_bytes(entry.2)),
      ]
      if !entry.3.is_empty() {
        fields.push(der_sequence(entry.3))
      }
      encoded_entries.push(der_sequence(fields))
    }
    tbs_items.push(der_sequence(encoded_entries))
  }
  if !crl_extensions.is_empty() {
    tbs_items.push(der_tlv(b'\xa0', der_sequence(crl_extensions)))
  }
  let tbs = der_sequence(tbs_items)
  let (r, s) = @crypto.p256_ecdsa_sign(issuer_priv, tbs)
  let sig_der = der_sequence([
    der_integer_unsigned_bytes(r),
    der_integer_unsigned_bytes(s),
  ])
  der_sequence([tbs, alg, der_tlv(b'\x03', b"\x00" + sig_der)])
}

///|
fn replace_cms_crls(
  cms_der : Bytes,
  crls_der : Array[Bytes],
) -> Bytes raise CmsError {
  let root = der_parse_exact(cms_der)
  let content_info = der_expect_sequence(root, 1, "ContentInfo")
  let sd_elems = der_read_children(content_info[1].value, 2)
  let sd = der_expect_sequence(sd_elems[0], 3, "SignedData")
  if sd.length() < 4 {
    raise InvalidCms("incomplete SignedData")
  }
  let rebuilt : Array[Bytes] = [
    sd[0].raw.to_owned(),
    sd[1].raw.to_owned(),
    sd[2].raw.to_owned(),
  ]
  for i in 3..<(sd.length() - 1) {
    if sd[i].tag == b'\xa0' {
      rebuilt.push(sd[i].raw.to_owned())
    }
  }
  if !crls_der.is_empty() {
    rebuilt.push(der_tlv(b'\xa1', der_concat(crls_der)))
  }
  rebuilt.push(sd[sd.length() - 1].raw.to_owned())
  der_sequence([der_oid(oid_signed_data), der_tlv(b'\xa0', der_sequence(rebuilt))])
}

///|
test "OpenSSL 4.1.0 CRL revocation and EKU enforcement" {
  let root = cms_openssl_crl_root()
  let inter = cms_openssl_crl_inter()
  let leaf = cms_openssl_crl_leaf()
  let leaf_priv = cms_openssl_crl_leaf_priv()
  let cms = cms_openssl_crl_cms()
  let root_crl_clean = cms_openssl_root_crl_clean()
  let root_crl_rev_inter = cms_openssl_root_crl_rev_inter()
  let inter_crl_clean = cms_openssl_inter_crl_clean()
  let inter_crl_rev_leaf = cms_openssl_inter_crl_rev_leaf()
  let valid_now = 1795411821L

  assert_eq(
    verify_p256_attached_with_ca(
      cms,
      [root],
      crls_der=[root_crl_clean, inter_crl_clean],
      now_unix_seconds=Some(valid_now),
      require_crl=true,
      required_eku_oids=[oid_eku_email_protection],
    ),
    b"hello bdf crl eku",
  )

  let writer = @core.DocumentWriter::new(
    meta=Json::object({ "title": Json::string("Signed CRL EKU BDF") }),
  )
  ignore(writer.add_part("data", b"crl eku payload"))
  writer.add_view(
    Json::object({
      "id": Json::string("plain"),
      "kind": Json::string("fixed"),
      "pages": Json::array([]),
    }),
  )
  let bdf_doc = writer.write_single()
  let signed = @document.append_signature(
    bdf_doc,
    sign_cms=p256_chain_signer(leaf, [inter], leaf_priv),
    verify_cms=p256_ca_verifier(
      [root],
      crls_der=[root_crl_clean, inter_crl_clean],
      now_unix_seconds=Some(valid_now),
      require_crl=true,
      required_eku_oids=[oid_eku_email_protection],
    ),
  )
  let verified = @document.verify_signatures(
    signed,
    verify_cms=p256_ca_verifier(
      [root],
      crls_der=[root_crl_clean, inter_crl_clean],
      now_unix_seconds=Some(valid_now),
      require_crl=true,
      required_eku_oids=[oid_eku_email_protection],
    ),
  )
  assert_eq(verified.length(), 1)

  for rev_crls in [
    [root_crl_clean, inter_crl_rev_leaf],
    [root_crl_rev_inter, inter_crl_clean],
  ] {
    expect_cms_err(
      () =>
        verify_p256_attached_with_ca(
          cms,
          [root],
          crls_der=rev_crls,
          now_unix_seconds=Some(valid_now),
          require_crl=false,
        ),
      err => err is CertificateRevoked,
    )
    expect_cms_err(
      () =>
        verify_p256_attached_with_ca(
          cms,
          [root],
          crls_der=rev_crls,
          now_unix_seconds=Some(valid_now),
          require_crl=true,
        ),
      err => err is CertificateRevoked,
    )
  }

  // Embedded [1] crls in CMS SignedData also trigger revocation without caller crls_der.
  let cms_with_rev_leaf = replace_cms_crls(cms, [inter_crl_rev_leaf])
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_with_rev_leaf,
        [root],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is CertificateRevoked,
  )

  // Mismatched EKU purpose rejects.
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms,
        [root],
        crls_der=[root_crl_clean, inter_crl_clean],
        now_unix_seconds=Some(valid_now),
        required_eku_oids=[oid_eku_code_signing],
      ),
    err => err is InvalidChain(_),
  )

  // require_crl=true rejects when no CRL is supplied or intermediate CRL is missing.
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms,
        [root],
        now_unix_seconds=Some(valid_now),
        require_crl=true,
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms,
        [root],
        crls_der=[root_crl_clean],
        now_unix_seconds=Some(valid_now),
        require_crl=true,
      ),
    err => err is InvalidChain(_),
  )
}

///|
test "X.509 ExtendedKeyUsage chain narrowing, critical EKU, and absent-EKU semantics" {
  let root_priv = test_priv(b'\x11')
  let inter_priv = test_priv(b'\x22')
  let leaf_priv = test_priv(b'\x33')
  let root_pub = @crypto.p256_public_key(root_priv)
  let inter_pub = @crypto.p256_public_key(inter_priv)
  let leaf_pub = @crypto.p256_public_key(leaf_priv)
  let nb = "260101000000Z"
  let na = "350101000000Z"
  let valid_now = 1795411821L

  let root_no_eku = make_test_x509_cert(
    "R-EKU",
    root_pub,
    "R-EKU",
    root_priv,
    1,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(true, None), make_test_ext_ku(false, false, true)],
  )
  let inter_doc_only = make_test_x509_cert(
    "I-Doc",
    inter_pub,
    "R-EKU",
    root_priv,
    2,
    b'\x17',
    nb,
    b'\x17',
    na,
    [
      make_test_ext_bc(true, Some(0)),
      make_test_ext_ku(false, false, true),
      make_test_ext_eku([oid_eku_document_signing]),
    ],
  )
  let inter_any_eku = make_test_x509_cert(
    "I-Any",
    inter_pub,
    "R-EKU",
    root_priv,
    3,
    b'\x17',
    nb,
    b'\x17',
    na,
    [
      make_test_ext_bc(true, Some(0)),
      make_test_ext_ku(false, false, true),
      make_test_ext_eku([oid_eku_any]),
    ],
  )
  let leaf_crit_doc = make_test_x509_cert(
    "L-CritDoc",
    leaf_pub,
    "I-Doc",
    inter_priv,
    4,
    b'\x17',
    nb,
    b'\x17',
    na,
    [
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_document_signing], critical=true),
    ],
  )
  let leaf_both = make_test_x509_cert(
    "L-Both",
    leaf_pub,
    "I-Doc",
    inter_priv,
    5,
    b'\x17',
    nb,
    b'\x17',
    na,
    [
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_email_protection, oid_eku_document_signing]),
    ],
  )
  let leaf_email_only = make_test_x509_cert(
    "L-Email",
    leaf_pub,
    "I-Doc",
    inter_priv,
    6,
    b'\x17',
    nb,
    b'\x17',
    na,
    [
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_email_protection]),
    ],
  )
  let leaf_no_eku = make_test_x509_cert(
    "L-NoEku",
    leaf_pub,
    "I-Any",
    inter_priv,
    7,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_ku(true, false, false)],
  )
  let leaf_any_eku = make_test_x509_cert(
    "L-Any",
    leaf_pub,
    "I-Doc",
    inter_priv,
    8,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_ku(true, false, false), make_test_ext_eku([oid_eku_any])],
  )

  // Critical matching EKU succeeds; mismatched purpose rejects.
  let cms_crit = sign_p256_attached_with_chain(
    b"crit eku",
    leaf_crit_doc,
    [inter_doc_only],
    leaf_priv,
  )
  assert_eq(
    verify_p256_attached_with_ca(
      cms_crit,
      [root_no_eku],
      now_unix_seconds=Some(valid_now),
      required_eku_oids=[oid_eku_document_signing],
    ),
    b"crit eku",
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_crit,
        [root_no_eku],
        now_unix_seconds=Some(valid_now),
        required_eku_oids=[oid_eku_email_protection],
      ),
    err => err is InvalidChain(_),
  )

  // Multi-OID narrowing: leaf={email, doc}, inter={doc} -> doc survives.
  let cms_both = sign_p256_attached_with_chain(
    b"both eku",
    leaf_both,
    [inter_doc_only],
    leaf_priv,
  )
  assert_eq(
    verify_p256_attached_with_ca(
      cms_both,
      [root_no_eku],
      now_unix_seconds=Some(valid_now),
      required_eku_oids=[oid_eku_email_protection, oid_eku_document_signing],
    ),
    b"both eku",
  )

  // Disjoint EKU: leaf={email}, inter={doc} -> fails even when caller accepts either.
  let cms_disjoint = sign_p256_attached_with_chain(
    b"disjoint eku",
    leaf_email_only,
    [inter_doc_only],
    leaf_priv,
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_disjoint,
        [root_no_eku],
        now_unix_seconds=Some(valid_now),
        required_eku_oids=[oid_eku_email_protection, oid_eku_document_signing],
      ),
    err => err is InvalidChain(_),
  )

  // Absent EKU & anyExtendedKeyUsage satisfy required purposes.
  let cms_no_eku = sign_p256_attached_with_chain(
    b"no eku",
    leaf_no_eku,
    [inter_any_eku],
    leaf_priv,
  )
  assert_eq(
    verify_p256_attached_with_ca(
      cms_no_eku,
      [root_no_eku],
      now_unix_seconds=Some(valid_now),
      required_eku_oids=[oid_eku_time_stamping],
    ),
    b"no eku",
  )
  let cms_any_leaf = sign_p256_attached_with_chain(
    b"any eku",
    leaf_any_eku,
    [inter_doc_only],
    leaf_priv,
  )
  assert_eq(
    verify_p256_attached_with_ca(
      cms_any_leaf,
      [root_no_eku],
      now_unix_seconds=Some(valid_now),
      required_eku_oids=[oid_eku_document_signing],
    ),
    b"any eku",
  )

  // Direct trust-anchor leaf still enforces EKU.
  assert_eq(
    verify_p256_attached_with_ca(
      cms_crit,
      [leaf_crit_doc],
      now_unix_seconds=Some(valid_now),
      required_eku_oids=[oid_eku_document_signing],
    ),
    b"crit eku",
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_crit,
        [leaf_crit_doc],
        now_unix_seconds=Some(valid_now),
        required_eku_oids=[oid_eku_code_signing],
      ),
    err => err is InvalidChain(_),
  )

  // Empty required_eku_oids element and empty X.509 ExtKeyUsage extension both reject.
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_crit,
        [root_no_eku],
        required_eku_oids=[b""],
      ),
    err => err is InvalidChain(_),
  )
  let bad_empty_eku_cert = make_test_x509_cert(
    "L-EmptyEku",
    leaf_pub,
    "L-EmptyEku",
    leaf_priv,
    9,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext(oid_ext_key_usage, der_sequence([]))],
  )
  expect_cms_err(
    () => ignore(parse_p256_certificate(bad_empty_eku_cert)),
    err => err is InvalidCertificate(_),
  )
}

///|
test "X.509 CRL fail-closed security, time/signature/cRLSign, unsupported extensions, and CMS cap" {
  let root_priv = test_priv(b'\x11')
  let inter_priv = test_priv(b'\x22')
  let leaf_priv = test_priv(b'\x33')
  let root_pub = @crypto.p256_public_key(root_priv)
  let inter_pub = @crypto.p256_public_key(inter_priv)
  let leaf_pub = @crypto.p256_public_key(leaf_priv)
  let nb = "260101000000Z"
  let na = "350101000000Z"
  let valid_now = 1795411821L

  // Root/Inter KeyUsage bit 5 (keyCertSign) + bit 6 (cRLSign) = 0x06.
  let ku_cert_and_crl = make_test_ext(
    oid_key_usage,
    der_tlv(b'\x03', b"\x01\x06"),
    critical=true,
  )
  let root_ca = make_test_x509_cert(
    "R-CRL",
    root_pub,
    "R-CRL",
    root_priv,
    1,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(true, None), ku_cert_and_crl],
  )
  let inter_ca = make_test_x509_cert(
    "I-CRL",
    inter_pub,
    "R-CRL",
    root_priv,
    2,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(true, Some(0)), ku_cert_and_crl],
  )
  let inter_no_crlsign = make_test_x509_cert(
    "I-NoCrlSign",
    inter_pub,
    "R-CRL",
    root_priv,
    3,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_bc(true, Some(0)), make_test_ext_ku(false, false, true)],
  )
  let leaf = make_test_x509_cert(
    "L-CRL",
    leaf_pub,
    "I-CRL",
    inter_priv,
    10,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_ku(true, false, false)],
  )
  let leaf_under_no_crlsign = make_test_x509_cert(
    "L-NoCrl",
    leaf_pub,
    "I-NoCrlSign",
    inter_priv,
    11,
    b'\x17',
    nb,
    b'\x17',
    na,
    [make_test_ext_ku(true, false, false)],
  )

  let cms_ok = sign_p256_attached_with_chain(
    b"crl boundary",
    leaf,
    [inter_ca],
    leaf_priv,
  )
  let inter_crl_clean = make_test_crl(
    "I-CRL",
    inter_priv,
    b'\x17',
    nb,
    next_update=Some((b'\x17', na)),
    crl_extensions=[make_test_ext(oid_crl_number, der_integer_uint(1))],
  )
  let inter_crl_revoking = make_test_crl(
    "I-CRL",
    inter_priv,
    b'\x17',
    nb,
    next_update=Some((b'\x17', na)),
    revoked=Some([(10, b'\x17', nb, [])]),
    crl_extensions=[make_test_ext(oid_crl_number, der_integer_uint(2))],
  )

  // Clean CRL succeeds; adding second CRL that revokes still fails with CertificateRevoked.
  assert_eq(
    verify_p256_attached_with_ca(
      cms_ok,
      [root_ca],
      crls_der=[inter_crl_clean],
      now_unix_seconds=Some(valid_now),
    ),
    b"crl boundary",
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_ok,
        [root_ca],
        crls_der=[inter_crl_clean, inter_crl_revoking],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is CertificateRevoked,
  )

  // Expired, not-yet-valid, and bad-signature CRLs fail closed even with require_crl=false.
  let crl_expired = make_test_crl(
    "I-CRL",
    inter_priv,
    b'\x17',
    "250101000000Z",
    next_update=Some((b'\x17', "260101000000Z")),
  )
  let crl_future = make_test_crl(
    "I-CRL",
    inter_priv,
    b'\x17',
    "340101000000Z",
    next_update=Some((b'\x17', "350101000000Z")),
  )
  let crl_wrong_sig = make_test_crl(
    "I-CRL",
    root_priv,
    b'\x17',
    nb,
    next_update=Some((b'\x17', na)),
  )
  for bad_crl in [crl_expired, crl_future, crl_wrong_sig] {
    expect_cms_err(
      () =>
        verify_p256_attached_with_ca(
          cms_ok,
          [root_ca],
          crls_der=[bad_crl],
          now_unix_seconds=Some(valid_now),
          require_crl=false,
        ),
      err => err is InvalidChain(_),
    )
  }

  // Issuer lacking KeyUsage.cRLSign fails closed when verifying its CRL.
  let cms_no_crlsign = sign_p256_attached_with_chain(
    b"no crlsign",
    leaf_under_no_crlsign,
    [inter_no_crlsign],
    leaf_priv,
  )
  let crl_for_no_crlsign = make_test_crl(
    "I-NoCrlSign",
    inter_priv,
    b'\x17',
    nb,
    next_update=Some((b'\x17', na)),
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_no_crlsign,
        [root_ca],
        crls_der=[crl_for_no_crlsign],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is InvalidChain(_),
  )

  // Unsupported CRL / entry features reject cleanly with InvalidChain.
  let crl_delta = make_test_crl(
    "I-CRL",
    inter_priv,
    b'\x17',
    nb,
    crl_extensions=[
      make_test_ext(oid_delta_crl_indicator, der_integer_uint(1), critical=true),
    ],
  )
  let crl_idp = make_test_crl(
    "I-CRL",
    inter_priv,
    b'\x17',
    nb,
    crl_extensions=[
      make_test_ext(
        oid_issuing_distribution_point,
        der_sequence([]),
        critical=true,
      ),
    ],
  )
  let crl_indirect = make_test_crl(
    "I-CRL",
    inter_priv,
    b'\x17',
    nb,
    revoked=Some([
      (
        10,
        b'\x17',
        nb,
        [make_test_ext(oid_certificate_issuer, der_sequence([]), critical=true)],
      ),
    ]),
  )
  let crl_crit_entry = make_test_crl(
    "I-CRL",
    inter_priv,
    b'\x17',
    nb,
    revoked=Some([
      (
        10,
        b'\x17',
        nb,
        [make_test_ext(oid_crl_reason, b"\x0a\x01\x01", critical=true)],
      ),
    ]),
  )
  let crl_empty_revoked = make_test_crl(
    "I-CRL",
    inter_priv,
    b'\x17',
    nb,
    revoked=Some([]),
  )
  let crl_v1_with_exts = make_test_crl(
    "I-CRL",
    inter_priv,
    version=None,
    b'\x17',
    nb,
    crl_extensions=[make_test_ext(oid_crl_number, der_integer_uint(1))],
  )
  let crl_crit_crlnum = make_test_crl(
    "I-CRL",
    inter_priv,
    b'\x17',
    nb,
    crl_extensions=[
      make_test_ext(oid_crl_number, der_integer_uint(1), critical=true),
    ],
  )
  for unsupported_crl in [
    crl_delta, crl_idp, crl_indirect, crl_crit_entry, crl_empty_revoked,
    crl_v1_with_exts, crl_crit_crlnum,
  ] {
    expect_cms_err(
      () =>
        verify_p256_attached_with_ca(
          cms_ok,
          [root_ca],
          crls_der=[unsupported_crl],
          now_unix_seconds=Some(valid_now),
        ),
      err => err is InvalidChain(_),
    )
  }

  // Embedded [1] CRL cap (16): pinned verifier accepts >16, CA verifier rejects >16.
  let crls_17 : Array[Bytes] = []
  for i in 0..<17 {
    crls_17.push(
      make_test_crl(
        "OtherCA" + i.to_string(),
        inter_priv,
        b'\x17',
        nb,
        crl_extensions=[make_test_ext(oid_crl_number, der_integer_uint(i + 1))],
      ),
    )
  }
  let cms_17_crls = replace_cms_crls(cms_ok, crls_17)
  assert_eq(verify_p256_attached(cms_17_crls, [leaf]), b"crl boundary")
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        cms_17_crls,
        [root_ca],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is InvalidCms(_),
  )
}
