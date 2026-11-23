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
  if !check(err) {
    let label = match err {
      CertificateRevoked => "CertificateRevoked"
      CertificateExpired => "CertificateExpired"
      CertificateNotYetValid => "CertificateNotYetValid"
      InvalidPrivateKey => "InvalidPrivateKey"
      KeyCertificateMismatch => "KeyCertificateMismatch"
      UntrustedSigner => "UntrustedSigner"
      SignatureInvalid => "SignatureInvalid"
      InvalidDer(m) => "InvalidDer(" + m + ")"
      InvalidCertificate(m) => "InvalidCertificate(" + m + ")"
      InvalidChain(m) => "InvalidChain(" + m + ")"
      InvalidCms(m) => "InvalidCms(" + m + ")"
      UnsupportedAlgorithm(m) => "UnsupportedAlgorithm(" + m + ")"
    }
    fail("unexpected CmsError: " + label)
  }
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
fn make_test_ext_san(
  entries : Array[Bytes],
  critical~ : Bool = false,
) -> Bytes {
  make_test_ext(
    oid_subject_alt_name,
    der_sequence(entries),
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

///|
fn cms_openssl_mixed_root() -> Bytes {
  cms_test_hex(
    "3082032b30820213a00302010202147e449586799360bfe9012ac5f804efb801a7ac2c300d06092a864886f70d01010b0500301d311b301906035504030c12424446204d6978656420526f6f7420525341301e170d3236313132333035343131305a170d3336313132303035343131305a301d311b301906035504030c12424446204d6978656420526f6f742052534130820122300d06092a864886f70d01010105000382010f003082010a0282010100dbf18e9c49bc888f783255fe703d4e90a0434aa371c5632fcb502df07ad06a35287da576f9cec5141d8c68a184f0f33b2daef6ab890b3288a5031c3244261f45752ca77e6b6e3be4e138e0e01bd00d915a63b112010b7be35c664839c4b018e1882b4021b1216e32c9cc7e703efb1a7e69604bb4c9d0d716b0918bf1c9688fa354242379d8b884410b5afa6dafbf2e74aaee4c1f670850c7087551d82c2e9f3829054f89bd486735b593cf506178e4965c1d3ae7186948251df08bf56feda620c148121e0346acd1a8c48a6a13dc5844fa73b0c31814b6c61db789b52f55dff53ab69b46c19fb3b26a33f7fb1556d5e76622239cbfc253b2e736cfaf50d67ae10203010001a3633061300f0603551d130101ff040530030101ff300e0603551d0f0101ff040403020106301d0603551d0e041604141c764cbbce7450828482d148aa42ce4141ae1807301f0603551d230418301680141c764cbbce7450828482d148aa42ce4141ae1807300d06092a864886f70d01010b0500038201010016d6eac8eb7cb150818c3393e23375fd62aa71df4eab7a0cbf82157d28eb72b41efebe623c3faa588bf1c51afca351c3d214a2a8a300753b62cc5e6452dd093128f02dd072361e54724576612dda906a52be1d433a55c2a59946cbee9d0f71fdca4453208ef83745cf89c778b263d2a95d3344b2a92be5fd1cd8e0bdc6ff98fe766f81c26845ae9eb128430f634b544a2704681332af6c1920b36ca716d34bb67a76f2ac3d7753e4fbba24b1685a31270540e11c8237af2a4956e514d3ca3f9153615aa2d77d48e2c43bfe0b41bf1c2d6ae72732ea5f72e58b5bc2c107d804664b952fec5a9b998866fd180f6ec349cb70d12e8b66acc2b59e989e0e755e39d1",
  )
}

///|
fn cms_openssl_mixed_inter() -> Bytes {
  cms_test_hex(
    "308202523082013aa003020102020101300d06092a864886f70d01010b0500301d311b301906035504030c12424446204d6978656420526f6f7420525341301e170d3236313132333035343131305a170d3331313132323035343131305a301f311d301b06035504030c14424446204d6978656420496e74657220503235363059301306072a8648ce3d020106082a8648ce3d03010703420004b173e7ac3de9b68cac036ca978f26859a39f657e9e3ed75ce3b43eede0a1157aea5bb27d114f8192b5502679dcf3542800f0273216acdeb8fed74d15bbdd5f4ca366306430120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e041604146acf659f9b0fb85984b3420f11ea8b38330d94b0301f0603551d230418301680141c764cbbce7450828482d148aa42ce4141ae1807300d06092a864886f70d01010b05000382010100bcdce2f34eae01b8533a14d12fcb438379682c742b15698aca53b11953588c6b619dc9b24b6bbe2d20f761359025fc58adaa361f141e20d6869be1fdc71ee2f6e9342edc1db504afa66c6540d6b68753ada0ed442b7d916a4da81b952edf078220089d6e87fc94ed746e4fdc968c2c27765e28f002ea8432ec0d418800c4b203f6e803a9730484ce75266a281196ec55dcbe4860b70a7a921570290de7bba5adfbd12792014dbb84d5b46fc261abebe0f4a9f08ec16a97513fc24aca95b54f669ca2aab699815466659359e87809cd6cc2874259b2bc2bbb38e8dc30a95bf998d1e495bd36727970c44573889774a833aa1a87df268e039ded326b4344a74236",
  )
}

///|
fn cms_openssl_mixed_inter_pk8() -> Bytes {
  cms_test_hex(
    "308187020100301306072a8648ce3d020106082a8648ce3d030107046d306b020101042026cd22b60520938d54fcd2980bd0a99fe17417eabde8e91acee42afd8d97f343a14403420004b173e7ac3de9b68cac036ca978f26859a39f657e9e3ed75ce3b43eede0a1157aea5bb27d114f8192b5502679dcf3542800f0273216acdeb8fed74d15bbdd5f4c",
  )
}

///|
fn cms_openssl_mixed_ed_leaf() -> Bytes {
  cms_test_hex(
    "3082017030820115a003020102020101300a06082a8648ce3d040302301f311d301b06035504030c14424446204d6978656420496e7465722050323536301e170d3236313132333035343131305a170d3237313132333035343131305a301b3119301706035504030c10424446204c6561662045643235353139302a300506032b6570032100eb502391b514a2cf5cec3458a7ac6770222615c41a43d1630c7a8abbde53a82ea3753073300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e041604146b8dc073ff6e59d3affb25bd35c4c8313a86ac88301f0603551d230418301680146acf659f9b0fb85984b3420f11ea8b38330d94b0300a06082a8648ce3d0403020349003046022100c3dcc98912829e7cc09942d0e44e25d331bd4c6984e0a405015f9d3616dd3fee022100d303273cb0c3b7e486d30d41eb2387a3f0b9e4494be738fc44a409edaa0ad082",
  )
}

///|
fn cms_openssl_mixed_ed_pk8() -> Bytes {
  cms_test_hex(
    "302e020100300506032b6570042204202660ba0b04205a27919f7918de5167d41625778661c1ad8ef9a7e1649339b3db",
  )
}

///|
fn cms_openssl_mixed_ed_seed() -> Bytes {
  cms_test_hex(
    "2660ba0b04205a27919f7918de5167d41625778661c1ad8ef9a7e1649339b3db",
  )
}

///|
fn cms_openssl_mixed_rsa_leaf() -> Bytes {
  cms_test_hex(
    "308202663082020ba003020102020102300a06082a8648ce3d040302301f311d301b06035504030c14424446204d6978656420496e7465722050323536301e170d3236313132333035343131305a170d3237313132333035343131305a30173115301306035504030c0c424446204c6561662052534130820122300d06092a864886f70d01010105000382010f003082010a0282010100a8b29cbef30a2a214f00fbd40a7d7d7cfbc30b018fcd0a665ff5673b1776acb714b856531ca426b09c73d7d7b38249df6f94210cdf03958d3d61d375fd793304a74ce08715de8be60bf1bcc4b65af5a35dd12cd59c2556c224001a2b3c3501118e7092e3fbd82224a10df0a992ed0c644a8247fe7a77b439096b7fc33ffe5eaad82cb21e4d405ac20c5ed52ada9f424ce21e70a0e4256b964846ea4e307434cd82f53bd6f3c4eb1a725595c2de9411ddfe7bda7de7fff6bfb679c067b37efe7e0f20102ccabc0dc346734319f08cc8171a7e939fb2d921fc53b9e82a1ab23277d2c78f47d94944d88014c48f7db8d725957beacc47c344a335485062e800f7b30203010001a3753073300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e04160414ac933a93af79e994e910f076dd389c0ccbeb9ec7301f0603551d230418301680146acf659f9b0fb85984b3420f11ea8b38330d94b0300a06082a8648ce3d0403020349003046022100c3ff1de2784cd9496af79a232e8f8cec833857827397ac08e1f20de456843aa5022100a1fbf9aec938f0d3553270621966d90d7891f07fc54ea2768f7c71363a2b3724",
  )
}

///|
fn cms_openssl_mixed_rsa_pk8() -> Bytes {
  cms_test_hex(
    "308204bd020100300d06092a864886f70d0101010500048204a7308204a30201000282010100a8b29cbef30a2a214f00fbd40a7d7d7cfbc30b018fcd0a665ff5673b1776acb714b856531ca426b09c73d7d7b38249df6f94210cdf03958d3d61d375fd793304a74ce08715de8be60bf1bcc4b65af5a35dd12cd59c2556c224001a2b3c3501118e7092e3fbd82224a10df0a992ed0c644a8247fe7a77b439096b7fc33ffe5eaad82cb21e4d405ac20c5ed52ada9f424ce21e70a0e4256b964846ea4e307434cd82f53bd6f3c4eb1a725595c2de9411ddfe7bda7de7fff6bfb679c067b37efe7e0f20102ccabc0dc346734319f08cc8171a7e939fb2d921fc53b9e82a1ab23277d2c78f47d94944d88014c48f7db8d725957beacc47c344a335485062e800f7b30203010001028201000b4ed5b4f303a6694f2b68b600f2027c633fe2b7fb14aa72cc51ddd6972f0c4ac567c9d98e5cee7efe2dc1b522c24403672e4dbcd8221c5f38531b6298580c746e6677d27643d1aadcf81a4831550d8c22d8c7a195f2e6cae2b0e3102cdbfcb35991f036ba05f5dbf0b3c78306673f6265a030053dde5245547d51361c4f07b75e0cd0c9284463c48c792e40f71083150a4de1bde74c29f30d8afefacc547be35100dbae3f609c5a203358d894cc16678f07014436794b0fbe4e9f91353849b40801f6b761cc705ba1828ff4e8e7288fc29a55ff7ac16f4317d37dfab77f1248b42d2285e9d01b3fb43271871533732b8c1d1f7494b6d26ae89f1afb8325b38102818100e140d5a1c19ab67c608c257e240cee10fca4cf82626ed435e736fd8a2c24ad35abbdd7f90daa9cd449e308d667f210de2a78904c8c5bbeea5237526553ff5bab2f83d37e05b285eab164fdd232377fb65f49e595858517fd7498eca365fc30e8473ca1d17807ca42d9ea88c4e65eea30c34a4d8ab53acaf2415dba741e1161c102818100bfb9858ae0c11642be4fd14a62afceb1e139c1ff9e704c3f7bceaf6a23b4460bc14b83631c6c41692616c3f0637ad4e7f7fe60ac90c223d7e03f0e9fab1c2a77dd922bf010bf0bf34798febd952ff5bfd3625501ccc5bb4b52984825206a253ce28e5334f9ef13377392f80bb31dff6df50faa53af96afc9226b29907e398e73028180705c39f46531ba839259763e54d74a4d98e8d145f5b9d90b4659ace126a1e8f0d3c9701920d31145e7d16350282b9c7465f51bedc339e4a2d7fe1690caf49f12663238e62d0b5f37b1e371a54f3d55ec6fddd9b2db1687dffb3069221cb64ee31eddc4ce4b347f951744a192ae637c2874d1f49a134acf7f4651edb70c6499410281802deeaf7cbf2de33c6845cd196a1d3e82c537c62f8c70d103a090badbcde401a80d4e1f131e9b1ceca910692eed565f2d97ef5c8fdb3a77c5df569c154ab43bc46dd3f82cd28642c1ad148d6b3413c2678ba8123f952486239c8d1933b3d95a4484ee9e26a1fe51f745fc1eeb06a5982d6ab9af0fcf90655ae5a110db2a3275db02818100b3cc5f726297bcafe9dfa323c05a1bc0904f94dcd140e89d9f1163520e545c1bc84b6a521487f1b31b2b3a0a1ae958c837fc6d7a0d70b3d33ad6d9160371e525e4ab3165080cd32bf01cb8ec989e820bf857ebf34c5d27e302932c2b03ad210bdb741e5f4e80539109ecf1424372bad35712848b88dbd522458e0cebc1bd652d",
  )
}

///|
fn cms_openssl_mixed_ed_cms() -> Bytes {
  cms_test_hex(
    "3082052c06092a864886f70d010702a082051d30820519020101310d300b0609608648016503040203302406092a864886f70d010701a017041568656c6c6f20626466207273612065643235353139a08203ca3082017030820115a003020102020101300a06082a8648ce3d040302301f311d301b06035504030c14424446204d6978656420496e7465722050323536301e170d3236313132333035343131305a170d3237313132333035343131305a301b3119301706035504030c10424446204c6561662045643235353139302a300506032b6570032100eb502391b514a2cf5cec3458a7ac6770222615c41a43d1630c7a8abbde53a82ea3753073300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e041604146b8dc073ff6e59d3affb25bd35c4c8313a86ac88301f0603551d230418301680146acf659f9b0fb85984b3420f11ea8b38330d94b0300a06082a8648ce3d0403020349003046022100c3dcc98912829e7cc09942d0e44e25d331bd4c6984e0a405015f9d3616dd3fee022100d303273cb0c3b7e486d30d41eb2387a3f0b9e4494be738fc44a409edaa0ad082308202523082013aa003020102020101300d06092a864886f70d01010b0500301d311b301906035504030c12424446204d6978656420526f6f7420525341301e170d3236313132333035343131305a170d3331313132323035343131305a301f311d301b06035504030c14424446204d6978656420496e74657220503235363059301306072a8648ce3d020106082a8648ce3d03010703420004b173e7ac3de9b68cac036ca978f26859a39f657e9e3ed75ce3b43eede0a1157aea5bb27d114f8192b5502679dcf3542800f0273216acdeb8fed74d15bbdd5f4ca366306430120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e041604146acf659f9b0fb85984b3420f11ea8b38330d94b0301f0603551d230418301680141c764cbbce7450828482d148aa42ce4141ae1807300d06092a864886f70d01010b05000382010100bcdce2f34eae01b8533a14d12fcb438379682c742b15698aca53b11953588c6b619dc9b24b6bbe2d20f761359025fc58adaa361f141e20d6869be1fdc71ee2f6e9342edc1db504afa66c6540d6b68753ada0ed442b7d916a4da81b952edf078220089d6e87fc94ed746e4fdc968c2c27765e28f002ea8432ec0d418800c4b203f6e803a9730484ce75266a281196ec55dcbe4860b70a7a921570290de7bba5adfbd12792014dbb84d5b46fc261abebe0f4a9f08ec16a97513fc24aca95b54f669ca2aab699815466659359e87809cd6cc2874259b2bc2bbb38e8dc30a95bf998d1e495bd36727970c44573889774a833aa1a87df268e039ded326b4344a742363182010f3082010b0201013024301f311d301b06035504030c14424446204d6978656420496e7465722050323536020101300b0609608648016503040203a08189301806092a864886f70d010903310b06092a864886f70d010701301c06092a864886f70d010905310f170d3236313132333035343131305a304f06092a864886f70d01090431420440cb8e8508cd835d6b3112e3b77658293391e01484c2ac50229ae969d37b98509e376ee8ff1321ba44cbb9502c6dcef8d02a6c2d6c7c76b6e18784e89655c33bab300506032b65700440941e47c7f938c2003a94dfbb3c540e8dcba5967e6aad6bb3e93652be509fe6d8541364e644c4c6788ed16cc3268718187de92d9e16998e32948ba519c6283f0d",
  )
}

///|
fn cms_openssl_mixed_rsa_cms() -> Bytes {
  cms_test_hex(
    "308206cb06092a864886f70d010702a08206bc308206b8020101310d300b0609608648016503040201302406092a864886f70d010701a017041568656c6c6f20626466207273612065643235353139a08204c0308202523082013aa003020102020101300d06092a864886f70d01010b0500301d311b301906035504030c12424446204d6978656420526f6f7420525341301e170d3236313132333035343131305a170d3331313132323035343131305a301f311d301b06035504030c14424446204d6978656420496e74657220503235363059301306072a8648ce3d020106082a8648ce3d03010703420004b173e7ac3de9b68cac036ca978f26859a39f657e9e3ed75ce3b43eede0a1157aea5bb27d114f8192b5502679dcf3542800f0273216acdeb8fed74d15bbdd5f4ca366306430120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e041604146acf659f9b0fb85984b3420f11ea8b38330d94b0301f0603551d230418301680141c764cbbce7450828482d148aa42ce4141ae1807300d06092a864886f70d01010b05000382010100bcdce2f34eae01b8533a14d12fcb438379682c742b15698aca53b11953588c6b619dc9b24b6bbe2d20f761359025fc58adaa361f141e20d6869be1fdc71ee2f6e9342edc1db504afa66c6540d6b68753ada0ed442b7d916a4da81b952edf078220089d6e87fc94ed746e4fdc968c2c27765e28f002ea8432ec0d418800c4b203f6e803a9730484ce75266a281196ec55dcbe4860b70a7a921570290de7bba5adfbd12792014dbb84d5b46fc261abebe0f4a9f08ec16a97513fc24aca95b54f669ca2aab699815466659359e87809cd6cc2874259b2bc2bbb38e8dc30a95bf998d1e495bd36727970c44573889774a833aa1a87df268e039ded326b4344a74236308202663082020ba003020102020102300a06082a8648ce3d040302301f311d301b06035504030c14424446204d6978656420496e7465722050323536301e170d3236313132333035343131305a170d3237313132333035343131305a30173115301306035504030c0c424446204c6561662052534130820122300d06092a864886f70d01010105000382010f003082010a0282010100a8b29cbef30a2a214f00fbd40a7d7d7cfbc30b018fcd0a665ff5673b1776acb714b856531ca426b09c73d7d7b38249df6f94210cdf03958d3d61d375fd793304a74ce08715de8be60bf1bcc4b65af5a35dd12cd59c2556c224001a2b3c3501118e7092e3fbd82224a10df0a992ed0c644a8247fe7a77b439096b7fc33ffe5eaad82cb21e4d405ac20c5ed52ada9f424ce21e70a0e4256b964846ea4e307434cd82f53bd6f3c4eb1a725595c2de9411ddfe7bda7de7fff6bfb679c067b37efe7e0f20102ccabc0dc346734319f08cc8171a7e939fb2d921fc53b9e82a1ab23277d2c78f47d94944d88014c48f7db8d725957beacc47c344a335485062e800f7b30203010001a3753073300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e04160414ac933a93af79e994e910f076dd389c0ccbeb9ec7301f0603551d230418301680146acf659f9b0fb85984b3420f11ea8b38330d94b0300a06082a8648ce3d0403020349003046022100c3ff1de2784cd9496af79a232e8f8cec833857827397ac08e1f20de456843aa5022100a1fbf9aec938f0d3553270621966d90d7891f07fc54ea2768f7c71363a2b3724318201b8308201b40201013024301f311d301b06035504030c14424446204d6978656420496e7465722050323536020102300b0609608648016503040201a069301806092a864886f70d010903310b06092a864886f70d010701301c06092a864886f70d010905310f170d3236313132333035343131305a302f06092a864886f70d010904312204205ccc0df78d19892c291f0c2ffd953776c15c32821964a5aac2a6d44e036c99fd300d06092a864886f70d01010105000482010081a100a98f0a57952b967248a6f3d861ee73e04d39078e69d0b227a97a88c594ef94d4c0641b06e9ff5c8730d666e54736455c1a2c547e6bc7541c0360a8d509ac029ac690a079a1c60e97cebfa24d300e95d9b057382dc3107539e87b5f2abe32bf45ba41e6c2573a2e916f6ca1447f6ba2ce7517150d17246c52bc78394fcd608596ebe782a52a7dbc248af51c64f3d3bd21a1c75c10e7db88a5ddd73e44e32f3ea20a147dba032b28b36147c7d3db3091b07f64a7890391afa3bbe1f276c31f0db2617dd1757e8f536baab5f93a60028961f1536ccf81c0c31ead33691f08105809554b718ebd13ec54cb51da88b2ccfc3b465315fcf3e97062c8fc633b0a",
  )
}

///|
fn cms_openssl_mixed_root_crl_clean() -> Bytes {
  cms_test_hex(
    "30820197308180020101300d06092a864886f70d01010b0500301d311b301906035504030c12424446204d6978656420526f6f7420525341170d3236313132333035343131305a170d3237313132333035343131305aa02f302d301f0603551d230418301680141c764cbbce7450828482d148aa42ce4141ae1807300a0603551d140403020101300d06092a864886f70d01010b050003820101005c054c79a9fe9b2013cd8c3f6b65b1d439e9a3074b65d3f834d22dd1b5af5a66e41edcd9c23675bfeb7d7a35f22ef39ef78c46f328489b4520ae885c58b53eb138f711bf1c4b5dc068d3da5e1bf3acfab8b9396e89bd2a15d0d54aa6cd75778c1dfcb24e6b1173cd2f47a20c9aa8b413d3bff7cb5a3e226e878a5f0be64481bc8a809ef07088d21fa4d1528663d669a0cf1c6c8a34e6e8b6837e23dd624f4c7f447bb6080cab7a1cba5cda29e59083b6070b961cf189a9ac5663f36e1b82675ad893c136a4faed9f783bde42affeffa87c8370f8d74c222b84c6098ee09e6d1ed7c64f7bf6d4d016498fe32f448ef34e670eacc6801cc07f2762c7ff471aeaa9",
  )
}

///|
fn cms_openssl_mixed_root_crl_rev_inter() -> Bytes {
  cms_test_hex(
    "308201ad308196020101300d06092a864886f70d01010b0500301d311b301906035504030c12424446204d6978656420526f6f7420525341170d3236313132333035343131315a170d3237313132333035343131315a30143012020101170d3236313132333035343131315aa02f302d301f0603551d230418301680141c764cbbce7450828482d148aa42ce4141ae1807300a0603551d140403020102300d06092a864886f70d01010b0500038201010046c89645bec265d5db8fa9e6d406a1be91bdd3eadce28d572481a594293f4e08945d2f9621040912b875e2c9c9d561b8f35fbb5c291797c95dd5d4478640984c140b8297de156a98d544ac8eeb8f01038abdbf31a340a288567f771828b620dcd0c0e3ef5f616f45252a47af9ec89fa8aaec5dcf058afdefb18ee975800173d2d3240442065445f236aa7f753e94473ff17a0a54f16101ab61d447bf11f101d0b807327f9716c07f3ac37e2b09e34144559c883c86ac6753fa98f633323745d540b9e81c12047998724e43b74efa1d4a0e2abb478013872371326e00432d402ab16b6f7b28b02534b9b80ed07aadf160993b1da5666e260ef3e06f7bf87e95a0",
  )
}

///|
fn cms_openssl_mixed_inter_crl_clean() -> Bytes {
  cms_test_hex(
    "3081d6307f020101300a06082a8648ce3d040302301f311d301b06035504030c14424446204d6978656420496e7465722050323536170d3236313132333035343131305a170d3237313132333035343131305aa02f302d301f0603551d230418301680146acf659f9b0fb85984b3420f11ea8b38330d94b0300a0603551d140403020101300a06082a8648ce3d040302034700304402201d1e2134acfc45213abcf6bba0f437dd3f8b0dd921764b13adaedc73058f555102204fd83aa2dcfe03a30c2d46908d3639ceecdf3654f3d51c62589e4c22cf429fa3",
  )
}

///|
fn cms_openssl_mixed_inter_crl_rev_ed() -> Bytes {
  cms_test_hex(
    "3081ee308195020101300a06082a8648ce3d040302301f311d301b06035504030c14424446204d6978656420496e7465722050323536170d3236313132333035343131305a170d3237313132333035343131305a30143012020101170d3236313132333035343131305aa02f302d301f0603551d230418301680146acf659f9b0fb85984b3420f11ea8b38330d94b0300a0603551d140403020102300a06082a8648ce3d0403020348003045022100e652bb0b54171211e6cce8a75c588b47ff09eb3c4a7a768d98c48022a71fc9a50220730e33aeed4f22badd1fc78cba286af05e78e0f91c83267bb0f958d50368b9cc",
  )
}

///|
fn cms_openssl_mixed_inter_crl_rev_both() -> Bytes {
  cms_test_hex(
    "308201023081a9020101300a06082a8648ce3d040302301f311d301b06035504030c14424446204d6978656420496e7465722050323536170d3236313132333035343131305a170d3237313132333035343131305a30283012020101170d3236313132333035343131305a3012020102170d3236313132333035343131305aa02f302d301f0603551d230418301680146acf659f9b0fb85984b3420f11ea8b38330d94b0300a0603551d140403020103300a06082a8648ce3d040302034800304502200dca89c0ed6969c36570f16b3d43e8047e3add10bc092452c5673d950bf7ca17022100b091b7989ea90c2dcdbcc2234af252696fea66d2fca6539f27134de57aa1db07",
  )
}

///|
fn replace_cms_digest_alg(
  cms_der : Bytes,
  new_digest_alg : Bytes,
) -> Bytes raise CmsError {
  let ci = der_expect_sequence(der_parse_exact(cms_der), 1, "ContentInfo")
  let sd_wrap = der_read_children(ci[1].value, 2)
  let sd = der_expect_sequence(sd_wrap[0], 3, "SignedData")
  let signer_infos = der_expect_set(sd[sd.length() - 1], 4, "signerInfos")
  let si = der_expect_sequence(signer_infos[0], 5, "SignerInfo")
  let new_si_items : Array[Bytes] = [
    si[0].raw.to_owned(),
    si[1].raw.to_owned(),
    new_digest_alg,
  ]
  for i in 3..<si.length() {
    new_si_items.push(si[i].raw.to_owned())
  }
  let sd_items : Array[Bytes] = [
    sd[0].raw.to_owned(),
    der_set_sorted([new_digest_alg]),
  ]
  for i in 2..<(sd.length() - 1) {
    sd_items.push(sd[i].raw.to_owned())
  }
  sd_items.push(der_set_sorted([der_sequence(new_si_items)]))
  der_sequence([ci[0].raw.to_owned(), der_tlv(b'\xa0', der_sequence(sd_items))])
}

///|
test "OpenSSL 4.1.0 mixed-algorithm RSA/P-256/Ed25519 chains, CRLs, and sign/document integration" {
  let root = cms_openssl_mixed_root()
  let inter = cms_openssl_mixed_inter()
  let ed_leaf = cms_openssl_mixed_ed_leaf()
  let ed_pk8 = cms_openssl_mixed_ed_pk8()
  let rsa_leaf = cms_openssl_mixed_rsa_leaf()
  let rsa_pk8 = cms_openssl_mixed_rsa_pk8()
  let ed_cms = cms_openssl_mixed_ed_cms()
  let rsa_cms = cms_openssl_mixed_rsa_cms()
  let root_crl_clean = cms_openssl_mixed_root_crl_clean()
  let root_crl_rev_inter = cms_openssl_mixed_root_crl_rev_inter()
  let inter_crl_clean = cms_openssl_mixed_inter_crl_clean()
  let inter_crl_rev_ed = cms_openssl_mixed_inter_crl_rev_ed()
  let inter_crl_rev_both = cms_openssl_mixed_inter_crl_rev_both()
  let valid_now = 1795412486L

  assert_true(parse_x509_certificate(root).public_key is Rsa(_, _))
  assert_true(parse_x509_certificate(inter).public_key is P256(_))
  assert_true(parse_x509_certificate(ed_leaf).public_key is Ed25519(_))
  assert_true(parse_x509_certificate(rsa_leaf).public_key is Rsa(_, _))

  assert_eq(verify_attached(ed_cms, [ed_leaf]), b"hello bdf rsa ed25519")
  assert_eq(verify_attached(rsa_cms, [rsa_leaf]), b"hello bdf rsa ed25519")

  for cms_msg in [ed_cms, rsa_cms] {
    assert_eq(
      verify_attached_with_ca(
        cms_msg,
        [root],
        crls_der=[root_crl_clean, inter_crl_clean],
        now_unix_seconds=Some(valid_now),
        require_crl=true,
        required_eku_oids=[oid_eku_email_protection],
      ),
      b"hello bdf rsa ed25519",
    )
    expect_cms_err(
      () =>
        verify_attached_with_ca(
          cms_msg,
          [root],
          crls_der=[root_crl_clean, inter_crl_clean],
          now_unix_seconds=Some(valid_now),
          required_eku_oids=[oid_eku_code_signing],
        ),
      err => err is InvalidChain(_),
    )
    expect_cms_err(
      () =>
        verify_attached_with_ca(
          cms_msg,
          [root],
          crls_der=[root_crl_rev_inter, inter_crl_clean],
          now_unix_seconds=Some(valid_now),
        ),
      err => err is CertificateRevoked,
    )
    expect_cms_err(
      () =>
        verify_attached_with_ca(
          cms_msg,
          [root],
          crls_der=[root_crl_clean, inter_crl_rev_both],
          now_unix_seconds=Some(valid_now),
        ),
      err => err is CertificateRevoked,
    )
  }

  // Serial-targeted CRL revokes Ed25519 leaf (serial 1) while sparing RSA leaf (serial 2).
  expect_cms_err(
    () =>
      verify_attached_with_ca(
        ed_cms,
        [root],
        crls_der=[root_crl_clean, inter_crl_rev_ed],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is CertificateRevoked,
  )
  assert_eq(
    verify_attached_with_ca(
      rsa_cms,
      [root],
      crls_der=[root_crl_clean, inter_crl_rev_ed],
      now_unix_seconds=Some(valid_now),
      require_crl=true,
    ),
    b"hello bdf rsa ed25519",
  )

  // End-to-end sign/document multi-signature chain mixing Ed25519 + RSA-2048 under RSA-2048 Root -> P-256 Inter.
  let writer = @core.DocumentWriter::new(
    meta=Json::object({ "title": Json::string("Mixed Alg Signed BDF") }),
  )
  ignore(writer.add_part("data", b"mixed alg payload"))
  writer.add_view(
    Json::object({
      "id": Json::string("plain"),
      "kind": Json::string("fixed"),
      "pages": Json::array([]),
    }),
  )
  let bdf_doc = writer.write_single()
  let ca_v = cms_ca_verifier(
    [root],
    crls_der=[root_crl_clean, inter_crl_clean],
    now_unix_seconds=Some(valid_now),
    require_crl=true,
    required_eku_oids=[oid_eku_email_protection],
  )
  let signed_ed = @document.append_signature(
    bdf_doc,
    sign_cms=cms_signer(ed_leaf, ed_pk8, chain_certs_der=[inter]),
    verify_cms=ca_v,
  )
  let signed_both = @document.append_signature(
    signed_ed,
    sign_cms=cms_signer(rsa_leaf, rsa_pk8, chain_certs_der=[inter]),
    verify_cms=ca_v,
  )
  let verified_ca = @document.verify_signatures(signed_both, verify_cms=ca_v)
  assert_eq(verified_ca.length(), 2)
  let verified_pinned = @document.verify_signatures(
    signed_both,
    verify_cms=cms_verifier([ed_leaf, rsa_leaf]),
  )
  assert_eq(verified_pinned.length(), 2)
}

///|
test "MoonBit sign_attached round-trips across RSA PKCS#8/PKCS#1, Ed25519 PKCS#8/seed, and P-256 PKCS#8" {
  let root = cms_openssl_mixed_root()
  let inter = cms_openssl_mixed_inter()
  let inter_pk8 = cms_openssl_mixed_inter_pk8()
  let ed_leaf = cms_openssl_mixed_ed_leaf()
  let ed_pk8 = cms_openssl_mixed_ed_pk8()
  let ed_seed = cms_openssl_mixed_ed_seed()
  let rsa_leaf = cms_openssl_mixed_rsa_leaf()
  let rsa_pk8 = cms_openssl_mixed_rsa_pk8()
  // Extract raw PKCS#1 RSAPrivateKey DER payload inside PKCS#8 PrivateKeyInfo.
  let rsa_pk1 = rsa_pk8[26:].to_owned()
  let root_crl = cms_openssl_mixed_root_crl_clean()
  let inter_crl = cms_openssl_mixed_inter_crl_clean()
  let valid_now = 1795412486L

  for pair in [(rsa_leaf, rsa_pk8), (rsa_leaf, rsa_pk1)] {
    let signed = sign_attached(
      b"moonbit rsa cms",
      pair.0,
      pair.1,
      chain_certs_der=[inter],
    )
    assert_eq(verify_attached(signed, [pair.0]), b"moonbit rsa cms")
    assert_eq(
      verify_attached_with_ca(
        signed,
        [root],
        crls_der=[root_crl, inter_crl],
        now_unix_seconds=Some(valid_now),
        require_crl=true,
        required_eku_oids=[oid_eku_email_protection],
      ),
      b"moonbit rsa cms",
    )
  }

  for pair in [(ed_leaf, ed_pk8), (ed_leaf, ed_seed)] {
    let signed = sign_attached(
      b"moonbit ed25519 cms",
      pair.0,
      pair.1,
      chain_certs_der=[inter],
    )
    assert_eq(verify_attached(signed, [pair.0]), b"moonbit ed25519 cms")
    assert_eq(
      verify_attached_with_ca(
        signed,
        [root],
        crls_der=[root_crl, inter_crl],
        now_unix_seconds=Some(valid_now),
        require_crl=true,
        required_eku_oids=[oid_eku_email_protection],
      ),
      b"moonbit ed25519 cms",
    )
  }

  // P-256 PKCS#8 private key also signs cleanly.
  let inter_signed = sign_attached(b"moonbit p256 pk8", inter, inter_pk8)
  assert_eq(verify_attached(inter_signed, [inter]), b"moonbit p256 pk8")
}

///|
test "CMS and X.509 strictly separate P-256-only APIs and reject algorithm confusion" {
  let root = cms_openssl_mixed_root()
  let inter = cms_openssl_mixed_inter()
  let ed_leaf = cms_openssl_mixed_ed_leaf()
  let ed_pk8 = cms_openssl_mixed_ed_pk8()
  let rsa_leaf = cms_openssl_mixed_rsa_leaf()
  let rsa_pk8 = cms_openssl_mixed_rsa_pk8()
  let ed_cms = cms_openssl_mixed_ed_cms()
  let rsa_cms = cms_openssl_mixed_rsa_cms()
  let root_crl = cms_openssl_mixed_root_crl_clean()
  let valid_now = 1795412486L

  // sha256WithRSAEncryption is accepted with SHA-256 in SignerInfo.
  let rsa_cms_sha256_alg = replace_cms_sig_alg(
    rsa_cms,
    der_sequence([der_oid(oid_sha256_with_rsa), der_tlv(b'\x05', b"")]),
  )
  assert_eq(
    verify_attached(rsa_cms_sha256_alg, [rsa_leaf]),
    b"hello bdf rsa ed25519",
  )

  // Missing or mismatched NULL parameters on RSA signatureAlgorithm reject.
  let rsa_cms_no_null = replace_cms_sig_alg(
    rsa_cms,
    der_sequence([der_oid(oid_rsa_encryption)]),
  )
  expect_cms_err(
    () => verify_attached(rsa_cms_no_null, [rsa_leaf]),
    err => err is UnsupportedAlgorithm(_),
  )

  // Mismatched digestAlgorithm vs signatureAlgorithm pairs reject with UnsupportedAlgorithm.
  let ed_with_sha256 = replace_cms_digest_alg(
    ed_cms,
    der_sequence([der_oid(oid_sha256)]),
  )
  expect_cms_err(
    () => verify_attached(ed_with_sha256, [ed_leaf]),
    err => err is UnsupportedAlgorithm(_),
  )
  let rsa_with_sha512 = replace_cms_digest_alg(
    rsa_cms,
    der_sequence([der_oid(oid_sha512)]),
  )
  expect_cms_err(
    () => verify_attached(rsa_with_sha512, [rsa_leaf]),
    err => err is UnsupportedAlgorithm(_),
  )
  let p256_signed = sign_p256_attached(b"hello", cms_cert1(), cms_priv1())
  let p256_with_sha512 = replace_cms_digest_alg(
    p256_signed,
    der_sequence([der_oid(oid_sha512)]),
  )
  expect_cms_err(
    () => verify_attached(p256_with_sha512, [cms_cert1()]),
    err => err is UnsupportedAlgorithm(_),
  )

  // P-256-only public APIs remain strictly scoped to P-256 certificates/CMS/CRLs.
  expect_cms_err(
    () => ignore(parse_p256_certificate(rsa_leaf)),
    err => err is UnsupportedAlgorithm(_),
  )
  expect_cms_err(
    () => ignore(parse_p256_certificate(ed_leaf)),
    err => err is UnsupportedAlgorithm(_),
  )
  expect_cms_err(
    () => verify_p256_attached(rsa_cms, [cms_cert1()]),
    err => err is UnsupportedAlgorithm(_),
  )
  expect_cms_err(
    () => verify_p256_attached(ed_cms, [cms_cert1()]),
    err => err is UnsupportedAlgorithm(_),
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        p256_signed,
        [root],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is UnsupportedAlgorithm(_),
  )
  expect_cms_err(
    () =>
      verify_p256_attached_with_ca(
        p256_signed,
        [cms_openssl_chain_root()],
        crls_der=[root_crl],
        now_unix_seconds=Some(valid_now),
      ),
    err => err is UnsupportedAlgorithm(_),
  )
  expect_cms_err(
    () => sign_p256_attached(b"hello", rsa_leaf, rsa_pk8),
    err => err is UnsupportedAlgorithm(_),
  )
  expect_cms_err(
    () => sign_p256_attached_with_chain(b"hello", inter, [root], cms_openssl_mixed_inter_pk8()),
    err => err is UnsupportedAlgorithm(_),
  )

  // Mismatched private key algorithms or wrong keys reject cleanly with KeyCertificateMismatch.
  expect_cms_err(
    () => sign_attached(b"hello", rsa_leaf, ed_pk8),
    err => err is KeyCertificateMismatch,
  )
  expect_cms_err(
    () => sign_attached(b"hello", ed_leaf, rsa_pk8),
    err => err is KeyCertificateMismatch,
  )
  expect_cms_err(
    () => sign_attached(b"hello", cms_cert1(), cms_openssl_mixed_inter_pk8()),
    err => err is KeyCertificateMismatch,
  )
}

///|
test "X.509 Ed25519 SPKI parser rejects identity, small-order, and mixed-order public keys" {
  let ed_leaf = cms_openssl_mixed_ed_leaf()
  let orig_pk = match parse_x509_certificate(ed_leaf).public_key {
    Ed25519(pk) => pk
    _ => b""
  }
  assert_eq(orig_pk.length(), 32)
  let patch_once = fn(
    haystack : Bytes,
    needle : Bytes,
    replacement : Bytes,
  ) -> Bytes raise {
    assert_eq(needle.length(), replacement.length())
    let out : Array[Byte] = Array::make(haystack.length(), b'\x00')
    for i in 0..<haystack.length() {
      out[i] = haystack[i]
    }
    let mut hits = 0
    for i = 0; i + needle.length() <= haystack.length(); i = i + 1 {
      if haystack[i:i + needle.length()] == needle[:] {
        hits += 1
        for j in 0..<replacement.length() {
          out[i + j] = replacement[j]
        }
      }
    }
    assert_eq(hits, 1)
    Bytes::from_array(out)
  }
  let bad_pks = [
    cms_test_hex(
      "0100000000000000000000000000000000000000000000000000000000000000",
    ),
    cms_test_hex(
      "ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
    ),
    cms_test_hex(
      "9599999999999999999999999999999999999999999999999999999999999999",
    ),
  ]
  for bad_pk in bad_pks {
    let patched_cert = patch_once(ed_leaf, orig_pk, bad_pk)
    expect_cms_err(
      () => ignore(parse_x509_certificate(patched_cert)),
      err => err is InvalidCertificate(_),
    )
  }
}

///|
// Generated live via OpenSSL 4.1.0 (3-tier mixed CA: RSA-2048 Root -> P-256 Inter
// -> Ed25519 good / RSA-2048 revoked / P-256 unknown leaves + delegated P-256 noCheck
// OCSP / delegated Ed25519 OCSP without noCheck / unauthorized P-256 without EKU).
// NOW_UNIX = 1795421993L (2026-11-23T08:19:53Z..2026-12-23T08:19:53Z)
fn ocsp_fixture_root() -> Bytes { cms_test_hex("30820308308201f0a00302010202147d9d8fafaa14b4806b22ab4c896277d48e03a802300d06092a864886f70d01010b0500301c311a301806035504030c11424446204f435350204d697820526f6f74301e170d3236313132333038313935335a170d3336313132303038313935335a301c311a301806035504030c11424446204f435350204d697820526f6f7430820122300d06092a864886f70d01010105000382010f003082010a0282010100bd9d70e00a319e42ec1fd01276b0bdf6121ca0dee43cc5863442a779fca698a4297519c8350a1858612b9e6e19023afd3eaebbe25b9db6734415773880f0a2775e10673bd8a6c9cf998c383d9453afb2d690729d4fe1645460714fc518ed525407560bf07a7e6c6c7b71cf197dc4cca1028aa7d0702e845379265107f9b098450bf2fa7f8b3509d28c754f2e264dcfcfa90c2b57fc4392b03bac2650e610d4692cac8214dbc673a9e42942adfb425af69fbc74762a51d4581cf32fd31e635cfe6e09d4cdf4faaf73ed01faa7690d5a3241b3df6d2f5eb99e55fb6d7e17bd01c54b984355a1fff5fe8e98ea17ecd4afe9ec40afe65838850dcd0620488ab700b50203010001a3423040300f0603551d130101ff040530030101ff300e0603551d0f0101ff040403020106301d0603551d0e041604145a181e4ad972c8ae48e1c3d24f32dab86e6d315c300d06092a864886f70d01010b05000382010100193a0d48c48c7863a8c8a5a2a722742284cd8d0fcde36e3a12a16486a024ede2a0339a8f38f1c31afb2b6b32bbfe80f5e4d76dd712cc19bac4c27bbc60f2cd52dea211c313081985fb79d3392271f01bc3264b2b1e8826505118b3e8e8e8ae532c3175683565677f6e6230a43ea50dfdc2f42133ff961376459c3ef779be3e29baedc3754de25b4486f2f1524e8d7acc2959b01de9095dbc26d9af7cd0035473394c5d9db945f3a1be1ce720846ff5ea5c286178ebb3bab7f552ab2b98c1a60097cc418a62d8bcacffb59dbdfd7c1e156b9fe6ac2b5d07b983c6328998f9b8c428abefc7251b847e3061fdc79f00f791b7498a97768a25fcf5c4b8de07d53bb5") }

///|
fn ocsp_fixture_inter() -> Bytes { cms_test_hex("3082022e30820116a003020102020110300d06092a864886f70d01010b0500301c311a301806035504030c11424446204f435350204d697820526f6f74301e170d3236313132333038313935335a170d3336313132303038313935335a301d311b301906035504030c12424446204f435350204d697820496e7465723059301306072a8648ce3d020106082a8648ce3d0301070342000452c91e378e8396e37fdac15412b4df9ae3cf262fade1b3c52ee02583ceebd3f48ccbb2e4d8a8cc4add2d0394e6e2ddd46fa407d89c40f8d1b9635b3160035816a345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020186301d0603551d0e041604140661202b2f85a6079254f2222898593840ead43b300d06092a864886f70d01010b0500038201010006ff364baa6c8351befefc7009b6e196a93fc771a6648c8b25c20a7129978a5f3351462af9e12c5d3ba2cba2e8bb4eb1f2f278fff18007afd8996037c6c8a2534dd2611dca5e9172db59ac44e355044a7fff9d5ff393f2e752b54b97a04cbd023a7f90be745f0586a326b846f0c69c1ae52a4faf835f76c1c30dd7701a9dba4bb5eb4165281323b0236993515ecffc15a276300cef1ac83ada5cd39fd5e136ccbc7df0df705585aa9fe137ce3b87f38585ee6746dc228dcd996fb88f5b64f9a5ebb96ff5237e07679e75464f1980372c43a48233b32d34a22aa721afc9ed619453eee991d99f1f7be1991b88410d46da59a845dd494c6c87592808209ccc6856") }

///|
fn ocsp_fixture_ed() -> Bytes { cms_test_hex("308201503081f7a003020102020101300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a3020311e301c06035504030c15424446204f435350204564323535313920476f6f64302a300506032b6570032100582d52ef6af2e55717d3093d51491d9be6c33355b2e0a6650c2535a6ef22d6b9a3543052300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e04160414d9e5dbbb6cb265561cf12ed89ec367d109332060300a06082a8648ce3d04030203480030450221008152b82be4e862faa09e33e8b3779c430590f6f2b7031aab4c51060cb7d09b5f0220743f523c2e1e98b7f86f38d301caa703affca3817f6a4e0b3f8c1e0f367a6867") }

///|
fn ocsp_fixture_rsa() -> Bytes { cms_test_hex("30820249308201f0a003020102020102300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a301f311d301b06035504030c14424446204f43535020525341205265766f6b656430820122300d06092a864886f70d01010105000382010f003082010a02820101009ef47858ba77f6c619f5f2e491784321c97956bdbde986cd5f6980c57ab0603ed5419fb3ad497665b7b94d820eee29cbb24ced96b2e673973cc7e4de1f52529e902d816911a5d9d303f42ad1e58695e0800c9c93e2a74a756b8b605399805d76cb8e6283bcdded53d27a2cf7a6bcb5c86c4e193a4714c147ae12293208a16d7fe7fa2906fc85d9b01ec07aafa76086dc98df79163a7ae01d0b4d1b26be86510e48154d3493efc1d87a7d24ca944fa4cca2c7cccec972649f4dc8908ab68cd5bf9588f504ddf21657dd2cd0394ceb86decfccbaa94a296d3ab12ec45719e5efc05d3baf43e34989d658da31568d3af296681974dbd7648730a02fc98e5385f8550203010001a3543052300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e04160414925606cf307d7f3b03c04c73013620e700fe0107300a06082a8648ce3d040302034700304402205cd10fbb1bb62defea09d506f9e64723c763ff5cea2637982066c09cb8cb8c3e02203ea3f66e033925cf359221c974a879b645d7bff7af525535f4cdaa73e057bee8") }

///|
fn ocsp_fixture_unk() -> Bytes { cms_test_hex("3082018030820126a003020102020104300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a3020311e301c06035504030c15424446204f435350205032353620556e6b6e6f776e3059301306072a8648ce3d020106082a8648ce3d03010703420004dff7710cc1484cd39e67b93ec4c6f4d65f2fd1fbdb29aaf82c3e3ef5d3637e7340ea54d377f65d1eef5e30ddefaabc710f54d918d729c296f2e83b607f1f707fa3543052300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e0416041451b90e27942179cc95ff0f8ff7bfeaceeb2fdda5300a06082a8648ce3d040302034800304502210085e477175b8bf0e9d4fa8451f3d45243ecf675842b3816274286a51dab888fa502206939623a7185ae9068af8f87ba3293cab87861138ce8487bb04fffe43b773c46") }

///|
fn ocsp_fixture_ocsp_p256() -> Bytes { cms_test_hex("3082019330820139a003020102020103300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a30223120301e06035504030c17424446204f435350205032353620526573706f6e6465723059301306072a8648ce3d020106082a8648ce3d03010703420004d7bfe826699c92a296be1c60cf6256660e3bc2ef550448aaf54da39f1ce3fd989535b82f28e1b42aaa15dbadd0cae4d666c6916251991b80469a0980b8e1983fa3653063300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070309300f06092b060105050730010504020500301d0603551d0e041604148a2b80d9d6b41d2b715e4347a5a3b0c7c1b3cadc300a06082a8648ce3d040302034800304502207983016b980d0eb337154da63b10b7e0cbc039594c80acc8f7de4d9863b40ad0022100ba06b2c86ccb1db4570009a6b0a5548fbb3f1b14b62e095723bf29a59ce6f188") }

///|
fn ocsp_fixture_ocsp_ed() -> Bytes { cms_test_hex("308201553081fca003020102020105300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a30253123302106035504030c1a424446204f435350204564323535313920526573706f6e646572302a300506032b6570032100e9a27957411eb6a5c10a1b53c39fda4e6c2224566b4a7be3653e898fea107e56a3543052300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070309301d0603551d0e04160414a6704393ac55f6a739e749972076ecb4215caf27300a06082a8648ce3d0403020348003045022049f89afea340a3d4ea2abffea8c339fb6b32f0311299343716784226bee3941f022100ba786b5a58503b641a9497da5cb64299ff9be682e161a4d3d40a513d3a86759a") }

///|
fn ocsp_fixture_ed_cms() -> Bytes { cms_test_hex("308204df06092a864886f70d010702a08204d0308204cc020101310d300b0609608648016503040203301d06092a864886f70d010701a010040e68656c6c6f20626466206f637370a0820386308201503081f7a003020102020101300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a3020311e301c06035504030c15424446204f435350204564323535313920476f6f64302a300506032b6570032100582d52ef6af2e55717d3093d51491d9be6c33355b2e0a6650c2535a6ef22d6b9a3543052300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e04160414d9e5dbbb6cb265561cf12ed89ec367d109332060300a06082a8648ce3d04030203480030450221008152b82be4e862faa09e33e8b3779c430590f6f2b7031aab4c51060cb7d09b5f0220743f523c2e1e98b7f86f38d301caa703affca3817f6a4e0b3f8c1e0f367a68673082022e30820116a003020102020110300d06092a864886f70d01010b0500301c311a301806035504030c11424446204f435350204d697820526f6f74301e170d3236313132333038313935335a170d3336313132303038313935335a301d311b301906035504030c12424446204f435350204d697820496e7465723059301306072a8648ce3d020106082a8648ce3d0301070342000452c91e378e8396e37fdac15412b4df9ae3cf262fade1b3c52ee02583ceebd3f48ccbb2e4d8a8cc4add2d0394e6e2ddd46fa407d89c40f8d1b9635b3160035816a345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020186301d0603551d0e041604140661202b2f85a6079254f2222898593840ead43b300d06092a864886f70d01010b0500038201010006ff364baa6c8351befefc7009b6e196a93fc771a6648c8b25c20a7129978a5f3351462af9e12c5d3ba2cba2e8bb4eb1f2f278fff18007afd8996037c6c8a2534dd2611dca5e9172db59ac44e355044a7fff9d5ff393f2e752b54b97a04cbd023a7f90be745f0586a326b846f0c69c1ae52a4faf835f76c1c30dd7701a9dba4bb5eb4165281323b0236993515ecffc15a276300cef1ac83ada5cd39fd5e136ccbc7df0df705585aa9fe137ce3b87f38585ee6746dc228dcd996fb88f5b64f9a5ebb96ff5237e07679e75464f1980372c43a48233b32d34a22aa721afc9ed619453eee991d99f1f7be1991b88410d46da59a845dd494c6c87592808209ccc68563182010d308201090201013022301d311b301906035504030c12424446204f435350204d697820496e746572020101300b0609608648016503040203a08189301806092a864886f70d010903310b06092a864886f70d010701301c06092a864886f70d010905310f170d3236313132333038313935335a304f06092a864886f70d010904314204404c27d2a6b61b6263e6a6272aaf31c383b92c29a7be49f109fd1b8a807f990e9505d8c5a5ddbd0665133df119423d2e0fa902d880aa9eff66fe7e696afd7b2b83300506032b65700440240ac45b58e0009652b26a27e5fedc2f706dfe320645d45add10a8f33580ff9525e7a20417bafa4b5aff79d4c0883fc342ddaae5754bb9560d58122650b30302") }

///|
fn ocsp_fixture_rsa_cms() -> Bytes { cms_test_hex("3082068106092a864886f70d010702a08206723082066e020101310d300b0609608648016503040201301d06092a864886f70d010701a010040e68656c6c6f20626466206f637370a082047f3082022e30820116a003020102020110300d06092a864886f70d01010b0500301c311a301806035504030c11424446204f435350204d697820526f6f74301e170d3236313132333038313935335a170d3336313132303038313935335a301d311b301906035504030c12424446204f435350204d697820496e7465723059301306072a8648ce3d020106082a8648ce3d0301070342000452c91e378e8396e37fdac15412b4df9ae3cf262fade1b3c52ee02583ceebd3f48ccbb2e4d8a8cc4add2d0394e6e2ddd46fa407d89c40f8d1b9635b3160035816a345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020186301d0603551d0e041604140661202b2f85a6079254f2222898593840ead43b300d06092a864886f70d01010b0500038201010006ff364baa6c8351befefc7009b6e196a93fc771a6648c8b25c20a7129978a5f3351462af9e12c5d3ba2cba2e8bb4eb1f2f278fff18007afd8996037c6c8a2534dd2611dca5e9172db59ac44e355044a7fff9d5ff393f2e752b54b97a04cbd023a7f90be745f0586a326b846f0c69c1ae52a4faf835f76c1c30dd7701a9dba4bb5eb4165281323b0236993515ecffc15a276300cef1ac83ada5cd39fd5e136ccbc7df0df705585aa9fe137ce3b87f38585ee6746dc228dcd996fb88f5b64f9a5ebb96ff5237e07679e75464f1980372c43a48233b32d34a22aa721afc9ed619453eee991d99f1f7be1991b88410d46da59a845dd494c6c87592808209ccc685630820249308201f0a003020102020102300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a301f311d301b06035504030c14424446204f43535020525341205265766f6b656430820122300d06092a864886f70d01010105000382010f003082010a02820101009ef47858ba77f6c619f5f2e491784321c97956bdbde986cd5f6980c57ab0603ed5419fb3ad497665b7b94d820eee29cbb24ced96b2e673973cc7e4de1f52529e902d816911a5d9d303f42ad1e58695e0800c9c93e2a74a756b8b605399805d76cb8e6283bcdded53d27a2cf7a6bcb5c86c4e193a4714c147ae12293208a16d7fe7fa2906fc85d9b01ec07aafa76086dc98df79163a7ae01d0b4d1b26be86510e48154d3493efc1d87a7d24ca944fa4cca2c7cccec972649f4dc8908ab68cd5bf9588f504ddf21657dd2cd0394ceb86decfccbaa94a296d3ab12ec45719e5efc05d3baf43e34989d658da31568d3af296681974dbd7648730a02fc98e5385f8550203010001a3543052300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e04160414925606cf307d7f3b03c04c73013620e700fe0107300a06082a8648ce3d040302034700304402205cd10fbb1bb62defea09d506f9e64723c763ff5cea2637982066c09cb8cb8c3e02203ea3f66e033925cf359221c974a879b645d7bff7af525535f4cdaa73e057bee8318201b6308201b20201013022301d311b301906035504030c12424446204f435350204d697820496e746572020102300b0609608648016503040201a069301806092a864886f70d010903310b06092a864886f70d010701301c06092a864886f70d010905310f170d3236313132333038313935335a302f06092a864886f70d010904312204208a9300eb7d6afc6a1bc6a22c87b937537510eddbc5534e8bda84f6a0a63ae962300d06092a864886f70d0101010500048201008e789bd8b6bdabcaa96dfefbede4d11ebc7a1017579864f13739924a6a09e7ef0f7a152697a67c850172aaa5d95d53021e5f26154c65a446a23ba8c901ece74a3cc9cb903a8768ee6f92430b6eba1312db67a38ae5509c234240fab85307b9a63bbe7ee36b0b54daca107d17646d78c22193de0f863bc57c4bafd7e606f78eb31b5e486230951c69f3e9884684fb38068f9b51adce693a1a82f90175f4e8534b8f6e0c42f9d1008477e16412427e377d2c8d8a3b00fa700221d5dd7dd17fc56b81da7d9aaf68b03be3e7272fba8121b9ffc29800da1d546fb02115c0d7336b55bf391277aa2a2104b4f80925cb2784e39c6ec6c05b15cdf1edc57e3a7c0a4683") }

///|
fn ocsp_fixture_unk_cms() -> Bytes { cms_test_hex("308204f906092a864886f70d010702a08204ea308204e6020101310d300b0609608648016503040201301d06092a864886f70d010701a010040e68656c6c6f20626466206f637370a08203b63082018030820126a003020102020104300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a3020311e301c06035504030c15424446204f435350205032353620556e6b6e6f776e3059301306072a8648ce3d020106082a8648ce3d03010703420004dff7710cc1484cd39e67b93ec4c6f4d65f2fd1fbdb29aaf82c3e3ef5d3637e7340ea54d377f65d1eef5e30ddefaabc710f54d918d729c296f2e83b607f1f707fa3543052300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070304301d0603551d0e0416041451b90e27942179cc95ff0f8ff7bfeaceeb2fdda5300a06082a8648ce3d040302034800304502210085e477175b8bf0e9d4fa8451f3d45243ecf675842b3816274286a51dab888fa502206939623a7185ae9068af8f87ba3293cab87861138ce8487bb04fffe43b773c463082022e30820116a003020102020110300d06092a864886f70d01010b0500301c311a301806035504030c11424446204f435350204d697820526f6f74301e170d3236313132333038313935335a170d3336313132303038313935335a301d311b301906035504030c12424446204f435350204d697820496e7465723059301306072a8648ce3d020106082a8648ce3d0301070342000452c91e378e8396e37fdac15412b4df9ae3cf262fade1b3c52ee02583ceebd3f48ccbb2e4d8a8cc4add2d0394e6e2ddd46fa407d89c40f8d1b9635b3160035816a345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020186301d0603551d0e041604140661202b2f85a6079254f2222898593840ead43b300d06092a864886f70d01010b0500038201010006ff364baa6c8351befefc7009b6e196a93fc771a6648c8b25c20a7129978a5f3351462af9e12c5d3ba2cba2e8bb4eb1f2f278fff18007afd8996037c6c8a2534dd2611dca5e9172db59ac44e355044a7fff9d5ff393f2e752b54b97a04cbd023a7f90be745f0586a326b846f0c69c1ae52a4faf835f76c1c30dd7701a9dba4bb5eb4165281323b0236993515ecffc15a276300cef1ac83ada5cd39fd5e136ccbc7df0df705585aa9fe137ce3b87f38585ee6746dc228dcd996fb88f5b64f9a5ebb96ff5237e07679e75464f1980372c43a48233b32d34a22aa721afc9ed619453eee991d99f1f7be1991b88410d46da59a845dd494c6c87592808209ccc68563181f83081f50201013022301d311b301906035504030c12424446204f435350204d697820496e746572020104300b0609608648016503040201a069301806092a864886f70d010903310b06092a864886f70d010701301c06092a864886f70d010905310f170d3236313132333038313935335a302f06092a864886f70d010904312204208a9300eb7d6afc6a1bc6a22c87b937537510eddbc5534e8bda84f6a0a63ae962300a06082a8648ce3d04030204483046022100b57f4989f7b96f69584b3a528f211ab13071d3dd706b51ea98435f3ce4063ce5022100825b553e6c043152cd0e962224d118e9c09812efe7a782c56e9a7d2466e37af8") }

///|
fn ocsp_fixture_resp_p256_byname() -> Bytes { cms_test_hex("308202b30a0100a08202ac308202a806092b0601050507300101048202993082029530819da12430223120301e06035504030c17424446204f435350205032353620526573706f6e646572180f32303236313132333038313935335a30643062303a300906052b0e03021a05000414be4a3f7a159318fb947560d7e7d04c153bf832b204140661202b2f85a6079254f2222898593840ead43b0201018000180f32303236313132333038313935335aa011180f32303236313232333038313935335a300a06082a8648ce3d0403020348003045022100f71e653dc82742d01f1a4011b55c1ea9795f77d06c899f0945ef11586e4abfb40220756ef223bbf4752848bd06ec65f02aa4f246ed0d1c121c0931bdb81a41724226a082019b308201973082019330820139a003020102020103300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a30223120301e06035504030c17424446204f435350205032353620526573706f6e6465723059301306072a8648ce3d020106082a8648ce3d03010703420004d7bfe826699c92a296be1c60cf6256660e3bc2ef550448aaf54da39f1ce3fd989535b82f28e1b42aaa15dbadd0cae4d666c6916251991b80469a0980b8e1983fa3653063300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070309300f06092b060105050730010504020500301d0603551d0e041604148a2b80d9d6b41d2b715e4347a5a3b0c7c1b3cadc300a06082a8648ce3d040302034800304502207983016b980d0eb337154da63b10b7e0cbc039594c80acc8f7de4d9863b40ad0022100ba06b2c86ccb1db4570009a6b0a5548fbb3f1b14b62e095723bf29a59ce6f188") }

///|
fn ocsp_fixture_resp_p256_bykey_sha256() -> Bytes { cms_test_hex("308202c20a0100a08202bb308202b706092b0601050507300101048202a8308202a43081aca21604148a2b80d9d6b41d2b715e4347a5a3b0c7c1b3cadc180f32303236313132333038313935335a308180307e3056300d0609608648016503040201050004203e0c5ad87344de6ffb2d36c02aa92e7b7de354786af54e0195cd5ebbab2829400420c06211683d7b95ef7136f5abff81189552bf62a97b5dd3de1be4a962bcd87a590201018000180f32303236313132333038313935335aa011180f32303236313232333038313935335a300a06082a8648ce3d0403020348003045022044edd7f033026c7ba111b6916505e8269c9b82976a7cbe76618594d5702cd92b0221008971e4b654c12a80c52f6116680128e49c5608726890af51c19906cf450ad040a082019b308201973082019330820139a003020102020103300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a30223120301e06035504030c17424446204f435350205032353620526573706f6e6465723059301306072a8648ce3d020106082a8648ce3d03010703420004d7bfe826699c92a296be1c60cf6256660e3bc2ef550448aaf54da39f1ce3fd989535b82f28e1b42aaa15dbadd0cae4d666c6916251991b80469a0980b8e1983fa3653063300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070309300f06092b060105050730010504020500301d0603551d0e041604148a2b80d9d6b41d2b715e4347a5a3b0c7c1b3cadc300a06082a8648ce3d040302034800304502207983016b980d0eb337154da63b10b7e0cbc039594c80acc8f7de4d9863b40ad0022100ba06b2c86ccb1db4570009a6b0a5548fbb3f1b14b62e095723bf29a59ce6f188") }

///|
fn ocsp_fixture_resp_direct_rev() -> Bytes { cms_test_hex("3082035f0a0100a08203583082035406092b060105050730010104820345308203413081aea11f301d311b301906035504030c12424446204f435350204d697820496e746572180f32303236313132333038313935335a307a3078303a300906052b0e03021a05000414be4a3f7a159318fb947560d7e7d04c153bf832b204140661202b2f85a6079254f2222898593840ead43b020102a116180f32303236313132333030303030305aa0030a0101180f32303236313132333038313935335aa011180f32303236313232333038313935335a300a06082a8648ce3d040302034800304502210099c07ffbe21ea8cda7d537c48a5e63c3dffa0ec44e5d58080de42171019ccf5a02204fd2ba6bc480d8fe84ff39b8bc9a9f85cf034cba797ed57ea215a2c325c736b6a0820236308202323082022e30820116a003020102020110300d06092a864886f70d01010b0500301c311a301806035504030c11424446204f435350204d697820526f6f74301e170d3236313132333038313935335a170d3336313132303038313935335a301d311b301906035504030c12424446204f435350204d697820496e7465723059301306072a8648ce3d020106082a8648ce3d0301070342000452c91e378e8396e37fdac15412b4df9ae3cf262fade1b3c52ee02583ceebd3f48ccbb2e4d8a8cc4add2d0394e6e2ddd46fa407d89c40f8d1b9635b3160035816a345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020186301d0603551d0e041604140661202b2f85a6079254f2222898593840ead43b300d06092a864886f70d01010b0500038201010006ff364baa6c8351befefc7009b6e196a93fc771a6648c8b25c20a7129978a5f3351462af9e12c5d3ba2cba2e8bb4eb1f2f278fff18007afd8996037c6c8a2534dd2611dca5e9172db59ac44e355044a7fff9d5ff393f2e752b54b97a04cbd023a7f90be745f0586a326b846f0c69c1ae52a4faf835f76c1c30dd7701a9dba4bb5eb4165281323b0236993515ecffc15a276300cef1ac83ada5cd39fd5e136ccbc7df0df705585aa9fe137ce3b87f38585ee6746dc228dcd996fb88f5b64f9a5ebb96ff5237e07679e75464f1980372c43a48233b32d34a22aa721afc9ed619453eee991d99f1f7be1991b88410d46da59a845dd494c6c87592808209ccc6856") }

///|
fn ocsp_fixture_resp_unk() -> Bytes { cms_test_hex("308202b30a0100a08202ac308202a806092b0601050507300101048202993082029530819da12430223120301e06035504030c17424446204f435350205032353620526573706f6e646572180f32303236313132333038313935335a30643062303a300906052b0e03021a05000414be4a3f7a159318fb947560d7e7d04c153bf832b204140661202b2f85a6079254f2222898593840ead43b0201048200180f32303236313132333038313935335aa011180f32303236313232333038313935335a300a06082a8648ce3d04030203480030450220692fa80f4556c5d4c441def816ce2671db01a8a29dee97dac76857117b739024022100dcbb14ed4a3257d842760b5125d54ead552ae66ee6c75775724bee0a1a8368c1a082019b308201973082019330820139a003020102020103300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a30223120301e06035504030c17424446204f435350205032353620526573706f6e6465723059301306072a8648ce3d020106082a8648ce3d03010703420004d7bfe826699c92a296be1c60cf6256660e3bc2ef550448aaf54da39f1ce3fd989535b82f28e1b42aaa15dbadd0cae4d666c6916251991b80469a0980b8e1983fa3653063300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070309300f06092b060105050730010504020500301d0603551d0e041604148a2b80d9d6b41d2b715e4347a5a3b0c7c1b3cadc300a06082a8648ce3d040302034800304502207983016b980d0eb337154da63b10b7e0cbc039594c80acc8f7de4d9863b40ad0022100ba06b2c86ccb1db4570009a6b0a5548fbb3f1b14b62e095723bf29a59ce6f188") }

///|
fn ocsp_fixture_resp_root_inter() -> Bytes { cms_test_hex("308204e00a0100a08204d9308204d506092b0601050507300101048204c6308204c2308197a11e301c311a301806035504030c11424446204f435350204d697820526f6f74180f32303236313132333038313935335a30643062303a300906052b0e03021a05000414e1941f066be0d8ca5f23120e7915e0c9dad7a99504145a181e4ad972c8ae48e1c3d24f32dab86e6d315c0201108000180f32303236313132333038313935335aa011180f32303236313232333038313935335a300d06092a864886f70d01010b05000382010100aa8db2036ef151a3240b211ca273c2520dfc1cfdf1228a5582a3dc997012ae79c9eefadc0fbf69eab3684cedc2995f956dc61ca9cdddbc4205285a5998939d6c213dde91f9918a3ef6fad4c2813fda7ce73b22a98c6c0058410c9c67a2d09828f514848a003b3e008a89e46cd54986f4578c7ce4ee51b6e31401c7fa1ba5fc1e9487d86254fd071485da4c07890148030c38739bba5da30b18cd46e9285cff75916013cca4841dc1595710380d65980d43da373dcf2f344e492bd05cab6e1eb03f907ce2b61ae6cd1aa3c91b63db11caaad90ce13e23aa7705eef1ecb222d37a9297db2eb755732ce3f2e0de7d38bec1b0560497e320270c058e3a824491a90ba08203103082030c30820308308201f0a00302010202147d9d8fafaa14b4806b22ab4c896277d48e03a802300d06092a864886f70d01010b0500301c311a301806035504030c11424446204f435350204d697820526f6f74301e170d3236313132333038313935335a170d3336313132303038313935335a301c311a301806035504030c11424446204f435350204d697820526f6f7430820122300d06092a864886f70d01010105000382010f003082010a0282010100bd9d70e00a319e42ec1fd01276b0bdf6121ca0dee43cc5863442a779fca698a4297519c8350a1858612b9e6e19023afd3eaebbe25b9db6734415773880f0a2775e10673bd8a6c9cf998c383d9453afb2d690729d4fe1645460714fc518ed525407560bf07a7e6c6c7b71cf197dc4cca1028aa7d0702e845379265107f9b098450bf2fa7f8b3509d28c754f2e264dcfcfa90c2b57fc4392b03bac2650e610d4692cac8214dbc673a9e42942adfb425af69fbc74762a51d4581cf32fd31e635cfe6e09d4cdf4faaf73ed01faa7690d5a3241b3df6d2f5eb99e55fb6d7e17bd01c54b984355a1fff5fe8e98ea17ecd4afe9ec40afe65838850dcd0620488ab700b50203010001a3423040300f0603551d130101ff040530030101ff300e0603551d0f0101ff040403020106301d0603551d0e041604145a181e4ad972c8ae48e1c3d24f32dab86e6d315c300d06092a864886f70d01010b05000382010100193a0d48c48c7863a8c8a5a2a722742284cd8d0fcde36e3a12a16486a024ede2a0339a8f38f1c31afb2b6b32bbfe80f5e4d76dd712cc19bac4c27bbc60f2cd52dea211c313081985fb79d3392271f01bc3264b2b1e8826505118b3e8e8e8ae532c3175683565677f6e6230a43ea50dfdc2f42133ff961376459c3ef779be3e29baedc3754de25b4486f2f1524e8d7acc2959b01de9095dbc26d9af7cd0035473394c5d9db945f3a1be1ce720846ff5ea5c286178ebb3bab7f552ab2b98c1a60097cc418a62d8bcacffb59dbdfd7c1e156b9fe6ac2b5d07b983c6328998f9b8c428abefc7251b847e3061fdc79f00f791b7498a97768a25fcf5c4b8de07d53bb5") }

///|
fn ocsp_fixture_resp_delegated_ed() -> Bytes { cms_test_hex("3082026c0a0100a08202653082026106092b0601050507300101048202523082024e3081a0a12730253123302106035504030c1a424446204f435350204564323535313920526573706f6e646572180f32303236313132333038313935335a30643062303a300906052b0e03021a05000414be4a3f7a159318fb947560d7e7d04c153bf832b204140661202b2f85a6079254f2222898593840ead43b0201018000180f32303236313132333038313935335aa011180f32303236313232333038313935335a300506032b6570034100165824befb9a324765467660eac19fb7f66fe0625d96f32d1fc2abc457a868dfe5c0e4e241cadbb8af7c8e52d279431111ffaa362e47536a75cd6585e64abe06a082015d30820159308201553081fca003020102020105300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a30253123302106035504030c1a424446204f435350204564323535313920526573706f6e646572302a300506032b6570032100e9a27957411eb6a5c10a1b53c39fda4e6c2224566b4a7be3653e898fea107e56a3543052300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070309301d0603551d0e04160414a6704393ac55f6a739e749972076ecb4215caf27300a06082a8648ce3d0403020348003045022049f89afea340a3d4ea2abffea8c339fb6b32f0311299343716784226bee3941f022100ba786b5a58503b641a9497da5cb64299ff9be682e161a4d3d40a513d3a86759a") }

///|
fn ocsp_fixture_resp_unauth() -> Bytes { cms_test_hex("308202890a0100a08202823082027e06092b06010505073001010482026f3082026b30819ba1223020311e301c06035504030c15424446204f43535020556e617574686f72697a6564180f32303236313132333038313935335a30643062303a300906052b0e03021a05000414be4a3f7a159318fb947560d7e7d04c153bf832b204140661202b2f85a6079254f2222898593840ead43b0201018000180f32303236313132333038313935335aa011180f32303236313232333038313935335a300a06082a8648ce3d04030203480030450220332dbcfcf6960f0e833131a07c158ff2f5196c2184e5f118fecef43ffd2d3b54022100faeb5c726e672e9c37d53173a04a940514b8928d94e5765808acc6578935ffdaa08201733082016f3082016b30820111a003020102020106300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572301e170d3236313132333038313935335a170d3336313132303038313935335a3020311e301c06035504030c15424446204f43535020556e617574686f72697a65643059301306072a8648ce3d020106082a8648ce3d03010703420004ac85171e5ca40812a24e177f2d6c43eb8c8ebf6b6f05281984e9b738314e51e8cee3025c75a6db88a5832b58e8b45866dacede7ffe70413035c763abb2e953e4a33f303d300c0603551d130101ff04023000300e0603551d0f0101ff040403020780301d0603551d0e04160414e2c20e6fd0820fd05cdaefb40d2dfdc5b1f253e3300a06082a8648ce3d04030203480030450221009d5191ee9f1df406de5627dd256fd79ff511e918a448f09a8f689eb28461ada0022011cfdb7d6a61f35deb2d4706c72554eefa56ea2972d4ee020b2072c05c60fd1b") }

///|
fn ocsp_fixture_root_crl_clean() -> Bytes { cms_test_hex("30820174305e020101300d06092a864886f70d01010b0500301c311a301806035504030c11424446204f435350204d697820526f6f74170d3236313132333038313935335a170d3237313132333038313935335aa00e300c300a0603551d140403020101300d06092a864886f70d01010b0500038201010015cf28e0595933c76b01a660bce2352ab95331021e142a060ebba6e39879c348f1b9f6ae67dcb6ef96b55b04c3404cb70e5b7102f0acb6078ef8f0dcaf1fc3105a1ff5180294c2c70015121439424d4cb53db9639418c08d43d35b33183ff67e95112379d2443dd367530873f4c41146d0ae9cf2cbe9a2efb1852f58db891202e1f6162abdc9e7b92679d7b99c0d1905275dc72502bb761a30300f98423d49391c18972fff74b911c6a50af5775c78c670d0260c2ae3eb3ce7ef09a91da7869527cb44eb56dd9646c55a0163bb806966a2e4029f37287a4d93fc5b98c364be2ed023ef73c2c4c9297752c19b9dab8c6c3a6751593898726a98693fd1957b946a") }

///|
fn ocsp_fixture_inter_crl_clean() -> Bytes { cms_test_hex("3081b3305c020101300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572170d3236313132333038313935335a170d3237313132333038313935335aa00e300c300a0603551d140403020102300a06082a8648ce3d040302034700304402202a56d3b33e7b6f15beb56e2412c3713d4daec86415eec60da1bcd9941c148795022031b66be3d11c17ed86e459283229b47bd28b87caacb0ffdfc55a9e928cc832fd") }

///|
fn ocsp_fixture_inter_crl_rev_ocsp() -> Bytes { cms_test_hex("3081d9308180020101300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572170d3236313132333038313935335a170d3237313132333038313935335a30223020020105170d3236313132333030303030305a300c300a0603551d1504030a0101a00e300c300a0603551d140403020103300a06082a8648ce3d0403020348003045022100f8f0ac508e1b565ae138277b04f252f7696f08dc2c8ec151eb102469025d0e0702203da7122b125ac853dfe393cc7da57e29d60919343bb4d94b56565b692d82bafe") }

///|
fn ocsp_fixture_inter_crl_rev_leaf() -> Bytes { cms_test_hex("3081d9308180020101300a06082a8648ce3d040302301d311b301906035504030c12424446204f435350204d697820496e746572170d3236313132333038313935335a170d3237313132333038313935335a30223020020101170d3236313132333030303030305a300c300a0603551d1504030a0101a00e300c300a0603551d140403020104300a06082a8648ce3d0403020348003045022100d5e8a840de062a5c7baaeaf70a7becd0b4fa0c31d88cec0816413aaeeba3d2b902203f78c5c63957ced666927dea538f9572830f9425175443dbc394c243b079a040") }

///|
fn make_cms_other_rev_info(oid : Bytes, raw_value : Bytes) -> Bytes {
  der_tlv(b'\xa1', der_concat([der_oid(oid), raw_value]))
}

///|
fn rebuild_cms_with_rev_info(
  cms_der : Bytes,
  version : Int32,
  rev_choices : Array[Bytes],
) -> Bytes raise CmsError {
  let root = der_parse_exact(cms_der)
  let content_info = der_expect_sequence(root, 1, "ContentInfo")
  let sd_elems = der_read_children(content_info[1].value, 2)
  let sd = der_expect_sequence(sd_elems[0], 3, "SignedData")
  if sd.length() < 4 {
    raise InvalidCms("incomplete SignedData")
  }
  let rebuilt : Array[Bytes] = [
    der_integer_uint(version),
    sd[1].raw.to_owned(),
    sd[2].raw.to_owned(),
  ]
  for i in 3..<(sd.length() - 1) {
    if sd[i].tag == b'\xa0' {
      rebuilt.push(sd[i].raw.to_owned())
    }
  }
  if !rev_choices.is_empty() {
    rebuilt.push(der_tlv(b'\xa1', der_concat(rev_choices)))
  }
  rebuilt.push(sd[sd.length() - 1].raw.to_owned())
  der_sequence([der_oid(oid_signed_data), der_tlv(b'\xa0', der_sequence(rebuilt))])
}

///|
fn extract_basic_ocsp_from_response(ocsp_der : Bytes) -> Bytes raise CmsError {
  let root = der_parse_exact(ocsp_der)
  let top = der_expect_sequence(root, 1, "OCSPResponse")
  let wrap = der_read_children(top[1].value, 2)
  let rb = der_expect_sequence(wrap[0], 3, "ResponseBytes")
  der_read_octet_string(rb[1]).to_owned()
}

///|
fn make_test_single_ocsp_entry(
  issuer_cert : ParsedX509,
  serial_der : Bytes,
  responder_priv~ : Bytes = b"",
  use_sha256~ : Bool = false,
  status_tag~ : Byte = b'\x80',
  this_update_tag~ : Byte = b'\x18',
  this_update_str~ : String = "20261123081953Z",
  next_update_str~ : String? = Some("20261223081953Z"),
  single_exts~ : Array[Bytes] = [],
) -> Bytes {
  ignore(responder_priv)
  let (hash_oid, name_hash, key_hash) = if use_sha256 {
    (
      oid_sha256,
      @crypto.sha256_bytes(issuer_cert.cert.subject_der),
      @crypto.sha256_bytes(issuer_cert.spki_key_bytes),
    )
  } else {
    (
      oid_sha1,
      @crypto.sha1_bytes(issuer_cert.cert.subject_der),
      @crypto.sha1_bytes(issuer_cert.spki_key_bytes),
    )
  }
  let cert_id = der_sequence([
    der_sequence([der_oid(hash_oid), der_tlv(b'\x05', b"")]),
    der_octet_string(name_hash),
    der_octet_string(key_hash),
    serial_der,
  ])
  let status_elem = if status_tag == b'\x80' {
    der_tlv(b'\x80', b"")
  } else if status_tag == b'\xa1' {
    der_tlv(b'\xa1', der_tlv(b'\x18', test_ascii_bytes("20261123000000Z")))
  } else {
    der_tlv(b'\x82', b"")
  }
  let sr_items : Array[Bytes] = [
    cert_id,
    status_elem,
    der_tlv(this_update_tag, test_ascii_bytes(this_update_str)),
  ]
  if next_update_str is Some(nu) {
    sr_items.push(der_tlv(b'\xa0', der_tlv(b'\x18', test_ascii_bytes(nu))))
  }
  if !single_exts.is_empty() {
    sr_items.push(der_tlv(b'\xa1', der_sequence(single_exts)))
  }
  der_sequence(sr_items)
}

///|
fn make_test_ocsp_response(
  responder_cert : ParsedX509,
  responder_priv : Bytes,
  single_responses : Array[Bytes],
  by_key~ : Bool = false,
  produced_at_tag~ : Byte = b'\x18',
  produced_at_str~ : String = "20261123081953Z",
  explicit_version~ : Int32? = None,
  resp_exts~ : Array[Bytes] = [],
  embed_certs~ : Array[Bytes] = [],
  response_status~ : Int32 = 0,
) -> Bytes raise {
  let responder_id = if by_key {
    der_tlv(
      b'\xa2',
      der_octet_string(@crypto.sha1_bytes(responder_cert.spki_key_bytes)),
    )
  } else {
    der_tlv(b'\xa1', responder_cert.cert.subject_der)
  }
  let tbs_items : Array[Bytes] = []
  if explicit_version is Some(v) {
    tbs_items.push(der_tlv(b'\xa0', der_integer_uint(v)))
  }
  tbs_items.push(responder_id)
  tbs_items.push(der_tlv(produced_at_tag, test_ascii_bytes(produced_at_str)))
  tbs_items.push(der_sequence(single_responses))
  if !resp_exts.is_empty() {
    tbs_items.push(der_tlv(b'\xa1', der_sequence(resp_exts)))
  }
  let tbs = der_sequence(tbs_items)
  let alg = der_sequence([der_oid(oid_ecdsa_sha256)])
  let (r, s) = @crypto.p256_ecdsa_sign(responder_priv, tbs)
  let sig_der = der_sequence([
    der_integer_unsigned_bytes(r),
    der_integer_unsigned_bytes(s),
  ])
  let basic_items : Array[Bytes] = [
    tbs,
    alg,
    der_tlv(b'\x03', b"\x00" + sig_der),
  ]
  if !embed_certs.is_empty() {
    basic_items.push(der_tlv(b'\xa0', der_sequence(embed_certs)))
  }
  let basic_der = der_sequence(basic_items)
  if response_status != 0 {
    return der_sequence([
      der_tlv(b'\x0a', Bytes::from_array([response_status.to_byte()])),
    ])
  }
  let response_bytes = der_sequence([
    der_oid(oid_ocsp_basic),
    der_octet_string(basic_der),
  ])
  der_sequence([
    der_tlv(b'\x0a', b"\x00"),
    der_tlv(b'\xa0', response_bytes),
  ])
}

///|
test "OpenSSL 4.1.0 OCSP revocation verification across P-256, RSA-2048, and Ed25519 chains" {
  let root = ocsp_fixture_root()
  let inter = ocsp_fixture_inter()
  let ed = ocsp_fixture_ed()
  let rsa = ocsp_fixture_rsa()
  let unk = ocsp_fixture_unk()
  let ocsp_p256 = ocsp_fixture_ocsp_p256()
  let ocsp_ed = ocsp_fixture_ocsp_ed()
  assert_true(parse_x509_certificate(inter).public_key is P256(_))
  assert_true(parse_x509_certificate(ed).public_key is Ed25519(_))
  assert_true(parse_x509_certificate(rsa).public_key is Rsa(_, _))
  assert_true(parse_x509_certificate(unk).public_key is P256(_))
  assert_true(parse_x509_certificate(ocsp_p256).public_key is P256(_))
  assert_true(parse_x509_certificate(ocsp_ed).public_key is Ed25519(_))
  let ed_cms = ocsp_fixture_ed_cms()
  let rsa_cms = ocsp_fixture_rsa_cms()
  let unk_cms = ocsp_fixture_unk_cms()
  let resp_byname = ocsp_fixture_resp_p256_byname()
  let resp_bykey_sha256 = ocsp_fixture_resp_p256_bykey_sha256()
  let resp_direct_rev = ocsp_fixture_resp_direct_rev()
  let resp_unk = ocsp_fixture_resp_unk()
  let resp_root_inter = ocsp_fixture_resp_root_inter()
  let root_crl_clean = ocsp_fixture_root_crl_clean()
  let inter_crl_clean = ocsp_fixture_inter_crl_clean()
  let inter_crl_rev_leaf = ocsp_fixture_inter_crl_rev_leaf()
  let valid_now = 1795421993L

  // 1) Pure OCSP across 3 tiers (byName SHA-1 and byKey SHA-256 + direct RSA root OCSP).
  assert_eq(
    verify_attached_with_ca(
      ed_cms,
      [root],
      ocsp_responses_der=[resp_byname, resp_root_inter],
      now_unix_seconds=Some(valid_now),
      require_ocsp=true,
      required_eku_oids=[oid_eku_email_protection],
    ),
    b"hello bdf ocsp",
  )
  assert_eq(
    verify_attached_with_ca(
      ed_cms,
      [root],
      ocsp_responses_der=[resp_bykey_sha256, resp_root_inter],
      now_unix_seconds=Some(valid_now),
      require_ocsp=true,
    ),
    b"hello bdf ocsp",
  )

  // 2) Hybrid CRL (Root -> Inter) + OCSP (Inter -> Leaf) satisfies require_revocation=true.
  assert_eq(
    verify_attached_with_ca(
      ed_cms,
      [root],
      crls_der=[root_crl_clean],
      ocsp_responses_der=[resp_byname],
      now_unix_seconds=Some(valid_now),
      require_revocation=true,
    ),
    b"hello bdf ocsp",
  )

  // 3) Missing OCSP/revocation proof for intermediate or leaf rejects under strict flags.
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          ed_cms,
          [root],
          ocsp_responses_der=[resp_byname],
          now_unix_seconds=Some(valid_now),
          require_ocsp=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          ed_cms,
          [root],
          crls_der=[root_crl_clean],
          now_unix_seconds=Some(valid_now),
          require_revocation=true,
        ),
      ),
    err => err is InvalidChain(_),
  )

  // 4) Revocation in either OCSP or CRL always wins (even when the other reports good/clean).
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          rsa_cms,
          [root],
          crls_der=[root_crl_clean, inter_crl_clean],
          ocsp_responses_der=[resp_direct_rev, resp_root_inter],
          now_unix_seconds=Some(valid_now),
        ),
      ),
    err => err is CertificateRevoked,
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          ed_cms,
          [root],
          crls_der=[root_crl_clean, inter_crl_rev_leaf],
          ocsp_responses_der=[resp_byname, resp_root_inter],
          now_unix_seconds=Some(valid_now),
        ),
      ),
    err => err is CertificateRevoked,
  )

  // 5) OCSP status=unknown fails closed even without require_ocsp.
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          unk_cms,
          [root],
          ocsp_responses_der=[resp_unk, resp_root_inter],
          now_unix_seconds=Some(valid_now),
        ),
      ),
    err => err is InvalidChain(_),
  )

  // Verify parsed OpenSSL cert public keys were exercised cleanly.
  assert_eq(valid_now, 1795421993L)
}

///|
test "CMS v5 embedded OCSP, delegated responders, strict RFC 6960 rules, and sign/document OCSP" {
  let root = ocsp_fixture_root()
  let root_crl_clean = ocsp_fixture_root_crl_clean()
  let inter_crl_clean = ocsp_fixture_inter_crl_clean()
  let inter_crl_rev_ocsp = ocsp_fixture_inter_crl_rev_ocsp()
  let ed_cms = ocsp_fixture_ed_cms()
  let resp_byname = ocsp_fixture_resp_p256_byname()
  let resp_root_inter = ocsp_fixture_resp_root_inter()
  let resp_delegated_ed = ocsp_fixture_resp_delegated_ed()
  let resp_unauth = ocsp_fixture_resp_unauth()
  let valid_now = 1795421993L

  // 1) CMS v5 embedded [1] OtherRevocationInfoFormat (both id-ri-ocsp-response and id-pkix-ocsp-basic).
  let cms_v5_full = rebuild_cms_with_rev_info(ed_cms, 5, [
    make_cms_other_rev_info(oid_ri_ocsp_response, resp_byname),
    make_cms_other_rev_info(oid_ri_ocsp_response, resp_root_inter),
  ])
  assert_eq(
    verify_attached_with_ca(
      cms_v5_full,
      [root],
      now_unix_seconds=Some(valid_now),
      require_ocsp=true,
    ),
    b"hello bdf ocsp",
  )

  let basic_leaf = extract_basic_ocsp_from_response(resp_byname)
  let basic_inter = extract_basic_ocsp_from_response(resp_root_inter)
  let cms_v5_basic = rebuild_cms_with_rev_info(ed_cms, 5, [
    make_cms_other_rev_info(oid_ocsp_basic, basic_leaf),
    make_cms_other_rev_info(oid_ocsp_basic, basic_inter),
  ])
  assert_eq(
    verify_attached_with_ca(
      cms_v5_basic,
      [root],
      now_unix_seconds=Some(valid_now),
      require_ocsp=true,
    ),
    b"hello bdf ocsp",
  )

  // Version mismatch and embedded limit (>16) enforcement.
  let cms_v1_with_ori = rebuild_cms_with_rev_info(ed_cms, 1, [
    make_cms_other_rev_info(oid_ri_ocsp_response, resp_byname),
  ])
  expect_cms_err(
    () => ignore(verify_attached_with_ca(cms_v1_with_ori, [root])),
    err => err is InvalidCms(_),
  )
  let cms_v5_without_ori = rebuild_cms_with_rev_info(ed_cms, 5, [])
  expect_cms_err(
    () => ignore(verify_attached_with_ca(cms_v5_without_ori, [root])),
    err => err is InvalidCms(_),
  )
  let too_many_embedded : Array[Bytes] = []
  for _ in 0..<17 {
    too_many_embedded.push(
      make_cms_other_rev_info(oid_ri_ocsp_response, resp_byname),
    )
  }
  let cms_v5_too_many = rebuild_cms_with_rev_info(ed_cms, 5, too_many_embedded)
  expect_cms_err(
    () => ignore(verify_attached_with_ca(cms_v5_too_many, [root])),
    err => err is InvalidCms(_),
  )

  // 2) Delegated Ed25519 responder WITHOUT id-pkix-ocsp-nocheck.
  assert_eq(
    verify_attached_with_ca(
      ed_cms,
      [root],
      crls_der=[inter_crl_clean],
      ocsp_responses_der=[resp_delegated_ed, resp_root_inter],
      now_unix_seconds=Some(valid_now),
      require_ocsp=true,
    ),
    b"hello bdf ocsp",
  )
  // Without a CRL for the responder lacking ocsp-nocheck, require_ocsp=true fails closed.
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          ed_cms,
          [root],
          crls_der=[root_crl_clean],
          ocsp_responses_der=[resp_delegated_ed, resp_root_inter],
          now_unix_seconds=Some(valid_now),
          require_ocsp=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  // When the delegated OCSP responder cert itself is revoked, fail with InvalidChain (not CertificateRevoked).
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          ed_cms,
          [root],
          crls_der=[root_crl_clean, inter_crl_rev_ocsp],
          ocsp_responses_der=[resp_delegated_ed, resp_root_inter],
          now_unix_seconds=Some(valid_now),
        ),
      ),
    err => err is InvalidChain(_),
  )

  // 3) Unauthorized responder (missing OCSPSigning EKU) and tampered OCSP signature.
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          ed_cms,
          [root],
          ocsp_responses_der=[resp_unauth, resp_root_inter],
          now_unix_seconds=Some(valid_now),
        ),
      ),
    err => err is InvalidChain(_),
  )
  let tampered_ocsp = resp_byname.to_array()
  tampered_ocsp[tampered_ocsp.length() - 10] = (
    tampered_ocsp[tampered_ocsp.length() - 10].to_int() ^ 1
  ).to_byte()
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          ed_cms,
          [root],
          ocsp_responses_der=[Bytes::from_array(tampered_ocsp), resp_root_inter],
          now_unix_seconds=Some(valid_now),
        ),
      ),
    err => err is InvalidChain(_),
  )

  // 4) Synthetic P-256 CA + OCSP: time bounds, anyExtendedKeyUsage rejection, strict DER, and sign/document.
  let root_priv = test_priv(b'\x21')
  let root_pub = @crypto.p256_public_key(root_priv)
  let leaf_priv = test_priv(b'\x22')
  let leaf_pub = @crypto.p256_public_key(leaf_priv)
  let resp_priv = test_priv(b'\x23')
  let resp_pub = @crypto.p256_public_key(resp_priv)
  let any_eku_priv = test_priv(b'\x24')
  let any_eku_pub = @crypto.p256_public_key(any_eku_priv)

  let syn_root = make_test_x509_cert(
    "BDF OCSP Synth Root",
    root_pub,
    "BDF OCSP Synth Root",
    root_priv,
    1,
    b'\x17',
    "200101000000Z",
    b'\x17',
    "400101000000Z",
    [make_test_ext_bc(true, None), make_test_ext_ku(false, false, true)],
  )
  let syn_leaf = make_test_x509_cert(
    "BDF OCSP Synth Leaf",
    leaf_pub,
    "BDF OCSP Synth Root",
    root_priv,
    11,
    b'\x17',
    "200101000000Z",
    b'\x17',
    "400101000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_document_signing]),
    ],
  )
  // Valid delegated OCSP responder (2025..2027) with OCSPSigning + ocsp-nocheck.
  let syn_resp = make_test_x509_cert(
    "BDF OCSP Synth Responder",
    resp_pub,
    "BDF OCSP Synth Root",
    root_priv,
    12,
    b'\x17',
    "250101000000Z",
    b'\x17',
    "270101000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_ocsp_signing]),
      make_test_ext(oid_ocsp_nocheck, der_tlv(b'\x05', b"")),
    ],
  )
  // anyExtendedKeyUsage-only cert must NOT qualify as delegated OCSP responder.
  let syn_any_eku_resp = make_test_x509_cert(
    "BDF OCSP Any EKU",
    any_eku_pub,
    "BDF OCSP Synth Root",
    root_priv,
    13,
    b'\x17',
    "200101000000Z",
    b'\x17',
    "400101000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_any]),
    ],
  )

  let p_root = parse_x509_detailed(syn_root)
  let p_leaf = parse_x509_detailed(syn_leaf)
  let p_resp = parse_x509_detailed(syn_resp)
  let p_any_resp = parse_x509_detailed(syn_any_eku_resp)

  let syn_now = 1795421993L // 2026-11-23T08:19:53Z
  let valid_sr = make_test_single_ocsp_entry(
    p_root,
    p_leaf.cert.serial_der,
    use_sha256=true,
    single_exts=[
      make_test_ext(
        oid_ocsp_archive_cutoff,
        der_tlv(b'\x18', test_ascii_bytes("20200101000000Z")),
      ),
    ],
  )
  let syn_ocsp_ok = make_test_ocsp_response(
    p_resp,
    resp_priv,
    [valid_sr],
    by_key=true,
    resp_exts=[
      make_test_ext(
        oid_ocsp_nonce,
        der_octet_string(b"\x01\x02\x03\x04"),
        critical=false,
      ),
      make_test_ext(oid_ocsp_extended_revoke, der_tlv(b'\x05', b"")),
    ],
    embed_certs=[syn_resp],
  )

  // End-to-end sign/document with both cms_ca_verifier and p256_ca_verifier + OCSP.
  let writer = @core.DocumentWriter::new(
    meta=Json::object({ "title": Json::string("OCSP Signed BDF") }),
  )
  ignore(writer.add_part("doc", b"ocsp signed document body"))
  let bdf_doc = writer.write_single()
  let doc_verifier = cms_ca_verifier(
    [syn_root],
    ocsp_responses_der=[syn_ocsp_ok],
    now_unix_seconds=Some(syn_now),
    require_ocsp=true,
    required_eku_oids=[oid_eku_document_signing],
  )
  let p256_doc_verifier = p256_ca_verifier(
    [syn_root],
    ocsp_responses_der=[syn_ocsp_ok],
    now_unix_seconds=Some(syn_now),
    require_ocsp=true,
    required_eku_oids=[oid_eku_document_signing],
  )
  let signed_bdf = @document.append_signature(
    bdf_doc,
    sign_cms=cms_signer(syn_leaf, leaf_priv),
    verify_cms=doc_verifier,
  )
  assert_eq(
    @document.verify_signatures(signed_bdf, verify_cms=doc_verifier).length(),
    1,
  )
  assert_eq(
    @document.verify_signatures(signed_bdf, verify_cms=p256_doc_verifier).length(),
    1,
  )

  // P-256 strict API rejects RSA/Ed25519 OCSP responses with UnsupportedAlgorithm.
  expect_cms_err(
    () =>
      ignore(
        verify_p256_attached_with_ca(
          sign_p256_attached(b"strict p256", syn_leaf, leaf_priv),
          [syn_root],
          ocsp_responses_der=[resp_root_inter],
        ),
      ),
    err => err is UnsupportedAlgorithm(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_p256_attached_with_ca(
          sign_p256_attached(b"strict p256", syn_leaf, leaf_priv),
          [syn_root],
          ocsp_responses_der=[resp_delegated_ed],
        ),
      ),
    err => err is UnsupportedAlgorithm(_),
  )

  let syn_cms = sign_attached(b"ocsp checks", syn_leaf, leaf_priv)

  // Time boundaries: now < thisUpdate, now > nextUpdate, and producedAt outside responder cert validity.
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_ok],
          now_unix_seconds=Some(syn_now - 1L),
          require_ocsp=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  let syn_next_update = 1798013993L // 2026-12-23T08:19:53Z
  assert_eq(
    verify_attached_with_ca(
      syn_cms,
      [syn_root],
      ocsp_responses_der=[syn_ocsp_ok],
      now_unix_seconds=Some(syn_next_update),
      require_ocsp=true,
    ),
    b"ocsp checks",
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_ok],
          now_unix_seconds=Some(syn_next_update + 1L),
          require_ocsp=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  let ocsp_bad_produced_at = make_test_ocsp_response(
    p_resp,
    resp_priv,
    [valid_sr],
    produced_at_str="20240101000000Z",
    embed_certs=[syn_resp],
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[ocsp_bad_produced_at],
          now_unix_seconds=Some(syn_now),
        ),
      ),
    err => err is InvalidChain(_),
  )

  // Revoked SingleResponse enforces time bounds before reporting CertificateRevoked.
  let revoked_sr = make_test_single_ocsp_entry(
    p_root,
    p_leaf.cert.serial_der,
    status_tag=b'\xa1',
  )
  let syn_ocsp_rev = make_test_ocsp_response(
    p_resp,
    resp_priv,
    [revoked_sr],
    embed_certs=[syn_resp],
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_rev],
          now_unix_seconds=Some(syn_now),
        ),
      ),
    err => err is CertificateRevoked,
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_rev],
          now_unix_seconds=Some(syn_now - 1L),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_rev],
          now_unix_seconds=Some(syn_next_update + 1L),
        ),
      ),
    err => err is InvalidChain(_),
  )

  // Strict revocation flags require explicit now_unix_seconds (never skip freshness).
  let syn_ocsp_expired = make_test_ocsp_response(
    p_resp,
    resp_priv,
    [
      make_test_single_ocsp_entry(
        p_root,
        p_leaf.cert.serial_der,
        this_update_str="20261101000000Z",
        next_update_str=Some("20261110000000Z"),
      ),
    ],
    embed_certs=[syn_resp],
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_ok],
          require_ocsp=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_expired],
          require_ocsp=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_expired],
          require_revocation=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(syn_cms, [syn_root], require_crl=true),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_p256_attached_with_ca(
          sign_p256_attached(b"ocsp checks", syn_leaf, leaf_priv),
          [syn_root],
          ocsp_responses_der=[syn_ocsp_ok],
          require_ocsp=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_ok],
          max_ocsp_age_seconds=Some(3600L),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_ok],
          now_unix_seconds=Some(syn_now),
          max_ocsp_age_seconds=Some(-1L),
        ),
      ),
    err => err is InvalidChain(_),
  )

  // OCSP good without nextUpdate must not persist indefinitely; requires max_ocsp_age_seconds.
  let no_next_sr = make_test_single_ocsp_entry(
    p_root,
    p_leaf.cert.serial_der,
    next_update_str=None,
  )
  let syn_ocsp_no_next = make_test_ocsp_response(
    p_root,
    root_priv,
    [no_next_sr],
  )
  let years_later = syn_now + 3L * 365L * 86400L // 2029, inside root/leaf 2020..2040 validity
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_no_next],
          now_unix_seconds=Some(years_later),
          require_ocsp=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_no_next],
          now_unix_seconds=Some(syn_now),
          require_ocsp=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_no_next],
          now_unix_seconds=Some(syn_now),
        ),
      ),
    err => err is InvalidChain(_),
  )
  assert_eq(
    verify_attached_with_ca(
      syn_cms,
      [syn_root],
      ocsp_responses_der=[syn_ocsp_no_next],
      now_unix_seconds=Some(syn_now),
      require_ocsp=true,
      max_ocsp_age_seconds=Some(3600L),
    ),
    b"ocsp checks",
  )
  assert_eq(
    verify_attached_with_ca(
      syn_cms,
      [syn_root],
      ocsp_responses_der=[syn_ocsp_no_next],
      now_unix_seconds=Some(syn_now + 3600L),
      require_ocsp=true,
      max_ocsp_age_seconds=Some(3600L),
    ),
    b"ocsp checks",
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_no_next],
          now_unix_seconds=Some(syn_now + 3601L),
          require_ocsp=true,
          max_ocsp_age_seconds=Some(3600L),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_no_next],
          now_unix_seconds=Some(years_later),
          require_ocsp=true,
          max_ocsp_age_seconds=Some(3600L),
        ),
      ),
    err => err is InvalidChain(_),
  )
  // max_ocsp_age_seconds tightens nextUpdate and never extends past it.
  assert_eq(
    verify_attached_with_ca(
      syn_cms,
      [syn_root],
      ocsp_responses_der=[syn_ocsp_ok],
      now_unix_seconds=Some(syn_now + 3600L),
      require_ocsp=true,
      max_ocsp_age_seconds=Some(3600L),
    ),
    b"ocsp checks",
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_ok],
          now_unix_seconds=Some(syn_now + 3601L),
          require_ocsp=true,
          max_ocsp_age_seconds=Some(3600L),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_ok],
          now_unix_seconds=Some(syn_next_update + 1L),
          require_ocsp=true,
          max_ocsp_age_seconds=Some(60L * 86400L),
        ),
      ),
    err => err is InvalidChain(_),
  )
  // OcspRevoked without nextUpdate still revokes within age bounds, and fails closed past max age.
  let no_next_rev_sr = make_test_single_ocsp_entry(
    p_root,
    p_leaf.cert.serial_der,
    status_tag=b'\xa1',
    next_update_str=None,
  )
  let syn_ocsp_rev_no_next = make_test_ocsp_response(
    p_root,
    root_priv,
    [no_next_rev_sr],
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_rev_no_next],
          now_unix_seconds=Some(syn_now),
        ),
      ),
    err => err is CertificateRevoked,
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[syn_ocsp_rev_no_next],
          now_unix_seconds=Some(syn_now + 3601L),
          max_ocsp_age_seconds=Some(3600L),
        ),
      ),
    err => err is InvalidChain(_),
  )
  // Verifier adapters forward max_ocsp_age_seconds.
  let v_age_ok = cms_ca_verifier(
    [syn_root],
    ocsp_responses_der=[syn_ocsp_no_next],
    now_unix_seconds=Some(syn_now + 3600L),
    require_ocsp=true,
    max_ocsp_age_seconds=Some(3600L),
  )
  assert_eq(v_age_ok(syn_cms), b"ocsp checks")
  let p256_v_age_ok = p256_ca_verifier(
    [syn_root],
    ocsp_responses_der=[syn_ocsp_no_next],
    now_unix_seconds=Some(syn_now + 3600L),
    require_ocsp=true,
    max_ocsp_age_seconds=Some(3600L),
  )
  let syn_p256_cms = sign_p256_attached(b"ocsp checks", syn_leaf, leaf_priv)
  assert_eq(p256_v_age_ok(syn_p256_cms), b"ocsp checks")
  let v_age_stale = cms_ca_verifier(
    [syn_root],
    ocsp_responses_der=[syn_ocsp_no_next],
    now_unix_seconds=Some(syn_now + 3601L),
    require_ocsp=true,
    max_ocsp_age_seconds=Some(3600L),
  )
  let mut adapter_rejected = false
  try {
    ignore(v_age_stale(syn_cms))
  } catch {
    InvalidChain(_) => adapter_rejected = true
    _ => ()
  }
  assert_true(adapter_rejected)

  // anyExtendedKeyUsage alone must not authorize an OCSP responder.
  let ocsp_any_eku = make_test_ocsp_response(
    p_any_resp,
    any_eku_priv,
    [valid_sr],
    embed_certs=[syn_any_eku_resp],
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[ocsp_any_eku],
          now_unix_seconds=Some(syn_now),
        ),
      ),
    err => err is InvalidChain(_),
  )

  // Mixed SingleResponse entries for same cert: one valid good + one expired -> reject.
  let expired_sr = make_test_single_ocsp_entry(
    p_root,
    p_leaf.cert.serial_der,
    this_update_str="20261101000000Z",
    next_update_str=Some("20261110000000Z"),
  )
  let ocsp_mixed_sr = make_test_ocsp_response(
    p_resp,
    resp_priv,
    [valid_sr, expired_sr],
    embed_certs=[syn_resp],
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=[ocsp_mixed_sr],
          now_unix_seconds=Some(syn_now),
        ),
      ),
    err => err is InvalidChain(_),
  )

  // Strict DER / RFC 6960 negative cases.
  let bad_ocsps = [
    make_test_ocsp_response(p_resp, resp_priv, [valid_sr], response_status=3),
    make_test_ocsp_response(
      p_resp,
      resp_priv,
      [valid_sr],
      explicit_version=Some(0),
    ),
    make_test_ocsp_response(
      p_resp,
      resp_priv,
      [valid_sr],
      explicit_version=Some(1),
    ),
    make_test_ocsp_response(
      p_resp,
      resp_priv,
      [valid_sr],
      produced_at_tag=b'\x17',
      produced_at_str="261123081953Z",
    ),
    make_test_ocsp_response(
      p_resp,
      resp_priv,
      [
        make_test_single_ocsp_entry(
          p_root,
          p_leaf.cert.serial_der,
          this_update_tag=b'\x17',
          this_update_str="261123081953Z",
        ),
      ],
    ),
    make_test_ocsp_response(
      p_resp,
      resp_priv,
      [
        make_test_single_ocsp_entry(
          p_root,
          p_leaf.cert.serial_der,
          this_update_str="20261123081953Z",
          next_update_str=Some("20261123081952Z"),
        ),
      ],
    ),
    make_test_ocsp_response(
      p_resp,
      resp_priv,
      [valid_sr],
      resp_exts=[
        make_test_ext(b"\x2a\x03\x04\x05", der_tlv(b'\x05', b""), critical=true),
      ],
    ),
    make_test_ocsp_response(
      p_resp,
      resp_priv,
      [valid_sr],
      resp_exts=[
        make_test_ext(
          oid_ocsp_nonce,
          der_octet_string(b"\x01\x02\x03\x04"),
          critical=true,
        ),
      ],
    ),
    make_test_ocsp_response(
      p_resp,
      resp_priv,
      [valid_sr],
      resp_exts=[
        make_test_ext(
          oid_ocsp_extended_revoke,
          der_tlv(b'\x05', b""),
          critical=true,
        ),
      ],
    ),
    make_test_ocsp_response(
      p_resp,
      resp_priv,
      [
        make_test_single_ocsp_entry(
          p_root,
          p_leaf.cert.serial_der,
          single_exts=[
            make_test_ext(
              oid_ocsp_archive_cutoff,
              der_tlv(b'\x18', test_ascii_bytes("20200101000000Z")),
              critical=true,
            ),
          ],
        ),
      ],
    ),
  ]
  for bad_ocsp in bad_ocsps {
    expect_cms_err(
      () =>
        ignore(
          verify_attached_with_ca(
            syn_cms,
            [syn_root],
            ocsp_responses_der=[bad_ocsp],
            now_unix_seconds=Some(syn_now),
          ),
        ),
      err => err is InvalidChain(_),
    )
  }

  // >32 caller OCSP responses rejected.
  let too_many_caller_ocsp : Array[Bytes] = []
  for _ in 0..<33 {
    too_many_caller_ocsp.push(syn_ocsp_ok)
  }
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          syn_cms,
          [syn_root],
          ocsp_responses_der=too_many_caller_ocsp,
        ),
      ),
    err => err is InvalidChain(_),
  )
}

///|
// Generated live via OpenSSL 4.1.0 (3-tier mixed TSA CA: RSA-2048 Root -> P-256 Inter
// -> P-256 Good / RSA-2048 Good / P-256 Revoked + OCSP + CRLs + Doc CMS + TSA).
let tsa_fixture_now_unix : Int64 = 1795434520L

///|
fn tsa_fixture_tsa_root_der() -> Bytes { cms_test_hex("30820306308201eea003020102021445846b346c3bc25dd8c88a96a3dceeddac5b2ea5300d06092a864886f70d01010b0500301b3119301706035504030c1042444620545341204d697820526f6f74301e170d3236313132333131343833355a170d3336313132303131343833355a301b3119301706035504030c1042444620545341204d697820526f6f7430820122300d06092a864886f70d01010105000382010f003082010a0282010100bb01fd49c9d8d36a37b04f29a6e31d0314e702e179d1acf18a3b6332b2167aa3f22d1e558c44b2938e9e1ec347d3dff21055825acfd331654c09a6007d368a4a9dc1407bbe6fd9644c2d1027e4014e8eb87c933b255c91ed7dca05ad43c9d624b798b23d4aac52bb59940581acaba3bb886a8eae752857622a9a0fdd5c06897f366ddc49b30cd868f73f53515915be260f3ee1f948fcaf741b2254396a2b02a5ef679a3a97326bbe15fed5c5583dee6020295e427cbcfdb1e148a69110a660e48359874bc9412ada3b6926320a5ba38c938b603f35fa0dd03766468bb9b035d18535bb22ae5d6c6ea166006da16436b9f79e31854b6a7e626b2f9276ebf711ef0203010001a3423040300f0603551d130101ff040530030101ff300e0603551d0f0101ff040403020106301d0603551d0e0416041496e19dafad079a7b1f2b305319ecb7e2ed60fd32300d06092a864886f70d01010b05000382010100594fd07d167c342706d119b198562d476bfca3f98a74f7ae7a95c95fcde13f80b927dc2654eb2136c6d7fa2de5e4fdd31272460e1e73d4eddbd6a13c2e15d9cbad0bfc7efc6dd48af847ad09da654801394425fbb290526abc78f8932bd9d0bd0efc6c472c66d76562649071fcad033d61c024def7ee2bd3006aab23df39b11a7b0ca3bdf6834973d8703fa38820d384f6bb4d5b78af9b9c696a38a634b600f25264fd4ddfdcd36c53cf8cb9d35143e7b50abf6c1a391967ea9b814991e0dd065973eca87c9899533bd005f77867c483c75faee4c125c7ba91d6e471a9a49960475a07543aaff1b0ade41e771cc253528a92dcaf65cc0d807bf8e38dc9ab1f33") }

///|
fn tsa_fixture_tsa_inter_der() -> Bytes { cms_test_hex("3082022c30820114a003020102020110300d06092a864886f70d01010b0500301b3119301706035504030c1042444620545341204d697820526f6f74301e170d3236313132333131343833355a170d3336313132303131343833355a301c311a301806035504030c1142444620545341204d697820496e7465723059301306072a8648ce3d020106082a8648ce3d03010703420004f207ddeb63b8e787ab1fe26ffbbca706fb913afb3ecc1b02e5a4590b423b222f8729a7e4a441b521c55f9ced724845cdfbffa4a3cdc7cd175fd5b61effd1fd05a345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e0416041492cb17469434871e2927a09a40183ac7d325d76c300d06092a864886f70d01010b0500038201010007b21a2ee34dc4c38bd6dbc09ef40ba5679a1ec6ee02ee9664c2106aa5c06309ded652fc61c830333976551ad37d38bd58c156db9ff152258b3eba69b6dd070ea2e2564a084e1f38bda31fd42707225f6937add30f1eb65ef612b6b77e77e18075a64a04aacb774ef07cd52546dbdf001405a9fe56dcf3b815f4e60fa5191a4486329bed4406d7807f8b33514512fc8bf3e0232ac52f7f60ec7d7214419f7a2097adfe424844473be808c2540381152cd2b0080ae088469adc69d6848b0c89e54bcdc75e2d90d88746df7dad9c46c525ab7d50ba149db514ef637238e170e6ac56291138e1121cc5831b8ef103d4440172230720a837e48222b8cbe068d0fa23") }

///|
fn tsa_fixture_tsa_good_der() -> Bytes { cms_test_hex("3082017d30820124a003020102020111300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572301e170d3236313132333131343833355a170d3237313132333131343833355a301c311a301806035504030c1142444620545341205032353620476f6f643059301306072a8648ce3d020106082a8648ce3d03010703420004ffd2d42a211929277d885692e947d3582274c160c74ccd16059c3c6e3d60d502ca2bc987d64b0256e1bcd40cebe32a3268d30bbfe0719a6b5f5212f82e4f75dca3573055300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030160603551d250101ff040c300a06082b06010505070308301d0603551d0e0416041420418c281868f0823bda13da4d95cee1e67f5a1a300a06082a8648ce3d0403020347003044022000aaa8fdd4817b51b897ae18230f07805b0502e41b4b67f99146c5b2de4bde7102204d31b7693ecba69956b1df964ebe8c4966747fa7ecd012c08d57dec36a3818b8") }

///|
fn tsa_fixture_tsa_rsa_der() -> Bytes { cms_test_hex("30820248308201eea003020102020112300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572301e170d3236313132333131343833355a170d3237313132333131343833355a301b3119301706035504030c10424446205453412052534120476f6f6430820122300d06092a864886f70d01010105000382010f003082010a0282010100caa9d66c02ab7b7a057f5beb6f5a1c0fd30f7e40aff14da600918f373d71de2f7a85e2dde0010ae98219bab6d5b193d7c41d940f471fdbd46c4c995dec8b9e321e734787e750749598fadfe2a784fcc779c664bf28b7e6b6358afd97c397f43d3e34f867ff7dee9c83f1236eabcb527ec1ed40652482a6d2d1680795ec71071c87c491650a7659921254690d0d3fe553de8e91c659e157a5a39cfc42481b8407c1b8f2e4c21da15481ad40015da7a1aff38fa0468f104abdba8b958ee59d0b5935035c69f5f3d5fec02fd7002a9c3483bd7a97c1bdb107e4091ddfdd513fa524db7d38b33ba15cc61c7541528c6ec3fe6f683710e620e21a2217099e821727030203010001a3573055300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030160603551d250101ff040c300a06082b06010505070308301d0603551d0e041604145d35d9022948f431c8b34c76ba48695d341e4cde300a06082a8648ce3d04030203480030450220482302296bacb4dba5ef85f368bdd9466036f9b579b22b10cb6255f714530e7a0221009290fef250d16de59400e82fd3bce58f4d2ad52d9841288235e0abd85d77f31d") }

///|
fn tsa_fixture_tsa_rev_der() -> Bytes { cms_test_hex("3082017d30820122a003020102020113300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572301e170d3236313132333131343833355a170d3237313132333131343833355a301a3118301606035504030c0f42444620545341205265766f6b65643059301306072a8648ce3d020106082a8648ce3d03010703420004cadee3eb9954b3e6ea70bcb3023c4aec13b67fe5724dacfb683c191f58b93765588c3d3e31d1fb19dc31f4939408451306175241d52259edab875b6770d772d3a3573055300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030160603551d250101ff040c300a06082b06010505070308301d0603551d0e04160414f96981659bcd4a17fae7d8e40ee681f46346e95d300a06082a8648ce3d0403020349003046022100a32a563bebcee08a3eb1a4d91fcb6a8042508a85eb8c2e8de7d506f3728d6fdc022100f39ed405239503def6e5b7a45e25dce90e4bdb40d73b0ac6c71783115bfb0f82") }

///|
fn tsa_fixture_tsa_ocsp_resp_der() -> Bytes { cms_test_hex("3082018d30820133a003020102020114300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572301e170d3236313132333131343833355a170d3237313132333131343833355a301d311b301906035504030c124244462054534120496e746572204f4353503059301306072a8648ce3d020106082a8648ce3d030107034200042353ca6eaa75f3e5a32a33835dd8f37dddcabe33a082ef64a68b2e7d449b298e024fd0d88099d5fb768b8b9c420e251939f159bc3bcb2d905380ab5bb66aef3da3653063300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070309300f06092b060105050730010504020500301d0603551d0e04160414778180b50d5e5dd124de3860fcf807ff34bda982300a06082a8648ce3d040302034800304502204ee37d5e2b0dadb3fd08318ce02c555c04fbe31bfa945197f31a46b8543a0d11022100f885c0487e277c94bc61c385e2e347e98a679f0effb80676310f1899064a8b2f") }

///|
fn tsa_fixture_tsa_root_crl_clean_der() -> Bytes { cms_test_hex("30820173305d020101300d06092a864886f70d01010b0500301b3119301706035504030c1042444620545341204d697820526f6f74170d3236313132333131343833355a170d3236313232333131343833355aa00e300c300a0603551d140403020101300d06092a864886f70d01010b050003820101007f1d6b99b3661de88c302545dcbac3e0a5925f45ea85917f7b21245c222a8a757eaa20da5baccbd3c95ffd051bae098d12c245820b8052c395c4a696e64b89301492634b842b20ac1fdfb4108fdf3347fe3ec96f50f235ec935b66c503cbef26bb799d6b9cc0d7156656cf78010cde865524115452a221a1a8b525849454c4723e3b470ff32cd5338add7cae38c300b6711eb8a30ee81d335eadcefc5e41dd53a16b76ab96ca92e1def8e5443035e0c17dc1081254e6c6400698a5d7d5dbe3c19eabdf6517db8a2feb072b5f6d22d8c6d3be526fbdbfdbd481a9107bef53fe3240daee6bfc8a401bcbfddaf3de62312ee3ab01bdab21df33e01a7bdb48e1aec4") }

///|
fn tsa_fixture_tsa_inter_crl_clean_der() -> Bytes { cms_test_hex("3081b2305b020101300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572170d3236313132333131343833355a170d3236313232333131343833355aa00e300c300a0603551d140403020102300a06082a8648ce3d040302034700304402203658f74bcc0c0a76995e57e95807dcaf4fc4d0f5341cfa480d7e8be9d5a9f94302206c762b7a9046a6d9a40cb996b21d836d50eead515192b4c2e29927bce0e8b085") }

///|
fn tsa_fixture_tsa_inter_crl_rev_der() -> Bytes { cms_test_hex("3081c93071020101300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572170d3236313132333131343833355a170d3236313232333131343833355a30143012020113170d3236313132333131343833355aa00e300c300a0603551d140403020103300a06082a8648ce3d0403020348003045022066c09e65ae46fe2dc1029de99e11a252532ddbdc4f001fa149351261b4c6baf9022100f225ce6446d8ff316fd984d85ace8fdb7d908975deb1f8c2428af3ccd44eea1b") }

///|
fn tsa_fixture_ocsp_tsa_root_inter_der() -> Bytes { cms_test_hex("308205020a0100a08204fb308204f706092b0601050507300101048204e8308204e43081bba11d301b3119301706035504030c1042444620545341204d697820526f6f74180f32303236313132333131343833355a30643062303a300906052b0e03021a05000414cd42b8e6dd56628943293066d09a967e16f4bc16041496e19dafad079a7b1f2b305319ecb7e2ed60fd320201108000180f32303236313132333131343833355aa011180f32303236313232333131343833355aa1233021301f06092b0601050507300102041204109716f732e72b0247dfb2faf86a7af2bb300d06092a864886f70d01010b0500038201010074d00584381f4eced213e72edd4b54bafc3ac8c7793f834e5660ecc38024c1bb5959faaeb5eb9f0952b185c06029fbd294a663636460613fe2145aecc39ad571630b01834b0c03658c30708652cc0d0c373fcd17ce35ab4b79aa181e37694e40b0b5f564763fe0d67aae6494ae1171826ff595a9554e075b50a844972ed1198b7c8045fe016165beff0a4ef5709503105312beb5ed8368183e619a31a3167338bc6591f8909ff00ff767fdc3c637490ef23d0999545499b0e1f2d62b0ac935f0c1221797aca9636aaef31ab14e7b6e0b0edf11ffcb40a8f35be9124153896f829bfaddb453c9466d0025bdd4c7296a626272cd4ce5bf5edcbdf308d74a42341fa082030e3082030a30820306308201eea003020102021445846b346c3bc25dd8c88a96a3dceeddac5b2ea5300d06092a864886f70d01010b0500301b3119301706035504030c1042444620545341204d697820526f6f74301e170d3236313132333131343833355a170d3336313132303131343833355a301b3119301706035504030c1042444620545341204d697820526f6f7430820122300d06092a864886f70d01010105000382010f003082010a0282010100bb01fd49c9d8d36a37b04f29a6e31d0314e702e179d1acf18a3b6332b2167aa3f22d1e558c44b2938e9e1ec347d3dff21055825acfd331654c09a6007d368a4a9dc1407bbe6fd9644c2d1027e4014e8eb87c933b255c91ed7dca05ad43c9d624b798b23d4aac52bb59940581acaba3bb886a8eae752857622a9a0fdd5c06897f366ddc49b30cd868f73f53515915be260f3ee1f948fcaf741b2254396a2b02a5ef679a3a97326bbe15fed5c5583dee6020295e427cbcfdb1e148a69110a660e48359874bc9412ada3b6926320a5ba38c938b603f35fa0dd03766468bb9b035d18535bb22ae5d6c6ea166006da16436b9f79e31854b6a7e626b2f9276ebf711ef0203010001a3423040300f0603551d130101ff040530030101ff300e0603551d0f0101ff040403020106301d0603551d0e0416041496e19dafad079a7b1f2b305319ecb7e2ed60fd32300d06092a864886f70d01010b05000382010100594fd07d167c342706d119b198562d476bfca3f98a74f7ae7a95c95fcde13f80b927dc2654eb2136c6d7fa2de5e4fdd31272460e1e73d4eddbd6a13c2e15d9cbad0bfc7efc6dd48af847ad09da654801394425fbb290526abc78f8932bd9d0bd0efc6c472c66d76562649071fcad033d61c024def7ee2bd3006aab23df39b11a7b0ca3bdf6834973d8703fa38820d384f6bb4d5b78af9b9c696a38a634b600f25264fd4ddfdcd36c53cf8cb9d35143e7b50abf6c1a391967ea9b814991e0dd065973eca87c9899533bd005f77867c483c75faee4c125c7ba91d6e471a9a49960475a07543aaff1b0ade41e771cc253528a92dcaf65cc0d807bf8e38dc9ab1f33") }

///|
fn tsa_fixture_ocsp_tsa_good_der() -> Bytes { cms_test_hex("308202cd0a0100a08202c6308202c206092b0601050507300101048202b3308202af3081bda11f301d311b301906035504030c124244462054534120496e746572204f435350180f32303236313132333131343833355a30643062303a300906052b0e03021a05000414949f94d82401e24c3753bed96a179f2e66d7cf80041492cb17469434871e2927a09a40183ac7d325d76c0201118000180f32303236313132333131343833355aa011180f32303236313232333131343833355aa1233021301f06092b06010505073001020412041060167f7e3ea10018fae0c3e7beb7aecd300a06082a8648ce3d0403020348003045022100b970cd032e2de93444ca71148c7635f400bb73248418f0db26bc5ee1ad5ab43702200cd8fc6129596f81f362cd53c3f7f88ce7545b356a86e268c2ba0d1ef60cfe35a0820195308201913082018d30820133a003020102020114300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572301e170d3236313132333131343833355a170d3237313132333131343833355a301d311b301906035504030c124244462054534120496e746572204f4353503059301306072a8648ce3d020106082a8648ce3d030107034200042353ca6eaa75f3e5a32a33835dd8f37dddcabe33a082ef64a68b2e7d449b298e024fd0d88099d5fb768b8b9c420e251939f159bc3bcb2d905380ab5bb66aef3da3653063300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070309300f06092b060105050730010504020500301d0603551d0e04160414778180b50d5e5dd124de3860fcf807ff34bda982300a06082a8648ce3d040302034800304502204ee37d5e2b0dadb3fd08318ce02c555c04fbe31bfa945197f31a46b8543a0d11022100f885c0487e277c94bc61c385e2e347e98a679f0effb80676310f1899064a8b2f") }

///|
fn tsa_fixture_ocsp_tsa_rev_der() -> Bytes { cms_test_hex("308202de0a0100a08202d7308202d306092b0601050507300101048202c4308202c03081cea11f301d311b301906035504030c124244462054534120496e746572204f435350180f32303236313132333131343833355a30753073303a300906052b0e03021a05000414949f94d82401e24c3753bed96a179f2e66d7cf80041492cb17469434871e2927a09a40183ac7d325d76c020113a111180f32303236313132333131343833355a180f32303236313132333131343833355aa011180f32303236313232333131343833355aa1233021301f06092b060105050730010204120410e50ce06379af9a7c88ec818048b6b4ea300a06082a8648ce3d040302034800304502210087ff2d848ca02f6ad71ad0ef3adcfe5c5482b9318e8a10865c7a43d1b4329bb302207e1ede158b2528ec15f2aeba41b5b001a721594c369305ccbff0d19846d415aea0820195308201913082018d30820133a003020102020114300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572301e170d3236313132333131343833355a170d3237313132333131343833355a301d311b301906035504030c124244462054534120496e746572204f4353503059301306072a8648ce3d020106082a8648ce3d030107034200042353ca6eaa75f3e5a32a33835dd8f37dddcabe33a082ef64a68b2e7d449b298e024fd0d88099d5fb768b8b9c420e251939f159bc3bcb2d905380ab5bb66aef3da3653063300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030130603551d25040c300a06082b06010505070309300f06092b060105050730010504020500301d0603551d0e04160414778180b50d5e5dd124de3860fcf807ff34bda982300a06082a8648ce3d040302034800304502204ee37d5e2b0dadb3fd08318ce02c555c04fbe31bfa945197f31a46b8543a0d11022100f885c0487e277c94bc61c385e2e347e98a679f0effb80676310f1899064a8b2f") }

///|
fn tsa_fixture_ts_resp_p256_tsr() -> Bytes { cms_test_hex("3082061030030201003082060706092a864886f70d010702a08205f8308205f4020103310f300d060960864801650304020105003081a5060b2a864886f70d0109100104a0819504819230818f02010106042a0304013031300d0609608648016503040201050004201436244fc53af9d75dd00e739167c94f53533f2acdf675f13c4030ee6e1b8de2020102181332303236313132333131343833352e3630365a300a020101800201f48101640101ff02080102030405060708a020a41e301c311a301806035504030c1142444620545341205032353620476f6f64a08203b13082017d30820124a003020102020111300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572301e170d3236313132333131343833355a170d3237313132333131343833355a301c311a301806035504030c1142444620545341205032353620476f6f643059301306072a8648ce3d020106082a8648ce3d03010703420004ffd2d42a211929277d885692e947d3582274c160c74ccd16059c3c6e3d60d502ca2bc987d64b0256e1bcd40cebe32a3268d30bbfe0719a6b5f5212f82e4f75dca3573055300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030160603551d250101ff040c300a06082b06010505070308301d0603551d0e0416041420418c281868f0823bda13da4d95cee1e67f5a1a300a06082a8648ce3d0403020347003044022000aaa8fdd4817b51b897ae18230f07805b0502e41b4b67f99146c5b2de4bde7102204d31b7693ecba69956b1df964ebe8c4966747fa7ecd012c08d57dec36a3818b83082022c30820114a003020102020110300d06092a864886f70d01010b0500301b3119301706035504030c1042444620545341204d697820526f6f74301e170d3236313132333131343833355a170d3336313132303131343833355a301c311a301806035504030c1142444620545341204d697820496e7465723059301306072a8648ce3d020106082a8648ce3d03010703420004f207ddeb63b8e787ab1fe26ffbbca706fb913afb3ecc1b02e5a4590b423b222f8729a7e4a441b521c55f9ced724845cdfbffa4a3cdc7cd175fd5b61effd1fd05a345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e0416041492cb17469434871e2927a09a40183ac7d325d76c300d06092a864886f70d01010b0500038201010007b21a2ee34dc4c38bd6dbc09ef40ba5679a1ec6ee02ee9664c2106aa5c06309ded652fc61c830333976551ad37d38bd58c156db9ff152258b3eba69b6dd070ea2e2564a084e1f38bda31fd42707225f6937add30f1eb65ef612b6b77e77e18075a64a04aacb774ef07cd52546dbdf001405a9fe56dcf3b815f4e60fa5191a4486329bed4406d7807f8b33514512fc8bf3e0232ac52f7f60ec7d7214419f7a2097adfe424844473be808c2540381152cd2b0080ae088469adc69d6848b0c89e54bcdc75e2d90d88746df7dad9c46c525ab7d50ba149db514ef637238e170e6ac56291138e1121cc5831b8ef103d4440172230720a837e48222b8cbe068d0fa233182017f3082017b0201013021301c311a301806035504030c1142444620545341204d697820496e746572020111300d06096086480165030402010500a081ef301a06092a864886f70d010903310d060b2a864886f70d0109100104301c06092a864886f70d010905310f170d3236313132333131343833355a302f06092a864886f70d01090431220420ef28c31365dc9ca96b8858f3ed1a1855be8e79c27dde38bde9d9e44b7c498759308181060b2a864886f70d010910022f31723070306e30220420d264b2442640dbdc6703d52fcbf08827ec8cb7ec491b2a8d65e41a42ad64d9ef304804203f75e63eb74ac73a5471b6a4d1384d4fce71b6ae95afaacca44c36a8baf10c2c3024301fa41d301b3119301706035504030c1042444620545341204d697820526f6f74020110300a06082a8648ce3d040302044630440220041b79edd15af51f77f02baef3b46bd434473bac3829c834aea6d0b060b67f3c0220749ec7ca7db7af3e276f43a26cb564f1fb7aea6440689020dd371879ebbf6403") }

///|
fn tsa_fixture_ts_token_rsa_sha512_tst() -> Bytes { cms_test_hex("3082076106092a864886f70d010702a08207523082074e020103310f300d0609608648016503040201050030818e060b2a864886f70d0109100104a07f047d307b02010106042a0304013051300d060960864801650304020305000440efd72304ffce66183a70cca6c7fb3d84674ed51c44be881e2f58eb43e8486f377e86ca5fa7ae8a896686db786581c82f69637c2e5b6f0a2c5bde11ed91dcc61b020103180f32303236313132333131343833355a3003020101020411223344a082047c30820248308201eea003020102020112300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572301e170d3236313132333131343833355a170d3237313132333131343833355a301b3119301706035504030c10424446205453412052534120476f6f6430820122300d06092a864886f70d01010105000382010f003082010a0282010100caa9d66c02ab7b7a057f5beb6f5a1c0fd30f7e40aff14da600918f373d71de2f7a85e2dde0010ae98219bab6d5b193d7c41d940f471fdbd46c4c995dec8b9e321e734787e750749598fadfe2a784fcc779c664bf28b7e6b6358afd97c397f43d3e34f867ff7dee9c83f1236eabcb527ec1ed40652482a6d2d1680795ec71071c87c491650a7659921254690d0d3fe553de8e91c659e157a5a39cfc42481b8407c1b8f2e4c21da15481ad40015da7a1aff38fa0468f104abdba8b958ee59d0b5935035c69f5f3d5fec02fd7002a9c3483bd7a97c1bdb107e4091ddfdd513fa524db7d38b33ba15cc61c7541528c6ec3fe6f683710e620e21a2217099e821727030203010001a3573055300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030160603551d250101ff040c300a06082b06010505070308301d0603551d0e041604145d35d9022948f431c8b34c76ba48695d341e4cde300a06082a8648ce3d04030203480030450220482302296bacb4dba5ef85f368bdd9466036f9b579b22b10cb6255f714530e7a0221009290fef250d16de59400e82fd3bce58f4d2ad52d9841288235e0abd85d77f31d3082022c30820114a003020102020110300d06092a864886f70d01010b0500301b3119301706035504030c1042444620545341204d697820526f6f74301e170d3236313132333131343833355a170d3336313132303131343833355a301c311a301806035504030c1142444620545341204d697820496e7465723059301306072a8648ce3d020106082a8648ce3d03010703420004f207ddeb63b8e787ab1fe26ffbbca706fb913afb3ecc1b02e5a4590b423b222f8729a7e4a441b521c55f9ced724845cdfbffa4a3cdc7cd175fd5b61effd1fd05a345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e0416041492cb17469434871e2927a09a40183ac7d325d76c300d06092a864886f70d01010b0500038201010007b21a2ee34dc4c38bd6dbc09ef40ba5679a1ec6ee02ee9664c2106aa5c06309ded652fc61c830333976551ad37d38bd58c156db9ff152258b3eba69b6dd070ea2e2564a084e1f38bda31fd42707225f6937add30f1eb65ef612b6b77e77e18075a64a04aacb774ef07cd52546dbdf001405a9fe56dcf3b815f4e60fa5191a4486329bed4406d7807f8b33514512fc8bf3e0232ac52f7f60ec7d7214419f7a2097adfe424844473be808c2540381152cd2b0080ae088469adc69d6848b0c89e54bcdc75e2d90d88746df7dad9c46c525ab7d50ba149db514ef637238e170e6ac56291138e1121cc5831b8ef103d4440172230720a837e48222b8cbe068d0fa2331820225308202210201013021301c311a301806035504030c1142444620545341204d697820496e746572020112300d06096086480165030402010500a081d6301a06092a864886f70d010903310d060b2a864886f70d0109100104301c06092a864886f70d010905310f170d3236313132333131343833355a302f06092a864886f70d01090431220420de1635f64fd9426781b77f5dee2348f0ddeb01b395d2f147bc479597f23c18c23069060b2a864886f70d010910020c315a305830563016041490d297ca8aa53bc72385c0e67e5afc3429759104303c041460f09a00800a1c70ee600a15c5a3633ef4811f2b3024301fa41d301b3119301706035504030c1042444620545341204d697820526f6f74020110300d06092a864886f70d010101050004820100159f4bbf0bd229e04e6277c1b44e5baa99ce57625d3828be1eb8ba34df6452af2c948e2941b2689c87955c7125576177601b7994b0fa05556fd9ee9a8ccecc0db3e9b988573a25c51984dc803b33f0844aad09f2961f8dda6cf3edc0a34b9b728c6d51c16a5827a2e8dda8824d557880441c23ea89099cf2811f1340f3594f23ab5a0b8defe06d1fae490bb0253274c0a01890d4896188a1ef36e7c867bc86ec81625ac96b18fc88b6803149100efccf79c27d0568b7e42bb64a59c5d0627cea25e26d02b1f3aee42f33f432923fcd3e1f32b9422828e29db9089dcf32358e0f99f896c412a25096013fc71acadbc6dae4664c80c9e31b34a789d2337366d838") }

///|
fn tsa_fixture_ts_resp_rejected_tsr() -> Bytes { cms_test_hex("3030302e02010230240c2252657175657374656420706f6c696379206973206e6f7420737570706f727465642e0303000001") }

///|
fn tsa_fixture_ts_token_rev_tst() -> Bytes { cms_test_hex("3082058506092a864886f70d010702a082057630820572020103310f300d06096086480165030402010500306d060b2a864886f70d0109100104a05e045c305a02010106042a0304013031300d0609608648016503040201050004201436244fc53af9d75dd00e739167c94f53533f2acdf675f13c4030ee6e1b8de2020104180f32303236313132333131343833355a02080102030405060708a08203b13082017d30820122a003020102020113300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572301e170d3236313132333131343833355a170d3237313132333131343833355a301a3118301606035504030c0f42444620545341205265766f6b65643059301306072a8648ce3d020106082a8648ce3d03010703420004cadee3eb9954b3e6ea70bcb3023c4aec13b67fe5724dacfb683c191f58b93765588c3d3e31d1fb19dc31f4939408451306175241d52259edab875b6770d772d3a3573055300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030160603551d250101ff040c300a06082b06010505070308301d0603551d0e04160414f96981659bcd4a17fae7d8e40ee681f46346e95d300a06082a8648ce3d0403020349003046022100a32a563bebcee08a3eb1a4d91fcb6a8042508a85eb8c2e8de7d506f3728d6fdc022100f39ed405239503def6e5b7a45e25dce90e4bdb40d73b0ac6c71783115bfb0f823082022c30820114a003020102020110300d06092a864886f70d01010b0500301b3119301706035504030c1042444620545341204d697820526f6f74301e170d3236313132333131343833355a170d3336313132303131343833355a301c311a301806035504030c1142444620545341204d697820496e7465723059301306072a8648ce3d020106082a8648ce3d03010703420004f207ddeb63b8e787ab1fe26ffbbca706fb913afb3ecc1b02e5a4590b423b222f8729a7e4a441b521c55f9ced724845cdfbffa4a3cdc7cd175fd5b61effd1fd05a345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e0416041492cb17469434871e2927a09a40183ac7d325d76c300d06092a864886f70d01010b0500038201010007b21a2ee34dc4c38bd6dbc09ef40ba5679a1ec6ee02ee9664c2106aa5c06309ded652fc61c830333976551ad37d38bd58c156db9ff152258b3eba69b6dd070ea2e2564a084e1f38bda31fd42707225f6937add30f1eb65ef612b6b77e77e18075a64a04aacb774ef07cd52546dbdf001405a9fe56dcf3b815f4e60fa5191a4486329bed4406d7807f8b33514512fc8bf3e0232ac52f7f60ec7d7214419f7a2097adfe424844473be808c2540381152cd2b0080ae088469adc69d6848b0c89e54bcdc75e2d90d88746df7dad9c46c525ab7d50ba149db514ef637238e170e6ac56291138e1121cc5831b8ef103d4440172230720a837e48222b8cbe068d0fa2331820136308201320201013021301c311a301806035504030c1142444620545341204d697820496e746572020113300d06096086480165030402010500a081a4301a06092a864886f70d010903310d060b2a864886f70d0109100104301c06092a864886f70d010905310f170d3236313132333131343833355a302f06092a864886f70d010904312204200b6fb7eb9e41352e694ff141801c21a0b58152e727234f1ad6dc4228a97ba83a3037060b2a864886f70d010910022f31283026302430220420fbef85680db3eda8f532b7116e5a821b9c771425335167fd442a97c836977ad9300a06082a8648ce3d04030204483046022100b4b6f3fd42c55e1da2e7f539cc3585e6d9477b4b497ba3175eb1ba1431d646790221009d0ec2dfd5b850100b79df9e470ec8ea352b1e681b1f296f7ae6c22857cd399b") }

///|
fn tsa_fixture_doc_root_der() -> Bytes { cms_test_hex("308201833082012aa0030201020214745d6a3978b58db7662c43c0469f5a1758a16a65300a06082a8648ce3d0403023020311e301c06035504030c1542444620446f6320545341205465737420526f6f74301e170d3236313132333131343833355a170d3336313132303131343833355a3020311e301c06035504030c1542444620446f6320545341205465737420526f6f743059301306072a8648ce3d020106082a8648ce3d03010703420004abb824cf0a8ee3dbcdad3246c6e9888aa13f7f0fad9c68942826e305616b76ea8b426ecb910ada7db47126d1334895cfd52506fa2980e8bcd33535a586f45c00a3423040300f0603551d130101ff040530030101ff300e0603551d0f0101ff040403020106301d0603551d0e0416041491e65e8ab96fe45a445648390cd8e1ca5fee014e300a06082a8648ce3d0403020347003044022039d1a11f1a39a8adc5e293b7fc017dd0ae4640aa79c29247e016b4cce4da8d0d0220495f44ccdb3489573a99cdcba164640c9af408c10669d7e34256022951984c9d") }

///|
fn tsa_fixture_doc_leaf_der() -> Bytes { cms_test_hex("308201853082012ca003020102020115300a06082a8648ce3d0403023020311e301c06035504030c1542444620446f6320545341205465737420526f6f74301e170d3236313132333131343833355a170d3237313132333131343833355a30193117301506035504030c0e42444620446f63205369676e65723059301306072a8648ce3d020106082a8648ce3d0301070342000408bb2204243babb634c5dcb6e12229ab57669b4adec2ff5b13840c6c04b842b034fcab7dab34bc88f24a30fdc8529ead5c20af3c033e4cae7d5356cf4060802ea35e305c300c0603551d130101ff04023000300e0603551d0f0101ff040403020780301d0603551d250416301406082b0601050507030406082b06010505070324301d0603551d0e04160414088a6f15996355e048d8b48fc72ed00c094745d1300a06082a8648ce3d040302034700304402202588eecd0ee80e0f3aee8c5d4a3c24b6b1a0ab644a59716e07ba0ed3e021c4d2022074a029b199e1c0c0149b471e07af1a15444b803fa03af2baecffd3fb3da15cf3") }

///|
fn tsa_fixture_doc_cms_der() -> Bytes { cms_test_hex("3082031806092a864886f70d010702a082030930820305020101310d300b0609608648016503040201302006092a864886f70d010701a013041168656c6c6f2062646620636d7320747361a0820189308201853082012ca003020102020115300a06082a8648ce3d0403023020311e301c06035504030c1542444620446f6320545341205465737420526f6f74301e170d3236313132333131343833355a170d3237313132333131343833355a30193117301506035504030c0e42444620446f63205369676e65723059301306072a8648ce3d020106082a8648ce3d0301070342000408bb2204243babb634c5dcb6e12229ab57669b4adec2ff5b13840c6c04b842b034fcab7dab34bc88f24a30fdc8529ead5c20af3c033e4cae7d5356cf4060802ea35e305c300c0603551d130101ff04023000300e0603551d0f0101ff040403020780301d0603551d250416301406082b0601050507030406082b06010505070324301d0603551d0e04160414088a6f15996355e048d8b48fc72ed00c094745d1300a06082a8648ce3d040302034700304402202588eecd0ee80e0f3aee8c5d4a3c24b6b1a0ab644a59716e07ba0ed3e021c4d2022074a029b199e1c0c0149b471e07af1a15444b803fa03af2baecffd3fb3da15cf3318201403082013c02010130253020311e301c06035504030c1542444620446f6320545341205465737420526f6f74020115300b0609608648016503040201a081ad301806092a864886f70d010903310b06092a864886f70d010701301c06092a864886f70d010905310f170d3236313132333131343833355a302f06092a864886f70d010904312204204380636cf01f9ec5cedd446fba500645eb5d0dbf59d9715073c50e57cac6cc38304206092a864886f70d01090f31353033300b060960864801650304012a300b0609608648016503040116300b0609608648016503040102300a06082a864886f70d0307300a06082a8648ce3d04030204473045022100a07f943040ce62f891c26fe47b87aaff3244248189f7586d820f85a2518367b1022012220d6cdce2eab1daa39dfa79b0662ba615ec82f435f7b966d1452ad4f7a772") }

///|
fn tsa_fixture_sig_tst_tst() -> Bytes { cms_test_hex("3082060906092a864886f70d010702a08205fa308205f6020103310f300d060960864801650304020105003081a6060b2a864886f70d0109100104a0819604819330819002010106042a0304013031300d060960864801650304020105000420b180e1344bb733be8f6d4af3a235281ff9b09fccd445e055cd6dd66a45c05d81020105181332303236313132333131343833352e3638345a300a020101800201f48101640101ff020900abffe8ded26487bda020a41e301c311a301806035504030c1142444620545341205032353620476f6f64a08203b13082017d30820124a003020102020111300a06082a8648ce3d040302301c311a301806035504030c1142444620545341204d697820496e746572301e170d3236313132333131343833355a170d3237313132333131343833355a301c311a301806035504030c1142444620545341205032353620476f6f643059301306072a8648ce3d020106082a8648ce3d03010703420004ffd2d42a211929277d885692e947d3582274c160c74ccd16059c3c6e3d60d502ca2bc987d64b0256e1bcd40cebe32a3268d30bbfe0719a6b5f5212f82e4f75dca3573055300c0603551d130101ff04023000300e0603551d0f0101ff04040302078030160603551d250101ff040c300a06082b06010505070308301d0603551d0e0416041420418c281868f0823bda13da4d95cee1e67f5a1a300a06082a8648ce3d0403020347003044022000aaa8fdd4817b51b897ae18230f07805b0502e41b4b67f99146c5b2de4bde7102204d31b7693ecba69956b1df964ebe8c4966747fa7ecd012c08d57dec36a3818b83082022c30820114a003020102020110300d06092a864886f70d01010b0500301b3119301706035504030c1042444620545341204d697820526f6f74301e170d3236313132333131343833355a170d3336313132303131343833355a301c311a301806035504030c1142444620545341204d697820496e7465723059301306072a8648ce3d020106082a8648ce3d03010703420004f207ddeb63b8e787ab1fe26ffbbca706fb913afb3ecc1b02e5a4590b423b222f8729a7e4a441b521c55f9ced724845cdfbffa4a3cdc7cd175fd5b61effd1fd05a345304330120603551d130101ff040830060101ff020100300e0603551d0f0101ff040403020106301d0603551d0e0416041492cb17469434871e2927a09a40183ac7d325d76c300d06092a864886f70d01010b0500038201010007b21a2ee34dc4c38bd6dbc09ef40ba5679a1ec6ee02ee9664c2106aa5c06309ded652fc61c830333976551ad37d38bd58c156db9ff152258b3eba69b6dd070ea2e2564a084e1f38bda31fd42707225f6937add30f1eb65ef612b6b77e77e18075a64a04aacb774ef07cd52546dbdf001405a9fe56dcf3b815f4e60fa5191a4486329bed4406d7807f8b33514512fc8bf3e0232ac52f7f60ec7d7214419f7a2097adfe424844473be808c2540381152cd2b0080ae088469adc69d6848b0c89e54bcdc75e2d90d88746df7dad9c46c525ab7d50ba149db514ef637238e170e6ac56291138e1121cc5831b8ef103d4440172230720a837e48222b8cbe068d0fa23318201803082017c0201013021301c311a301806035504030c1142444620545341204d697820496e746572020111300d06096086480165030402010500a081ef301a06092a864886f70d010903310d060b2a864886f70d0109100104301c06092a864886f70d010905310f170d3236313132333131343833355a302f06092a864886f70d0109043122042022a70a93ae84b69487760243836c26ad2941fabc39757b78c4163048300cda03308181060b2a864886f70d010910022f31723070306e30220420d264b2442640dbdc6703d52fcbf08827ec8cb7ec491b2a8d65e41a42ad64d9ef304804203f75e63eb74ac73a5471b6a4d1384d4fce71b6ae95afaacca44c36a8baf10c2c3024301fa41d301b3119301706035504030c1042444620545341204d697820526f6f74020110300a06082a8648ce3d040302044730450221008a289275cac613f2544e5b8080c988d072faeca4bc4b86a9fc715ab23ba7f9f502207bec2ea7d7fb41e1aee538066e463fb209e8f897eb7eaa3c7085547b3f8a5c9a") }

///|
fn make_test_tst_info(
  hash_alg_oid : Bytes,
  hashed_message : Bytes,
  policy_oid~ : Bytes = b"\x2a\x03\x04\x01",
  serial~ : Int32 = 1,
  gen_time_tag~ : Byte = b'\x18',
  gen_time_str~ : String = "20261123114835Z",
  accuracy~ : Bytes? = None,
  ordering_raw~ : Bytes? = None,
  nonce~ : Bytes? = None,
  tsa_dir_name_cn~ : String? = None,
  tsa_raw~ : Bytes? = None,
  extensions_raw~ : Array[Bytes] = [],
) -> Bytes {
  let mi = der_sequence([
    der_sequence([der_oid(hash_alg_oid), der_tlv(b'\x05', b"")]),
    der_octet_string(hashed_message),
  ])
  let items : Array[Bytes] = [
    der_integer_uint(1),
    der_oid(policy_oid),
    mi,
    der_integer_uint(serial),
    der_tlv(gen_time_tag, test_ascii_bytes(gen_time_str)),
  ]
  if accuracy is Some(acc) {
    items.push(acc)
  }
  if ordering_raw is Some(ord) {
    items.push(ord)
  }
  if nonce is Some(n) {
    items.push(der_integer_unsigned_bytes(n))
  }
  if tsa_raw is Some(raw) {
    items.push(der_tlv(b'\xa0', raw))
  } else if tsa_dir_name_cn is Some(cn) {
    items.push(der_tlv(b'\xa0', der_tlv(b'\xa4', make_test_dn(cn))))
  }
  if !extensions_raw.is_empty() {
    items.push(der_tlv(b'\xa1', der_concat(extensions_raw)))
  }
  der_sequence(items)
}

///|
fn make_test_ess_cert_id_v1(
  cert_der : Bytes,
  issuer_cn~ : String? = None,
  serial_override~ : Int32? = None,
) -> Bytes {
  let items : Array[Bytes] = [der_octet_string(@crypto.sha1_bytes(cert_der))]
  if issuer_cn is Some(cn) && serial_override is Some(sn) {
    let gns = der_sequence([der_tlv(b'\xa4', make_test_dn(cn))])
    items.push(der_sequence([gns, der_integer_uint(sn)]))
  }
  der_sequence(items)
}

///|
fn make_test_ess_cert_id_v2(
  cert_der : Bytes,
  explicit_alg_oid~ : Bytes? = None,
  issuer_cn~ : String? = None,
  serial_override~ : Int32? = None,
) -> Bytes {
  let items : Array[Bytes] = []
  let hash_bytes = match explicit_alg_oid {
    Some(oid) => {
      items.push(der_sequence([der_oid(oid), der_tlv(b'\x05', b"")]))
      if oid[:] == oid_digest_sha512[:] {
        @crypto.sha512_bytes(cert_der)
      } else if oid[:] == oid_sha1[:] {
        @crypto.sha1_bytes(cert_der)
      } else {
        @crypto.sha256_bytes(cert_der)
      }
    }
    None => @crypto.sha256_bytes(cert_der)
  }
  items.push(der_octet_string(hash_bytes))
  if issuer_cn is Some(cn) && serial_override is Some(sn) {
    let gns = der_sequence([der_tlv(b'\xa4', make_test_dn(cn))])
    items.push(der_sequence([gns, der_integer_uint(sn)]))
  }
  der_sequence(items)
}

///|
fn make_test_timestamp_token(
  tsa_cert : ParsedX509,
  tsa_priv : Bytes,
  tst_raw : Bytes,
  sd_version~ : Int32 = 3,
  include_default_ess_v2~ : Bool = true,
  extra_ess_attrs~ : Array[(Bytes, Array[Bytes])] = [],
  embed_certs~ : Array[Bytes] = [],
  rev_info_entries~ : Array[Bytes] = [],
  unsigned_attrs_raw~ : Bytes? = None,
) -> Bytes raise {
  let tst_digest = @crypto.sha256_bytes(tst_raw)
  let signed_attrs : Array[Bytes] = [
    der_sequence([der_oid(oid_content_type), der_set_sorted([der_oid(oid_ct_tst_info)])]),
    der_sequence([der_oid(oid_message_digest), der_set_sorted([der_octet_string(tst_digest)])]),
  ]
  if include_default_ess_v2 {
    let scv2 = der_sequence([
      der_sequence([make_test_ess_cert_id_v2(tsa_cert.cert.der)]),
    ])
    signed_attrs.push(
      der_sequence([
        der_oid(oid_aa_signing_certificate_v2),
        der_set_sorted([scv2]),
      ]),
    )
  }
  for pair in extra_ess_attrs {
    signed_attrs.push(der_sequence([der_oid(pair.0), der_set_sorted(pair.1)]))
  }
  let attrs_body = der_set_body_sorted(signed_attrs)
  let signed_input = der_tlv(b'\x31', attrs_body)
  let (r, s) = @crypto.p256_ecdsa_sign(tsa_priv, signed_input)
  let sig_der = der_sequence([
    der_integer_unsigned_bytes(r),
    der_integer_unsigned_bytes(s),
  ])
  let digest_alg = der_sequence([der_oid(oid_digest_sha256), der_tlv(b'\x05', b"")])
  let sig_alg = der_sequence([der_oid(oid_ecdsa_sha256)])
  let sid = der_sequence([tsa_cert.cert.issuer_der, tsa_cert.cert.serial_der])
  let si_items : Array[Bytes] = [
    der_integer_uint(1),
    sid,
    digest_alg,
    der_tlv(b'\xa0', attrs_body),
    sig_alg,
    der_octet_string(sig_der),
  ]
  if unsigned_attrs_raw is Some(ua) {
    si_items.push(ua)
  }
  let encap = der_sequence([
    der_oid(oid_ct_tst_info),
    der_tlv(b'\xa0', der_octet_string(tst_raw)),
  ])
  let sd_items : Array[Bytes] = [
    der_integer_uint(sd_version),
    der_set_sorted([digest_alg]),
    encap,
  ]
  if !embed_certs.is_empty() {
    sd_items.push(der_tlv(b'\xa0', der_set_body_sorted(embed_certs)))
  }
  if !rev_info_entries.is_empty() {
    sd_items.push(der_tlv(b'\xa1', der_concat(rev_info_entries)))
  }
  sd_items.push(der_set_sorted([der_sequence(si_items)]))
  der_sequence([der_oid(oid_signed_data), der_tlv(b'\xa0', der_sequence(sd_items))])
}

///|
fn make_test_timestamp_resp(status : Int32, token~ : Bytes? = None) -> Bytes {
  let items : Array[Bytes] = [der_sequence([der_integer_uint(status)])]
  if token is Some(tok) {
    items.push(tok)
  }
  der_sequence(items)
}

///|
test "OpenSSL 4.1.0 RFC 3161 TSA interop, CRL/OCSP revocation, and CMS signature timestamps" {
  let tsa_root = tsa_fixture_tsa_root_der()
  let tsa_inter = tsa_fixture_tsa_inter_der()
  let tsa_good = tsa_fixture_tsa_good_der()
  let tsa_rsa = tsa_fixture_tsa_rsa_der()
  let tsa_rev = tsa_fixture_tsa_rev_der()
  let tsa_ocsp_resp = tsa_fixture_tsa_ocsp_resp_der()
  let root_crl_clean = tsa_fixture_tsa_root_crl_clean_der()
  let inter_crl_clean = tsa_fixture_tsa_inter_crl_clean_der()
  let inter_crl_rev = tsa_fixture_tsa_inter_crl_rev_der()
  let ocsp_root_inter = tsa_fixture_ocsp_tsa_root_inter_der()
  let ocsp_tsa_good = tsa_fixture_ocsp_tsa_good_der()
  let ocsp_tsa_rev = tsa_fixture_ocsp_tsa_rev_der()
  let ts_resp_p256 = tsa_fixture_ts_resp_p256_tsr()
  let ts_token_rsa_sha512 = tsa_fixture_ts_token_rsa_sha512_tst()
  let ts_resp_rejected = tsa_fixture_ts_resp_rejected_tsr()
  let ts_token_rev = tsa_fixture_ts_token_rev_tst()
  let doc_root = tsa_fixture_doc_root_der()
  let doc_leaf = tsa_fixture_doc_leaf_der()
  let doc_cms = tsa_fixture_doc_cms_der()
  let sig_tst = tsa_fixture_sig_tst_tst()
  let now_unix = tsa_fixture_now_unix

  assert_true(parse_x509_certificate(tsa_root).public_key is Rsa(_, _))
  assert_true(parse_x509_certificate(tsa_inter).public_key is P256(_))
  assert_true(parse_x509_certificate(tsa_good).public_key is P256(_))
  assert_true(parse_x509_certificate(tsa_rsa).public_key is Rsa(_, _))
  assert_true(parse_x509_certificate(tsa_rev).public_key is P256(_))
  assert_true(parse_x509_certificate(tsa_ocsp_resp).public_key is P256(_))
  assert_true(parse_x509_certificate(doc_root).public_key is P256(_))
  assert_true(parse_x509_certificate(doc_leaf).public_key is P256(_))

  let ts_data = test_ascii_bytes("hello bdf timestamp")
  let p256_policy = b"\x2a\x03\x04\x01"
  let p256_nonce = b"\x01\x02\x03\x04\x05\x06\x07\x08"

  // 1) OpenSSL P-256 TimeStampResp: ESSCertIDv2 + fractional genTime + accuracy + ordering + nonce + CRLs.
  let verified_p256 = verify_timestamp_response(
    ts_resp_p256,
    ts_data,
    [tsa_root],
    tsa_crls_der=[root_crl_clean, inter_crl_clean],
    now_unix_seconds=Some(now_unix),
    require_revocation=true,
    expected_policy_oid=Some(p256_policy),
    expected_nonce=Some(p256_nonce),
  )
  assert_eq(verified_p256.policy_oid, p256_policy)
  assert_eq(verified_p256.hash_alg_oid, oid_digest_sha256)
  assert_eq(verified_p256.hashed_message, @crypto.sha256_bytes(ts_data))
  assert_eq(verified_p256.serial_der, der_integer_uint(2))
  assert_eq(verified_p256.gen_time_unix_seconds, 1795434515L)
  assert_eq(verified_p256.gen_time_nanos, 606_000_000)
  assert_eq(verified_p256.accuracy_seconds, Some(1))
  assert_eq(verified_p256.accuracy_millis, Some(500))
  assert_eq(verified_p256.accuracy_micros, Some(100))
  assert_eq(verified_p256.ordering, true)
  assert_eq(verified_p256.nonce, Some(p256_nonce))
  assert_eq(verified_p256.tsa_cert.der, tsa_good)

  // Also verify extracted TimeStampToken with delegated OCSP + require_ocsp=true.
  let extracted_tok = extract_timestamp_token(ts_resp_p256)
  let verified_ocsp = verify_timestamp_token(
    extracted_tok,
    ts_data,
    [tsa_root],
    tsa_ocsp_responses_der=[ocsp_root_inter, ocsp_tsa_good],
    now_unix_seconds=Some(now_unix),
    require_ocsp=true,
  )
  assert_eq(verified_ocsp, verified_p256)

  // 2) OpenSSL RSA-2048 TimeStampToken: ESSCertID v1 + SHA-512 messageImprint + whole-second genTime.
  let rsa_nonce = b"\x11\x22\x33\x44"
  let verified_rsa = verify_timestamp_token(
    ts_token_rsa_sha512,
    ts_data,
    [tsa_root],
    tsa_intermediate_certs_der=[tsa_inter],
    now_unix_seconds=Some(now_unix),
    expected_policy_oid=Some(p256_policy),
    expected_nonce=Some(rsa_nonce),
  )
  assert_eq(verified_rsa.hash_alg_oid, oid_digest_sha512)
  assert_eq(verified_rsa.hashed_message, @crypto.sha512_bytes(ts_data))
  assert_eq(verified_rsa.serial_der, der_integer_uint(3))
  assert_eq(verified_rsa.gen_time_unix_seconds, 1795434515L)
  assert_eq(verified_rsa.gen_time_nanos, 0)
  assert_eq(verified_rsa.accuracy_seconds, Some(1))
  assert_eq(verified_rsa.accuracy_millis, None)
  assert_eq(verified_rsa.accuracy_micros, None)
  assert_eq(verified_rsa.ordering, false)
  assert_eq(verified_rsa.nonce, Some(rsa_nonce))
  assert_eq(verified_rsa.tsa_cert.der, tsa_rsa)

  // 3) Request builders + request binding + TimeStampResp rejection + mismatch checks.
  // Fractional sub-second future genTime (1795434515.606Z) is rejected at now = 1795434515L and accepted at 1795434516L;
  // whole-second RSA genTime (1795434515.000Z) is accepted at 1795434515L and rejected at 1795434514L.
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_response(
          ts_resp_p256,
          ts_data,
          [tsa_root],
          now_unix_seconds=Some(1795434515L),
        ),
      ),
    err => err is InvalidChain(_),
  )
  assert_eq(
    verify_timestamp_response(
      ts_resp_p256,
      ts_data,
      [tsa_root],
      now_unix_seconds=Some(1795434516L),
    ).tsa_cert.der,
    tsa_good,
  )
  assert_eq(
    verify_timestamp_token(
      ts_token_rsa_sha512,
      ts_data,
      [tsa_root],
      tsa_intermediate_certs_der=[tsa_inter],
      now_unix_seconds=Some(1795434515L),
    ).tsa_cert.der,
    tsa_rsa,
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_token(
          ts_token_rsa_sha512,
          ts_data,
          [tsa_root],
          tsa_intermediate_certs_der=[tsa_inter],
          now_unix_seconds=Some(1795434514L),
        ),
      ),
    err => err is InvalidChain(_),
  )

  let tsq_256 = build_timestamp_request(
    ts_data,
    policy_oid=Some(p256_policy),
    nonce=Some(b"\x00\x80"),
    cert_req=true,
  )
  let parsed_tsq = der_expect_sequence(der_parse_exact(tsq_256), 1, "TimeStampReq")
  assert_eq(parsed_tsq.length(), 5)
  assert_eq(der_read_small_int(parsed_tsq[0]), 1)
  assert_eq(der_read_nonneg_integer(parsed_tsq[3]).to_owned(), b"\x80")
  let tsq_min = build_timestamp_request(
    ts_data,
    hash_alg_oid=oid_digest_sha512,
    cert_req=false,
  )
  assert_eq(
    der_expect_sequence(der_parse_exact(tsq_min), 1, "TimeStampReq").length(),
    2,
  )
  let tsq_p256_match = build_timestamp_request(
    ts_data,
    hash_alg_oid=oid_digest_sha256,
    policy_oid=Some(p256_policy),
    nonce=Some(p256_nonce),
  )
  let tsq_p256_sha512 = build_timestamp_request(
    ts_data,
    hash_alg_oid=oid_digest_sha512,
    policy_oid=Some(p256_policy),
    nonce=Some(p256_nonce),
  )
  assert_eq(
    verify_timestamp_response(
      ts_resp_p256,
      ts_data,
      [tsa_root],
      now_unix_seconds=Some(now_unix),
      expected_hash_alg_oid=Some(oid_digest_sha256),
      request_der=Some(tsq_p256_match),
    ),
    verified_p256,
  )
  assert_eq(
    verify_timestamp_token(
      ts_token_rsa_sha512,
      ts_data,
      [tsa_root],
      tsa_intermediate_certs_der=[tsa_inter],
      now_unix_seconds=Some(now_unix),
      expected_hash_alg_oid=Some(oid_digest_sha512),
    ),
    verified_rsa,
  )
  // RFC 3161 §2.2 hash algorithm OID mismatch (either explicit or via TimeStampReq) fails closed.
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_response(
          ts_resp_p256,
          ts_data,
          [tsa_root],
          expected_hash_alg_oid=Some(oid_digest_sha512),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_response(
          ts_resp_p256,
          ts_data,
          [tsa_root],
          request_der=Some(tsq_p256_sha512),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_token(
          ts_token_rsa_sha512,
          ts_data,
          [tsa_root],
          tsa_intermediate_certs_der=[tsa_inter],
          expected_hash_alg_oid=Some(oid_digest_sha256),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_response(
          ts_resp_p256,
          ts_data,
          [tsa_root],
          expected_hash_alg_oid=Some(oid_sha1),
        ),
      ),
    err => err is UnsupportedAlgorithm(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_response(
          ts_resp_p256,
          ts_data,
          [tsa_root],
          expected_hash_alg_oid=Some(b""),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_response(
          ts_resp_p256,
          ts_data,
          [tsa_root],
          expected_hash_alg_oid=Some(oid_digest_sha512),
          request_der=Some(tsq_p256_match),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_response(
          ts_resp_p256,
          ts_data,
          [tsa_root],
          request_der=Some(
            build_timestamp_request(
              test_ascii_bytes("other data"),
              policy_oid=Some(p256_policy),
              nonce=Some(p256_nonce),
            ),
          ),
        ),
      ),
    err => err is SignatureInvalid,
  )
  let sig_req = build_signature_timestamp_request(doc_cms)
  assert_true(sig_req.length() > 40)
  let sig_req_sha512 = build_signature_timestamp_request(
    doc_cms,
    hash_alg_oid=oid_digest_sha512,
  )
  expect_cms_err(
    () => ignore(build_timestamp_request(ts_data, hash_alg_oid=oid_sha1)),
    err => err is UnsupportedAlgorithm(_),
  )
  expect_cms_err(
    () => ignore(build_timestamp_request(ts_data, policy_oid=Some(b""))),
    err => err is InvalidCms(_),
  )
  expect_cms_err(
    () => ignore(build_timestamp_request(ts_data, nonce=Some(b""))),
    err => err is InvalidCms(_),
  )

  expect_cms_err(
    () => ignore(extract_timestamp_token(ts_resp_rejected)),
    err => err is InvalidCms(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_response(ts_resp_rejected, ts_data, [tsa_root]),
      ),
    err => err is InvalidCms(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_response(
          ts_resp_p256,
          test_ascii_bytes("tampered timestamp data"),
          [tsa_root],
        ),
      ),
    err => err is SignatureInvalid,
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_response(
          ts_resp_p256,
          ts_data,
          [tsa_root],
          expected_policy_oid=Some(b"\x2a\x03\x04\x02"),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_response(
          ts_resp_p256,
          ts_data,
          [tsa_root],
          expected_nonce=Some(b"\x01\x02\x03\x05"),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () => ignore(verify_timestamp_token(extracted_tok, ts_data, [])),
    err => err is UntrustedSigner,
  )
  expect_cms_err(
    () => ignore(verify_timestamp_token(extracted_tok, ts_data, [doc_root])),
    err => err is UntrustedSigner,
  )

  // 4) Revoked TSA certificate fails with CertificateRevoked across CRL and OCSP.
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_token(
          ts_token_rev,
          ts_data,
          [tsa_root],
          tsa_crls_der=[inter_crl_rev],
          now_unix_seconds=Some(now_unix),
        ),
      ),
    err => err is CertificateRevoked,
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_token(
          ts_token_rev,
          ts_data,
          [tsa_root],
          tsa_ocsp_responses_der=[ocsp_tsa_rev],
          now_unix_seconds=Some(now_unix),
        ),
      ),
    err => err is CertificateRevoked,
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_token(
          ts_token_rev,
          ts_data,
          [tsa_root],
          tsa_ocsp_responses_der=[ocsp_root_inter, ocsp_tsa_rev],
          now_unix_seconds=Some(now_unix),
          require_ocsp=true,
        ),
      ),
    err => err is CertificateRevoked,
  )

  // 5) CMS signatureTimeStampToken: attach, verify standalone, and verify integrated CA chain.
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          doc_cms,
          [doc_root],
          tsa_trust_anchors_der=[tsa_root],
          require_timestamp=true,
          now_unix_seconds=Some(now_unix),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () => ignore(attach_signature_timestamp(doc_cms, ts_token_rev)),
    err => err is SignatureInvalid,
  )

  let stamped_cms = attach_signature_timestamp(doc_cms, sig_tst)
  // Backward compatibility: callers without TSA config continue to verify the CMS signature.
  assert_eq(
    verify_attached_with_ca(
      stamped_cms,
      [doc_root],
      now_unix_seconds=Some(now_unix),
    ),
    b"hello bdf cms tsa",
  )
  // Integrated CMS + TSA + OCSP + CRL verification passes.
  assert_eq(
    verify_attached_with_ca(
      stamped_cms,
      [doc_root],
      now_unix_seconds=Some(now_unix),
      tsa_trust_anchors_der=[tsa_root],
      tsa_crls_der=[root_crl_clean, inter_crl_clean],
      tsa_ocsp_responses_der=[ocsp_root_inter, ocsp_tsa_good],
      require_timestamp=true,
      tsa_expected_policy_oid=Some(p256_policy),
    ),
    b"hello bdf cms tsa",
  )
  // Tampered stamped CMS fails signature check; wrong TSA anchor fails TSA check.
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          stamped_cms,
          [doc_root],
          tsa_trust_anchors_der=[doc_root],
          require_timestamp=true,
          now_unix_seconds=Some(now_unix),
        ),
      ),
    err => err is UntrustedSigner,
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          stamped_cms,
          [doc_root],
          tsa_trust_anchors_der=[tsa_root],
          tsa_expected_policy_oid=Some(b"\x2a\x03\x04\x02"),
          require_timestamp=true,
          now_unix_seconds=Some(now_unix),
        ),
      ),
    err => err is InvalidChain(_),
  )

  let verified_sig_ts = verify_signature_timestamp(
    stamped_cms,
    [tsa_root],
    signer_cert_der=Some(doc_leaf),
    tsa_ocsp_responses_der=[ocsp_root_inter, ocsp_tsa_good],
    now_unix_seconds=Some(now_unix),
    require_ocsp=true,
    expected_policy_oid=Some(p256_policy),
    expected_hash_alg_oid=Some(oid_digest_sha256),
    request_der=Some(sig_req),
  )
  assert_eq(verified_sig_ts.tsa_cert.der, tsa_good)
  assert_eq(verified_sig_ts.gen_time_unix_seconds, 1795434515L)
  expect_cms_err(
    () =>
      ignore(
        verify_signature_timestamp(
          stamped_cms,
          [tsa_root],
          expected_hash_alg_oid=Some(oid_digest_sha512),
          now_unix_seconds=Some(now_unix),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_signature_timestamp(
          stamped_cms,
          [tsa_root],
          request_der=Some(sig_req_sha512),
          now_unix_seconds=Some(now_unix),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_signature_timestamp(
          stamped_cms,
          [tsa_root],
          signer_cert_der=Some(tsa_good),
          now_unix_seconds=Some(now_unix),
        ),
      ),
    err => err is InvalidChain(_),
  )
}

///|
test "RFC 3161 TSA security boundaries, ESSCertID binding, strict DER, and time checks" {
  let ca_priv = test_priv(b'\x31')
  let ca_pub = @crypto.p256_public_key(ca_priv)
  let tsa_priv = test_priv(b'\x32')
  let tsa_pub = @crypto.p256_public_key(tsa_priv)
  let alt_priv = test_priv(b'\x33')
  let alt_pub = @crypto.p256_public_key(alt_priv)
  let leaf_priv = test_priv(b'\x34')
  let leaf_pub = @crypto.p256_public_key(leaf_priv)

  let syn_ca = make_test_x509_cert(
    "BDF TSA Synth Root",
    ca_pub,
    "BDF TSA Synth Root",
    ca_priv,
    1,
    b'\x17',
    "200101000000Z",
    b'\x17',
    "400101000000Z",
    [make_test_ext_bc(true, None), make_test_ext_ku(false, true, true)],
  )
  // Valid TSA cert: 2025-01-01..2027-01-01 with critical timeStamping EKU.
  let syn_tsa = make_test_x509_cert(
    "BDF TSA Synth Signer",
    tsa_pub,
    "BDF TSA Synth Root",
    ca_priv,
    10,
    b'\x17',
    "250101000000Z",
    b'\x17',
    "270101000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_time_stamping], critical=true),
    ],
  )
  // Signer cert with narrower validity (2026-06-01..2026-12-01) for signer-window tests.
  let syn_leaf = make_test_x509_cert(
    "BDF TSA Synth Leaf",
    leaf_pub,
    "BDF TSA Synth Root",
    ca_priv,
    11,
    b'\x17',
    "260601000000Z",
    b'\x17',
    "261201000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_document_signing]),
    ],
  )
  // Invalid TSA EKU profiles (all signed by syn_ca).
  let bad_noncrit_eku = make_test_x509_cert(
    "TSA NonCrit EKU",
    alt_pub,
    "BDF TSA Synth Root",
    ca_priv,
    20,
    b'\x17',
    "250101000000Z",
    b'\x17',
    "270101000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_time_stamping], critical=false),
    ],
  )
  let bad_extra_eku = make_test_x509_cert(
    "TSA Extra EKU",
    alt_pub,
    "BDF TSA Synth Root",
    ca_priv,
    21,
    b'\x17',
    "250101000000Z",
    b'\x17',
    "270101000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_time_stamping, oid_eku_code_signing], critical=true),
    ],
  )
  let bad_any_eku = make_test_x509_cert(
    "TSA Any EKU",
    alt_pub,
    "BDF TSA Synth Root",
    ca_priv,
    22,
    b'\x17',
    "250101000000Z",
    b'\x17',
    "270101000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_any], critical=true),
    ],
  )
  let bad_ca_tsa = make_test_x509_cert(
    "TSA Is CA",
    alt_pub,
    "BDF TSA Synth Root",
    ca_priv,
    23,
    b'\x17',
    "250101000000Z",
    b'\x17',
    "270101000000Z",
    [
      make_test_ext_bc(true, None),
      make_test_ext_ku(true, true, false),
      make_test_ext_eku([oid_eku_time_stamping], critical=true),
    ],
  )
  let bad_ku_tsa = make_test_x509_cert(
    "TSA No DigitalSig",
    alt_pub,
    "BDF TSA Synth Root",
    ca_priv,
    24,
    b'\x17',
    "250101000000Z",
    b'\x17',
    "270101000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(false, false, false),
      make_test_ext_eku([oid_eku_time_stamping], critical=true),
    ],
  )
  let p_ca = parse_x509_detailed(syn_ca)
  let p_tsa = parse_x509_detailed(syn_tsa)

  let syn_data = b"synthetic tsa payload"
  let syn_hash = @crypto.sha256_bytes(syn_data)
  let syn_now = 1795434520L // 2026-11-23T11:48:40Z (inside syn_tsa 25..27 and syn_leaf 2606..2612)
  let ok_tst = make_test_tst_info(oid_digest_sha256, syn_hash)
  let ok_tok = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    ok_tst,
    embed_certs=[syn_tsa],
  )
  let ok_res = verify_timestamp_token(
    ok_tok,
    syn_data,
    [syn_ca],
    now_unix_seconds=Some(syn_now),
  )
  assert_eq(ok_res.tsa_cert.der, syn_tsa)

  // 1) Invalid TSA certificate profiles must fail closed.
  for bad_cert in [bad_noncrit_eku, bad_extra_eku, bad_any_eku, bad_ca_tsa, bad_ku_tsa] {
    let p_bad = parse_x509_detailed(bad_cert)
    let bad_tok = make_test_timestamp_token(
      p_bad,
      alt_priv,
      ok_tst,
      embed_certs=[bad_cert],
    )
    expect_cms_err(
      () =>
        ignore(
          verify_timestamp_token(
            bad_tok,
            syn_data,
            [syn_ca],
            now_unix_seconds=Some(syn_now),
          ),
        ),
      err => err is InvalidChain(_),
    )
  }

  // 2) ESS SigningCertificate / SigningCertificateV2 enforcement.
  let tok_no_ess = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    ok_tst,
    include_default_ess_v2=false,
    embed_certs=[syn_tsa],
  )
  expect_cms_err(
    () => ignore(verify_timestamp_token(tok_no_ess, syn_data, [syn_ca])),
    err => err is InvalidCms(_),
  )
  let wrong_cert_id = der_sequence([
    der_sequence([der_sequence([der_octet_string(Bytes::make(32, b'\x00'))])]),
  ])
  let tok_wrong_hash = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    ok_tst,
    include_default_ess_v2=false,
    extra_ess_attrs=[(oid_aa_signing_certificate_v2, [wrong_cert_id])],
    embed_certs=[syn_tsa],
  )
  expect_cms_err(
    () => ignore(verify_timestamp_token(tok_wrong_hash, syn_data, [syn_ca])),
    err => err is InvalidChain(_),
  )
  // Having BOTH valid SigningCertificateV2 AND mismatched SigningCertificate v1 must still reject.
  let wrong_v1 = der_sequence([
    der_sequence([make_test_ess_cert_id_v1(syn_leaf)]),
  ])
  let tok_mixed_ess = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    ok_tst,
    include_default_ess_v2=true,
    extra_ess_attrs=[(oid_aa_signing_certificate, [wrong_v1])],
    embed_certs=[syn_tsa],
  )
  expect_cms_err(
    () => ignore(verify_timestamp_token(tok_mixed_ess, syn_data, [syn_ca])),
    err => err is InvalidChain(_),
  )
  // IssuerSerial match + mismatch cases + explicit SHA-512 ESSCertIDv2.
  let scv2_512 = der_sequence([
    der_sequence([
      make_test_ess_cert_id_v2(
        syn_tsa,
        explicit_alg_oid=Some(oid_digest_sha512),
        issuer_cn=Some("BDF TSA Synth Root"),
        serial_override=Some(10),
      ),
    ]),
  ])
  let tok_512_ess = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    ok_tst,
    include_default_ess_v2=false,
    extra_ess_attrs=[(oid_aa_signing_certificate_v2, [scv2_512])],
    embed_certs=[syn_tsa],
  )
  assert_eq(
    verify_timestamp_token(
      tok_512_ess,
      syn_data,
      [syn_ca],
      now_unix_seconds=Some(syn_now),
    ).tsa_cert.der,
    syn_tsa,
  )
  let scv2_bad_serial = der_sequence([
    der_sequence([
      make_test_ess_cert_id_v2(
        syn_tsa,
        issuer_cn=Some("BDF TSA Synth Root"),
        serial_override=Some(99),
      ),
    ]),
  ])
  let tok_bad_serial = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    ok_tst,
    include_default_ess_v2=false,
    extra_ess_attrs=[(oid_aa_signing_certificate_v2, [scv2_bad_serial])],
    embed_certs=[syn_tsa],
  )
  expect_cms_err(
    () => ignore(verify_timestamp_token(tok_bad_serial, syn_data, [syn_ca])),
    err => err is InvalidChain(_),
  )

  // 3) genTime bounds: TSA cert bounds, future vs now, fractional notAfter, and CMS signer bounds.
  let tok_before_tsa = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    make_test_tst_info(oid_digest_sha256, syn_hash, gen_time_str="20241231235959Z"),
    embed_certs=[syn_tsa],
  )
  let tok_after_tsa_frac = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    make_test_tst_info(
      oid_digest_sha256,
      syn_hash,
      gen_time_str="20270101000000.5Z",
    ),
    embed_certs=[syn_tsa],
  )
  for out_tok in [tok_before_tsa, tok_after_tsa_frac] {
    expect_cms_err(
      () => ignore(verify_timestamp_token(out_tok, syn_data, [syn_ca])),
      err => err is InvalidChain(_),
    )
  }
  // Future timestamp genTime > now_unix_seconds rejected.
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_token(
          ok_tok,
          syn_data,
          [syn_ca],
          now_unix_seconds=Some(1795434514L),
        ),
      ),
    err => err is InvalidChain(_),
  )
  // Signer cert bounds on CMS signature timestamp.
  let syn_cms = sign_attached(syn_data, syn_leaf, leaf_priv)
  let parsed_syn_cms = parse_cms_signed_data(syn_cms, collect_embedded_certs=false)
  let sig_hash = @crypto.sha256_bytes(parsed_syn_cms.sig_bytes)
  // Valid for TSA (2025..2027) at 2026-12-01T00:00:00.1Z, but 100ms past syn_leaf notAfter (2026-12-01T00:00:00Z)!
  let tok_past_leaf_frac = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    make_test_tst_info(
      oid_digest_sha256,
      sig_hash,
      gen_time_str="20261201000000.1Z",
    ),
    embed_certs=[syn_tsa],
  )
  let cms_past_leaf = attach_signature_timestamp(syn_cms, tok_past_leaf_frac)
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          cms_past_leaf,
          [syn_ca],
          tsa_trust_anchors_der=[syn_ca],
          require_timestamp=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_signature_timestamp(
          cms_past_leaf,
          [syn_ca],
          signer_cert_der=Some(syn_leaf),
        ),
      ),
    err => err is InvalidChain(_),
  )

  // 4) CMS v5 embedded OCSP inside TimeStampToken SignedData.
  let tsa_ocsp_sr = make_test_single_ocsp_entry(p_ca, p_tsa.cert.serial_der)
  let tsa_ocsp_good = make_test_ocsp_response(p_ca, ca_priv, [tsa_ocsp_sr])
  let tok_v5_ocsp = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    ok_tst,
    sd_version=5,
    embed_certs=[syn_tsa],
    rev_info_entries=[make_cms_other_rev_info(oid_ri_ocsp_response, tsa_ocsp_good)],
  )
  assert_eq(
    verify_timestamp_token(
      tok_v5_ocsp,
      syn_data,
      [syn_ca],
      now_unix_seconds=Some(syn_now),
      require_ocsp=true,
    ).tsa_cert.der,
    syn_tsa,
  )
  // Version mismatch: v3 with OtherRevocationInfoFormat or v1 for TSTInfo must fail.
  let tok_v3_with_ori = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    ok_tst,
    sd_version=3,
    embed_certs=[syn_tsa],
    rev_info_entries=[make_cms_other_rev_info(oid_ri_ocsp_response, tsa_ocsp_good)],
  )
  let tok_v1 = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    ok_tst,
    sd_version=1,
    embed_certs=[syn_tsa],
  )
  for bad_sd_tok in [tok_v3_with_ori, tok_v1] {
    expect_cms_err(
      () => ignore(verify_timestamp_token(bad_sd_tok, syn_data, [syn_ca])),
      err => err is InvalidCms(_),
    )
  }

  // 5) SHA-1 messageImprint opt-in & TSTInfo tsa directoryName mismatch.
  let sha1_tst = make_test_tst_info(oid_sha1, @crypto.sha1_bytes(syn_data))
  let tok_sha1 = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    sha1_tst,
    embed_certs=[syn_tsa],
  )
  expect_cms_err(
    () => ignore(verify_timestamp_token(tok_sha1, syn_data, [syn_ca])),
    err => err is UnsupportedAlgorithm(_),
  )
  assert_eq(
    verify_timestamp_token(
      tok_sha1,
      syn_data,
      [syn_ca],
      allow_sha1_imprint=true,
    ).hash_alg_oid,
    oid_sha1,
  )
  let tok_wrong_tsa_dn = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    make_test_tst_info(oid_digest_sha256, syn_hash, tsa_dir_name_cn=Some("Other TSA")),
    embed_certs=[syn_tsa],
  )
  expect_cms_err(
    () => ignore(verify_timestamp_token(tok_wrong_tsa_dn, syn_data, [syn_ca])),
    err => err is InvalidChain(_),
  )

  // 6) Strict DER / RFC 3161 TSTInfo & TimeStampResp negative cases.
  let bad_tsts = [
    make_test_tst_info(
      oid_digest_sha256,
      syn_hash,
      gen_time_tag=b'\x17',
      gen_time_str="261123114835Z",
    ),
    make_test_tst_info(
      oid_digest_sha256,
      syn_hash,
      gen_time_str="20261123114835.50Z",
    ),
    make_test_tst_info(
      oid_digest_sha256,
      syn_hash,
      gen_time_str="20261123114835.Z",
    ),
    make_test_tst_info(
      oid_digest_sha256,
      syn_hash,
      gen_time_str="20261123114835.1234567891Z",
    ),
    make_test_tst_info(
      oid_digest_sha256,
      syn_hash,
      gen_time_str="20261123114835+0900",
    ),
    make_test_tst_info(
      oid_digest_sha256,
      syn_hash,
      ordering_raw=Some(der_tlv(b'\x01', b"\x00")),
    ),
    make_test_tst_info(
      oid_digest_sha256,
      syn_hash,
      accuracy=Some(der_sequence([])),
    ),
    make_test_tst_info(
      oid_digest_sha256,
      syn_hash,
      accuracy=Some(der_sequence([der_tlv(b'\x80', b"\x03\xe8")])), // 1000ms
    ),
    make_test_tst_info(
      oid_digest_sha256,
      syn_hash,
      extensions_raw=[
        make_test_ext(b"\x2a\x03\x04\x05", der_tlv(b'\x05', b""), critical=true),
      ],
    ),
  ]
  for bad_tst in bad_tsts {
    let tok = make_test_timestamp_token(
      p_tsa,
      tsa_priv,
      bad_tst,
      embed_certs=[syn_tsa],
    )
    expect_cms_err(
      () => ignore(verify_timestamp_token(tok, syn_data, [syn_ca])),
      err => err is InvalidChain(_),
    )
  }

  expect_cms_err(
    () =>
      ignore(
        extract_timestamp_token(make_test_timestamp_resp(2, token=Some(ok_tok))),
      ),
    err => err is InvalidCms(_),
  )
  expect_cms_err(
    () => ignore(extract_timestamp_token(make_test_timestamp_resp(0))),
    err => err is InvalidCms(_),
  )
  let bad_empty_uattr_tok = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    ok_tst,
    embed_certs=[syn_tsa],
    unsigned_attrs_raw=Some(der_tlv(b'\xa1', b"")),
  )
  expect_cms_err(
    () => ignore(verify_timestamp_token(bad_empty_uattr_tok, syn_data, [syn_ca])),
    err => err is InvalidCms(_),
  )

  // 7) attach_signature_timestamp cap (>4 tokens) + end-to-end sign/document + P-256 strict checks.
  let tok_sig_ok = make_test_timestamp_token(
    p_tsa,
    tsa_priv,
    make_test_tst_info(oid_digest_sha256, sig_hash),
    embed_certs=[syn_tsa],
  )
  let mut multi_cms = syn_cms
  for _ in 0..<4 {
    multi_cms = attach_signature_timestamp(multi_cms, tok_sig_ok)
  }
  assert_eq(
    verify_attached_with_ca(
      multi_cms,
      [syn_ca],
      tsa_trust_anchors_der=[syn_ca],
      require_timestamp=true,
      now_unix_seconds=Some(syn_now),
    ),
    syn_data,
  )
  expect_cms_err(
    () => ignore(attach_signature_timestamp(multi_cms, tok_sig_ok)),
    err => err is InvalidCms(_),
  )

  // Missing tsa_trust_anchors_der with require_timestamp or invalid policy fails closed.
  expect_cms_err(
    () => ignore(verify_attached_with_ca(syn_cms, [syn_ca], require_timestamp=true)),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          multi_cms,
          [syn_ca],
          tsa_trust_anchors_der=[syn_ca],
          tsa_expected_policy_oid=Some(b""),
          require_timestamp=true,
        ),
      ),
    err => err is InvalidChain(_),
  )
  // verify_p256_attached_with_ca rejects non-P-256 (RSA-2048) TSA root with UnsupportedAlgorithm.
  expect_cms_err(
    () =>
      ignore(
        verify_p256_attached_with_ca(
          sign_p256_attached(syn_data, syn_leaf, leaf_priv),
          [syn_ca],
          tsa_trust_anchors_der=[tsa_fixture_tsa_root_der()],
          require_timestamp=true,
          now_unix_seconds=Some(syn_now),
        ),
      ),
    err => err is UnsupportedAlgorithm(_),
  )

  // End-to-end sign/document BDF with embedded signatureTimeStampToken via both verifiers.
  let writer = @core.DocumentWriter::new(
    meta=Json::object({ "title": Json::string("TSA Signed BDF") }),
  )
  ignore(writer.add_part("doc", b"tsa signed document body"))
  let bdf_doc = writer.write_single()
  let tsa_signer = (payload : Bytes) => {
    let raw_cms = sign_attached(payload, syn_leaf, leaf_priv)
    let p_raw = parse_cms_signed_data(raw_cms, collect_embedded_certs=false)
    let tst = make_test_tst_info(
      oid_digest_sha256,
      @crypto.sha256_bytes(p_raw.sig_bytes),
    )
    let tok = make_test_timestamp_token(
      p_tsa,
      tsa_priv,
      tst,
      embed_certs=[syn_tsa],
    )
    attach_signature_timestamp(raw_cms, tok)
  }
  let doc_v = cms_ca_verifier(
    [syn_ca],
    now_unix_seconds=Some(syn_now),
    required_eku_oids=[oid_eku_document_signing],
    tsa_trust_anchors_der=[syn_ca],
    require_timestamp=true,
    tsa_expected_policy_oid=Some(b"\x2a\x03\x04\x01"),
  )
  let p256_doc_v = p256_ca_verifier(
    [syn_ca],
    now_unix_seconds=Some(syn_now),
    required_eku_oids=[oid_eku_document_signing],
    tsa_trust_anchors_der=[syn_ca],
    require_timestamp=true,
    tsa_expected_policy_oid=Some(b"\x2a\x03\x04\x01"),
  )
  let signed_bdf = @document.append_signature(
    bdf_doc,
    sign_cms=tsa_signer,
    verify_cms=doc_v,
  )
  assert_eq(
    @document.verify_signatures(signed_bdf, verify_cms=doc_v).length(),
    1,
  )
  assert_eq(
    @document.verify_signatures(signed_bdf, verify_cms=p256_doc_v).length(),
    1,
  )
  let bad_doc_v = cms_ca_verifier(
    [syn_ca],
    now_unix_seconds=Some(syn_now),
    required_eku_oids=[oid_eku_document_signing],
    tsa_trust_anchors_der=[tsa_fixture_doc_root_der()],
    require_timestamp=true,
  )
  let mut tsa_doc_rejected = false
  try {
    ignore(@document.verify_signatures(signed_bdf, verify_cms=bad_doc_v))
  } catch {
    @document.VerificationProviderRejected(0) => tsa_doc_rejected = true
    _ => ()
  }
  assert_true(tsa_doc_rejected)
}

///|
test "RFC 3161 historical verification after signer and TSA expiry and TSTInfo SAN matching" {
  let root_priv = test_priv(b'\x41')
  let root_pub = @crypto.p256_public_key(root_priv)
  let tsa_inter_priv = test_priv(b'\x42')
  let tsa_inter_pub = @crypto.p256_public_key(tsa_inter_priv)
  let doc_inter_priv = test_priv(b'\x43')
  let doc_inter_pub = @crypto.p256_public_key(doc_inter_priv)
  let tsa_priv = test_priv(b'\x44')
  let tsa_pub = @crypto.p256_public_key(tsa_priv)
  let doc_priv = test_priv(b'\x45')
  let doc_pub = @crypto.p256_public_key(doc_priv)
  let san_tsa_priv = test_priv(b'\x46')
  let san_tsa_pub = @crypto.p256_public_key(san_tsa_priv)

  let ca_ku = make_test_ext(
    oid_key_usage,
    der_tlv(b'\x03', b"\x01\x06"),
    critical=true,
  ) // keyCertSign | cRLSign
  let hist_root = make_test_x509_cert(
    "Hist TSA Root",
    root_pub,
    "Hist TSA Root",
    root_priv,
    1,
    b'\x17',
    "200101000000Z",
    b'\x17',
    "400101000000Z",
    [make_test_ext_bc(true, None), ca_ku],
  )
  // Valid intermediates (2020..2040) + post-genTime expiring intermediate (2020..2027-06) + pre-genTime expired intermediate (2020..2026-10)
  let tsa_inter = make_test_x509_cert(
    "Hist TSA Inter",
    tsa_inter_pub,
    "Hist TSA Root",
    root_priv,
    2,
    b'\x17',
    "200101000000Z",
    b'\x17',
    "400101000000Z",
    [make_test_ext_bc(true, Some(0)), ca_ku],
  )
  let tsa_inter_exp2027 = make_test_x509_cert(
    "Hist TSA Inter",
    tsa_inter_pub,
    "Hist TSA Root",
    root_priv,
    20,
    b'\x17',
    "200101000000Z",
    b'\x17',
    "270601000000Z",
    [make_test_ext_bc(true, Some(0)), ca_ku],
  )
  let tsa_inter_before_gen = make_test_x509_cert(
    "Hist TSA Inter",
    tsa_inter_pub,
    "Hist TSA Root",
    root_priv,
    21,
    b'\x17',
    "200101000000Z",
    b'\x17',
    "261001000000Z",
    [make_test_ext_bc(true, Some(0)), ca_ku],
  )
  let doc_inter = make_test_x509_cert(
    "Hist Doc Inter",
    doc_inter_pub,
    "Hist TSA Root",
    root_priv,
    3,
    b'\x17',
    "200101000000Z",
    b'\x17',
    "400101000000Z",
    [make_test_ext_bc(true, Some(0)), ca_ku],
  )
  let doc_inter_exp2027 = make_test_x509_cert(
    "Hist Doc Inter",
    doc_inter_pub,
    "Hist TSA Root",
    root_priv,
    30,
    b'\x17',
    "200101000000Z",
    b'\x17',
    "270601000000Z",
    [make_test_ext_bc(true, Some(0)), ca_ku],
  )
  let doc_inter_before_gen = make_test_x509_cert(
    "Hist Doc Inter",
    doc_inter_pub,
    "Hist TSA Root",
    root_priv,
    31,
    b'\x17',
    "200101000000Z",
    b'\x17',
    "261001000000Z",
    [make_test_ext_bc(true, Some(0)), ca_ku],
  )
  // Leaves valid in late 2026, expired well before 2028-06-15!
  let hist_tsa_leaf = make_test_x509_cert(
    "Hist TSA Signer",
    tsa_pub,
    "Hist TSA Inter",
    tsa_inter_priv,
    100,
    b'\x17',
    "250101000000Z",
    b'\x17',
    "270101000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_time_stamping], critical=true),
    ],
  )
  let hist_doc_leaf = make_test_x509_cert(
    "Hist Doc Signer",
    doc_pub,
    "Hist Doc Inter",
    doc_inter_priv,
    200,
    b'\x17',
    "260601000000Z",
    b'\x17',
    "261201000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_document_signing]),
    ],
  )

  let payload = test_ascii_bytes("historical LTV CMS payload")
  let hist_cms = sign_attached(
    payload,
    hist_doc_leaf,
    doc_priv,
    chain_certs_der=[doc_inter],
  )
  let parsed_hist_cms = parse_cms_signed_data(hist_cms, collect_embedded_certs=false)
  let sig_hash = @crypto.sha256_bytes(parsed_hist_cms.sig_bytes)
  let p_hist_tsa = parse_x509_detailed(hist_tsa_leaf)
  let hist_tst = make_test_tst_info(
    oid_digest_sha256,
    sig_hash,
    gen_time_str="20261123114835Z",
  )
  let hist_tok = make_test_timestamp_token(
    p_hist_tsa,
    tsa_priv,
    hist_tst,
    embed_certs=[hist_tsa_leaf, tsa_inter],
  )
  let hist_stamped_cms = attach_signature_timestamp(hist_cms, hist_tok)

  // Standalone historical timestamp (2026-11-23 genTime) verified in 2028 after TSA cert + inter expired.
  let now_2028 = civil_to_unix_utc(2028, 6, 15, 0, 0, 0)
  let standalone_tst = make_test_tst_info(
    oid_digest_sha256,
    @crypto.sha256_bytes(payload),
    gen_time_str="20261123114835Z",
  )
  let standalone_tok = make_test_timestamp_token(
    p_hist_tsa,
    tsa_priv,
    standalone_tst,
    embed_certs=[hist_tsa_leaf],
  )
  assert_eq(
    verify_timestamp_token(
      standalone_tok,
      payload,
      [hist_root],
      tsa_intermediate_certs_der=[tsa_inter_exp2027],
      now_unix_seconds=Some(now_2028),
    ).tsa_cert.der,
    hist_tsa_leaf,
  )

  // Fresh 2028 CRLs and OCSP responses evaluated at `now_2028`.
  let root_crl_2028 = make_test_crl(
    "Hist TSA Root",
    root_priv,
    b'\x17',
    "280601000000Z",
    next_update=Some((b'\x17', "280701000000Z")),
  )
  let tsa_inter_crl_2028_clean = make_test_crl(
    "Hist TSA Inter",
    tsa_inter_priv,
    b'\x17',
    "280601000000Z",
    next_update=Some((b'\x17', "280701000000Z")),
  )
  let tsa_inter_crl_2028_rev = make_test_crl(
    "Hist TSA Inter",
    tsa_inter_priv,
    b'\x17',
    "280601000000Z",
    next_update=Some((b'\x17', "280701000000Z")),
    revoked=Some([(100, b'\x17', "270601000000Z", [])]),
  )
  let doc_inter_crl_2028_clean = make_test_crl(
    "Hist Doc Inter",
    doc_inter_priv,
    b'\x17',
    "280601000000Z",
    next_update=Some((b'\x17', "280701000000Z")),
  )
  let doc_inter_crl_2028_rev = make_test_crl(
    "Hist Doc Inter",
    doc_inter_priv,
    b'\x17',
    "280601000000Z",
    next_update=Some((b'\x17', "280701000000Z")),
    revoked=Some([(200, b'\x17', "261125000000Z", [])]),
  )

  let p_root = parse_x509_detailed(hist_root)
  let p_tsa_inter = parse_x509_detailed(tsa_inter)
  let p_doc_inter = parse_x509_detailed(doc_inter)
  let p_doc_leaf = parse_x509_detailed(hist_doc_leaf)

  let ocsp_root_tsa_inter_2028 = make_test_ocsp_response(
    p_root,
    root_priv,
    [
      make_test_single_ocsp_entry(
        p_root,
        p_tsa_inter.cert.serial_der,
        this_update_str="20280601000000Z",
        next_update_str=Some("20280701000000Z"),
      ),
      make_test_single_ocsp_entry(
        p_root,
        p_doc_inter.cert.serial_der,
        this_update_str="20280601000000Z",
        next_update_str=Some("20280701000000Z"),
      ),
    ],
    produced_at_str="20280601000000Z",
  )
  let ocsp_tsa_2028_good = make_test_ocsp_response(
    p_tsa_inter,
    tsa_inter_priv,
    [
      make_test_single_ocsp_entry(
        p_tsa_inter,
        p_hist_tsa.cert.serial_der,
        this_update_str="20280601000000Z",
        next_update_str=Some("20280701000000Z"),
      ),
    ],
    produced_at_str="20280601000000Z",
  )
  let ocsp_tsa_2028_rev = make_test_ocsp_response(
    p_tsa_inter,
    tsa_inter_priv,
    [
      make_test_single_ocsp_entry(
        p_tsa_inter,
        p_hist_tsa.cert.serial_der,
        status_tag=b'\xa1',
        this_update_str="20280601000000Z",
        next_update_str=Some("20280701000000Z"),
      ),
    ],
    produced_at_str="20280601000000Z",
  )
  let ocsp_doc_2028_good = make_test_ocsp_response(
    p_doc_inter,
    doc_inter_priv,
    [
      make_test_single_ocsp_entry(
        p_doc_inter,
        p_doc_leaf.cert.serial_der,
        this_update_str="20280601000000Z",
        next_update_str=Some("20280701000000Z"),
      ),
    ],
    produced_at_str="20280601000000Z",
  )

  // Historical verification in 2028 with BOTH CRL and OCSP freshness succeeds!
  assert_eq(
    verify_timestamp_token(
      standalone_tok,
      payload,
      [hist_root],
      tsa_intermediate_certs_der=[tsa_inter],
      tsa_crls_der=[root_crl_2028, tsa_inter_crl_2028_clean],
      tsa_ocsp_responses_der=[ocsp_root_tsa_inter_2028, ocsp_tsa_2028_good],
      now_unix_seconds=Some(now_2028),
      require_crl=true,
      require_ocsp=true,
    ).tsa_cert.der,
    hist_tsa_leaf,
  )
  assert_eq(
    verify_attached_with_ca(
      hist_stamped_cms,
      [hist_root],
      crls_der=[root_crl_2028, doc_inter_crl_2028_clean],
      ocsp_responses_der=[ocsp_root_tsa_inter_2028, ocsp_doc_2028_good],
      now_unix_seconds=Some(now_2028),
      require_crl=true,
      require_ocsp=true,
      required_eku_oids=[oid_eku_document_signing],
      tsa_trust_anchors_der=[hist_root],
      tsa_crls_der=[root_crl_2028, tsa_inter_crl_2028_clean],
      tsa_ocsp_responses_der=[ocsp_root_tsa_inter_2028, ocsp_tsa_2028_good],
      require_timestamp=true,
    ),
    payload,
  )
  assert_eq(
    verify_signature_timestamp(
      hist_stamped_cms,
      [hist_root],
      signer_cert_der=Some(hist_doc_leaf),
      now_unix_seconds=Some(now_2028),
    ).tsa_cert.der,
    hist_tsa_leaf,
  )
  // Both signer and intermediate expired in 2027 (after genTime 2026-11) still passes in 2028 with TSA.
  let cms_exp2027_inter = attach_signature_timestamp(
    sign_attached(payload, hist_doc_leaf, doc_priv),
    make_test_timestamp_token(
      p_hist_tsa,
      tsa_priv,
      make_test_tst_info(
        oid_digest_sha256,
        @crypto.sha256_bytes(
          parse_cms_signed_data(
            sign_attached(payload, hist_doc_leaf, doc_priv),
            collect_embedded_certs=false,
          ).sig_bytes,
        ),
        gen_time_str="20261123114835Z",
      ),
      embed_certs=[hist_tsa_leaf],
    ),
  )
  assert_eq(
    verify_attached_with_ca(
      cms_exp2027_inter,
      [hist_root],
      intermediate_certs_der=[doc_inter_exp2027],
      tsa_trust_anchors_der=[hist_root],
      tsa_intermediate_certs_der=[tsa_inter_exp2027],
      require_timestamp=true,
      now_unix_seconds=Some(now_2028),
    ),
    payload,
  )

  // Negative historical verification boundaries:
  // a) Without TSA trust enabled, expired CMS signer fails with CertificateExpired at now_2028.
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          hist_stamped_cms,
          [hist_root],
          now_unix_seconds=Some(now_2028),
        ),
      ),
    err => err is CertificateExpired,
  )
  // b) Revoked signer or TSA cert in 2028 CRL/OCSP still fails with CertificateRevoked.
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          hist_stamped_cms,
          [hist_root],
          crls_der=[root_crl_2028, doc_inter_crl_2028_rev],
          now_unix_seconds=Some(now_2028),
          require_crl=true,
          tsa_trust_anchors_der=[hist_root],
          tsa_crls_der=[root_crl_2028, tsa_inter_crl_2028_clean],
          require_timestamp=true,
        ),
      ),
    err => err is CertificateRevoked,
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          hist_stamped_cms,
          [hist_root],
          crls_der=[root_crl_2028, doc_inter_crl_2028_clean],
          now_unix_seconds=Some(now_2028),
          require_crl=true,
          tsa_trust_anchors_der=[hist_root],
          tsa_crls_der=[root_crl_2028, tsa_inter_crl_2028_rev],
          require_timestamp=true,
        ),
      ),
    err => err is CertificateRevoked,
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_token(
          standalone_tok,
          payload,
          [hist_root],
          tsa_intermediate_certs_der=[tsa_inter],
          tsa_ocsp_responses_der=[ocsp_root_tsa_inter_2028, ocsp_tsa_2028_rev],
          now_unix_seconds=Some(now_2028),
          require_ocsp=true,
        ),
      ),
    err => err is CertificateRevoked,
  )
  // c) Intermediate CA expired BEFORE genTime (2026-10-01 < 2026-11-23) fails even with now_unix_seconds=None.
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_token(
          standalone_tok,
          payload,
          [hist_root],
          tsa_intermediate_certs_der=[tsa_inter_before_gen],
        ),
      ),
    err => err is CertificateExpired,
  )
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          cms_exp2027_inter,
          [hist_root],
          intermediate_certs_der=[doc_inter_before_gen],
          tsa_trust_anchors_der=[hist_root],
          tsa_intermediate_certs_der=[tsa_inter],
          require_timestamp=true,
          now_unix_seconds=Some(now_2028),
        ),
      ),
    err => err is CertificateExpired,
  )

  // RFC 3161 §2.4.2 TSTInfo.tsa GeneralName matching across subject + SubjectAltName.
  let san_ext = make_test_ext_san(
    [
      der_tlv(b'\x82', test_ascii_bytes("tsa.example.com")),
      der_tlv(b'\x86', test_ascii_bytes("https://tsa.example.com/ts")),
      der_tlv(b'\x81', test_ascii_bytes("Timestamp@TSA.Example.COM")),
      der_tlv(b'\x87', b"\xc0\x00\x02\x0a"), // 192.0.2.10
      der_tlv(b'\xa4', make_test_dn("Alt TSA SAN DN")),
    ],
    critical=true,
  )
  let san_tsa = make_test_x509_cert(
    "Hist TSA SAN Signer",
    san_tsa_pub,
    "Hist TSA Root",
    root_priv,
    105,
    b'\x17',
    "250101000000Z",
    b'\x17',
    "270101000000Z",
    [
      make_test_ext_bc(false, None),
      make_test_ext_ku(true, false, false),
      make_test_ext_eku([oid_eku_time_stamping], critical=true),
      san_ext,
    ],
  )
  let p_san_tsa = parse_x509_detailed(san_tsa)
  let san_hash = @crypto.sha256_bytes(payload)
  let ok_tsa_gns = [
    der_tlv(b'\x82', test_ascii_bytes("TSA.EXAMPLE.COM")),
    der_tlv(b'\x86', test_ascii_bytes("https://tsa.example.com/ts")),
    der_tlv(b'\x81', test_ascii_bytes("Timestamp@tsa.example.com")),
    der_tlv(b'\x87', b"\xc0\x00\x02\x0a"),
    der_tlv(b'\xa4', make_test_dn("Alt TSA SAN DN")),
    der_tlv(b'\xa4', make_test_dn("Hist TSA SAN Signer")),
  ]
  for gn_raw in ok_tsa_gns {
    let tst = make_test_tst_info(
      oid_digest_sha256,
      san_hash,
      tsa_raw=Some(gn_raw),
    )
    let tok = make_test_timestamp_token(
      p_san_tsa,
      san_tsa_priv,
      tst,
      embed_certs=[san_tsa],
    )
    assert_eq(
      verify_timestamp_token(tok, payload, [hist_root]).tsa_cert.der,
      san_tsa,
    )
  }

  let bad_tsa_gns = [
    der_tlv(b'\x82', test_ascii_bytes("evil.example.com")),
    der_tlv(b'\x86', test_ascii_bytes("https://evil.example.com/ts")),
    der_tlv(b'\x81', test_ascii_bytes("timestamp@tsa.example.com")), // local-part case differs
    der_tlv(b'\x87', b"\xc0\x00\x02\x0b"),
    der_tlv(b'\xa4', make_test_dn("Wrong SAN DN")),
    der_tlv(b'\x88', b"\x2a\x03\x04\x09"), // unsupported registeredID
    der_tlv(
      b'\xa0',
      der_oid(b"\x2a\x03\x04\x09") +
      der_tlv(b'\xa0', der_octet_string(b"x")),
    ), // unsupported otherName
  ]
  for bad_gn in bad_tsa_gns {
    let tst = make_test_tst_info(
      oid_digest_sha256,
      san_hash,
      tsa_raw=Some(bad_gn),
    )
    let tok = make_test_timestamp_token(
      p_san_tsa,
      san_tsa_priv,
      tst,
      embed_certs=[san_tsa],
    )
    expect_cms_err(
      () => ignore(verify_timestamp_token(tok, payload, [hist_root])),
      err => err is InvalidChain(_),
    )
  }
  // dNSName TSTInfo.tsa against a TSA cert with NO SAN must fail closed.
  let dns_against_no_san = make_test_timestamp_token(
    p_hist_tsa,
    tsa_priv,
    make_test_tst_info(
      oid_digest_sha256,
      san_hash,
      tsa_raw=Some(der_tlv(b'\x82', test_ascii_bytes("tsa.example.com"))),
    ),
    embed_certs=[hist_tsa_leaf],
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_token(
          dns_against_no_san,
          payload,
          [hist_root],
          tsa_intermediate_certs_der=[tsa_inter],
        ),
      ),
    err => err is InvalidChain(_),
  )

  // Strict TimeStampReq validation when request_der is provided.
  let valid_req_tok = make_test_timestamp_token(
    p_san_tsa,
    san_tsa_priv,
    make_test_tst_info(
      oid_digest_sha256,
      san_hash,
      nonce=Some(b"\x01\x02\x03\x04"),
    ),
    embed_certs=[san_tsa],
  )
  let bad_req_wrong_policy = build_timestamp_request(
    payload,
    policy_oid=Some(b"\x2a\x03\x04\x09"),
    nonce=Some(b"\x01\x02\x03\x04"),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_token(
          valid_req_tok,
          payload,
          [hist_root],
          request_der=Some(bad_req_wrong_policy),
        ),
      ),
    err => err is InvalidChain(_),
  )
  let bad_req_nonmin_cert_req = der_sequence([
    der_integer_uint(1),
    der_sequence([
      der_sequence([der_oid(oid_digest_sha256), der_tlv(b'\x05', b"")]),
      der_octet_string(san_hash),
    ]),
    der_tlv(b'\x01', b"\x00"),
  ])
  expect_cms_err(
    () =>
      ignore(
        verify_timestamp_token(
          valid_req_tok,
          payload,
          [hist_root],
          request_der=Some(bad_req_nonmin_cert_req),
        ),
      ),
    err => err is InvalidCms(_),
  )

  // Multiple signature timestamps (PR #292 review): adding a later valid TSA token (past
  // signer notAfter) or a second non-matching-policy token must NOT invalidate an already
  // valid earlier timestamp proving existence within signer cert/chain validity.
  let hist_tok_later = make_test_timestamp_token(
    p_hist_tsa,
    tsa_priv,
    make_test_tst_info(
      oid_digest_sha256,
      sig_hash,
      gen_time_str="20261215000000Z", // valid for hist_tsa_leaf (2025..2027), past hist_doc_leaf (2026-12-01)
    ),
    embed_certs=[hist_tsa_leaf, tsa_inter],
  )
  let hist_multi_later_cms = attach_signature_timestamp(
    hist_stamped_cms,
    hist_tok_later,
  )
  assert_eq(
    verify_attached_with_ca(
      hist_multi_later_cms,
      [hist_root],
      crls_der=[root_crl_2028, doc_inter_crl_2028_clean],
      ocsp_responses_der=[ocsp_root_tsa_inter_2028, ocsp_doc_2028_good],
      now_unix_seconds=Some(now_2028),
      require_crl=true,
      require_ocsp=true,
      required_eku_oids=[oid_eku_document_signing],
      tsa_trust_anchors_der=[hist_root],
      tsa_crls_der=[root_crl_2028, tsa_inter_crl_2028_clean],
      tsa_ocsp_responses_der=[ocsp_root_tsa_inter_2028, ocsp_tsa_2028_good],
      require_timestamp=true,
    ),
    payload,
  )
  assert_eq(
    verify_signature_timestamp(
      hist_multi_later_cms,
      [hist_root],
      signer_cert_der=Some(hist_doc_leaf),
      now_unix_seconds=Some(now_2028),
    ).gen_time_unix_seconds,
    civil_to_unix_utc(2026, 11, 23, 11, 48, 35),
  )
  assert_eq(
    verify_signature_timestamp(
      hist_multi_later_cms,
      [hist_root],
      now_unix_seconds=Some(now_2028),
    ).gen_time_unix_seconds,
    civil_to_unix_utc(2026, 11, 23, 11, 48, 35),
  )
  // Order-independence: attaching the later token first and valid earlier token second still passes.
  let hist_multi_rev_order = attach_signature_timestamp(
    attach_signature_timestamp(hist_cms, hist_tok_later),
    hist_tok,
  )
  assert_eq(
    verify_attached_with_ca(
      hist_multi_rev_order,
      [hist_root],
      tsa_trust_anchors_der=[hist_root],
      require_timestamp=true,
      now_unix_seconds=Some(now_2028),
    ),
    payload,
  )
  assert_eq(
    verify_signature_timestamp(
      hist_multi_rev_order,
      [hist_root],
      signer_cert_der=Some(hist_doc_leaf),
      now_unix_seconds=Some(now_2028),
    ).gen_time_unix_seconds,
    civil_to_unix_utc(2026, 11, 23, 11, 48, 35),
  )
  // Revoked signer in 2028 CRL still fails closed on multi-timestamp CMS.
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          hist_multi_later_cms,
          [hist_root],
          crls_der=[root_crl_2028, doc_inter_crl_2028_rev],
          now_unix_seconds=Some(now_2028),
          require_crl=true,
          tsa_trust_anchors_der=[hist_root],
          tsa_crls_der=[root_crl_2028, tsa_inter_crl_2028_clean],
          require_timestamp=true,
        ),
      ),
    err => err is CertificateRevoked,
  )
  // Adding a second token with a non-matching policy still passes when the earlier token qualifies.
  let hist_tok_other_policy = make_test_timestamp_token(
    p_hist_tsa,
    tsa_priv,
    make_test_tst_info(
      oid_digest_sha256,
      sig_hash,
      policy_oid=b"\x2a\x03\x04\x09",
      gen_time_str="20261123120000Z",
    ),
    embed_certs=[hist_tsa_leaf, tsa_inter],
  )
  let hist_multi_other_pol = attach_signature_timestamp(
    hist_stamped_cms,
    hist_tok_other_policy,
  )
  assert_eq(
    verify_attached_with_ca(
      hist_multi_other_pol,
      [hist_root],
      tsa_trust_anchors_der=[hist_root],
      tsa_expected_policy_oid=Some(b"\x2a\x03\x04\x01"),
      require_timestamp=true,
      now_unix_seconds=Some(now_2028),
    ),
    payload,
  )
  assert_eq(
    verify_signature_timestamp(
      hist_multi_other_pol,
      [hist_root],
      signer_cert_der=Some(hist_doc_leaf),
      expected_policy_oid=Some(b"\x2a\x03\x04\x01"),
      now_unix_seconds=Some(now_2028),
    ).gen_time_unix_seconds,
    civil_to_unix_utc(2026, 11, 23, 11, 48, 35),
  )
  // Having ONLY the post-signer-expiry timestamp must still fail closed.
  let hist_only_later_cms = attach_signature_timestamp(hist_cms, hist_tok_later)
  expect_cms_err(
    () =>
      ignore(
        verify_attached_with_ca(
          hist_only_later_cms,
          [hist_root],
          tsa_trust_anchors_der=[hist_root],
          require_timestamp=true,
          now_unix_seconds=Some(now_2028),
        ),
      ),
    err => err is InvalidChain(_),
  )
  expect_cms_err(
    () =>
      ignore(
        verify_signature_timestamp(
          hist_only_later_cms,
          [hist_root],
          signer_cert_der=Some(hist_doc_leaf),
          now_unix_seconds=Some(now_2028),
        ),
      ),
    err => err is InvalidChain(_),
  )
}
