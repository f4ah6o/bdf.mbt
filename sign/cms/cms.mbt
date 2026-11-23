///|
#derive(Eq)
priv enum CmsDigestAlg {
  Sha256
  Sha512
}

///|
fn parse_digest_alg(
  elem : DerElement,
  depth : Int32,
) -> CmsDigestAlg raise CmsError {
  let parts = der_expect_sequence(elem, depth, "digestAlgorithm") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if parts.length() == 0 || parts.length() > 2 {
    raise InvalidCms("invalid digestAlgorithm length")
  }
  if parts.length() == 2 && (parts[1].tag != b'\x05' || parts[1].value.length() != 0) {
    raise InvalidCms("expected NULL parameters on digestAlgorithm")
  }
  let oid = der_read_oid(parts[0])
  if oid == oid_sha256[:] {
    Sha256
  } else if oid == oid_sha512[:] {
    Sha512
  } else {
    raise UnsupportedAlgorithm("unsupported digestAlgorithm")
  }
}

///|
fn parse_signer_sig_alg(
  elem : DerElement,
  depth : Int32,
  digest_alg : CmsDigestAlg,
) -> CmsSigAlg raise CmsError {
  let parts = der_expect_sequence(elem, depth, "signatureAlgorithm") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if parts.length() == 0 || parts.length() > 2 {
    raise InvalidCms("invalid signatureAlgorithm length")
  }
  let oid = der_read_oid(parts[0])
  match digest_alg {
    Sha256 =>
      if oid == oid_ecdsa_sha256[:] {
        if parts.length() != 1 {
          raise UnsupportedAlgorithm("unexpected parameters on ecdsa-with-SHA256")
        }
        EcdsaSha256
      } else if oid == oid_rsa_encryption[:] || oid == oid_sha256_with_rsa[:] {
        if parts.length() != 2 ||
          parts[1].tag != b'\x05' ||
          parts[1].value.length() != 0 {
          raise UnsupportedAlgorithm(
            "expected NULL parameters on RSA signatureAlgorithm",
          )
        }
        RsaSha256
      } else {
        raise UnsupportedAlgorithm(
          "unsupported or mismatched SHA-256 signatureAlgorithm",
        )
      }
    Sha512 =>
      if oid == oid_ed25519[:] {
        if parts.length() != 1 {
          raise UnsupportedAlgorithm("unexpected parameters on Ed25519 signatureAlgorithm")
        }
        Ed25519
      } else {
        raise UnsupportedAlgorithm(
          "unsupported or mismatched SHA-512 signatureAlgorithm",
        )
      }
  }
}

///|
fn verify_signed_attrs(
  attrs_elem : DerElement,
  expected_digest : Bytes,
  depth : Int32,
) -> Bytes raise CmsError {
  let attrs = der_read_children(attrs_elem.value, depth)
  if attrs.is_empty() {
    raise InvalidCms("signedAttrs cannot be empty")
  }
  let mut content_types = 0
  let mut message_digests = 0
  for attr in attrs {
    let pair = der_expect_sequence(attr, depth + 1, "Attribute") catch {
      err => raise InvalidCms(cms_error_message(err))
    }
    if pair.length() != 2 {
      raise InvalidCms("Attribute must contain type and values")
    }
    let attr_oid = der_read_oid(pair[0])
    let values = der_expect_set(pair[1], depth + 2, "Attribute values") catch {
      err => raise InvalidCms(cms_error_message(err))
    }
    if values.is_empty() {
      raise InvalidCms("Attribute values SET cannot be empty")
    }
    if attr_oid == oid_content_type[:] {
      if values.length() != 1 {
        raise InvalidCms("contentType attribute must have one value")
      }
      if der_read_oid(values[0]) != oid_data[:] {
        raise InvalidCms("signedAttrs contentType must be id-data")
      }
      content_types += 1
    } else if attr_oid == oid_message_digest[:] {
      if values.length() != 1 {
        raise InvalidCms("messageDigest attribute must have one value")
      }
      let digest = der_read_octet_string(values[0])
      if digest != expected_digest[:] {
        raise SignatureInvalid
      }
      message_digests += 1
    }
  }
  if content_types != 1 || message_digests != 1 {
    raise InvalidCms("signedAttrs must contain exactly one contentType and messageDigest")
  }
  der_tlv(b'\x31', attrs_elem.value.to_owned())
}

///|
fn decode_ecdsa_sig_value(sig_der : Bytes) -> (Bytes, Bytes) raise CmsError {
  let root = der_parse_exact(sig_der) catch {
    _ => raise SignatureInvalid
  }
  let parts = der_expect_sequence(root, 1, "Ecdsa-Sig-Value") catch {
    _ => raise SignatureInvalid
  }
  if parts.length() != 2 {
    raise SignatureInvalid
  }
  let r = der_read_nonneg_integer(parts[0]) catch {
    _ => raise SignatureInvalid
  }
  let s = der_read_nonneg_integer(parts[1]) catch {
    _ => raise SignatureInvalid
  }
  if r.length() == 0 || r.length() > 32 || s.length() == 0 || s.length() > 32 {
    raise SignatureInvalid
  }
  (r.to_owned(), s.to_owned())
}

///|
fn find_trusted_x509(
  trusted : Array[X509Certificate],
  issuer_der : BytesView,
  serial_der : BytesView,
) -> X509Certificate? {
  for cert in trusted {
    if cert.issuer_der[:] == issuer_der && cert.serial_der[:] == serial_der {
      return Some(cert)
    }
  }
  None
}

///|
const MaxEmbeddedCmsCerts : Int32 = 16

///|
const MaxChainVerificationSignatures : Int32 = 64

///|
priv struct ParsedCmsSignedData {
  payload : Bytes
  embedded_certs_raw : Array[Bytes]
  embedded_crls_raw : Array[Bytes]
  embedded_ocsp_raw : Array[(Bytes, Bool)]
  signature_timestamp_tokens_raw : Array[Bytes]
  issuer_der : Bytes
  serial_der : Bytes
  signed_input : Bytes
  sig_alg : CmsSigAlg
  sig_bytes : Bytes
}

///|
fn parse_cms_signed_data(
  cms_der : Bytes,
  collect_embedded_certs~ : Bool,
) -> ParsedCmsSignedData raise CmsError {
  let root = der_parse_exact(cms_der)
  let content_info = der_expect_sequence(root, 1, "ContentInfo") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if content_info.length() != 2 ||
    der_read_oid(content_info[0]) != oid_signed_data[:] ||
    content_info[1].tag != b'\xa0' {
    raise InvalidCms("expected CMS SignedData ContentInfo")
  }
  let sd_elems = der_read_children(content_info[1].value, 2) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if sd_elems.length() != 1 {
    raise InvalidCms("invalid SignedData wrapper")
  }
  let sd = der_expect_sequence(sd_elems[0], 3, "SignedData") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if sd.length() < 4 {
    raise InvalidCms("incomplete SignedData")
  }
  let sd_version = der_read_small_int(sd[0]) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if sd_version != 1 && sd_version != 5 {
    raise InvalidCms("only CMS SignedData v1 and v5 are supported")
  }
  let digest_algs = der_expect_set(sd[1], 4, "digestAlgorithms") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if digest_algs.is_empty() {
    raise InvalidCms("digestAlgorithms cannot be empty")
  }
  let sd_digest_algs : Array[CmsDigestAlg] = []
  for alg in digest_algs {
    sd_digest_algs.push(parse_digest_alg(alg, 5))
  }
  let encap = der_expect_sequence(sd[2], 4, "encapContentInfo") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if encap.length() != 2 ||
    der_read_oid(encap[0]) != oid_data[:] ||
    encap[1].tag != b'\xa0' {
    raise InvalidCms("expected attached id-data encapContentInfo")
  }
  let econtent_items = der_read_children(encap[1].value, 5) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if econtent_items.length() != 1 {
    raise InvalidCms("invalid encapContentInfo eContent")
  }
  let payload = der_read_octet_string(econtent_items[0]).to_owned()
  if payload.length() == 0 {
    raise InvalidCms("CMS attached payload cannot be empty")
  }

  let embedded_certs_raw : Array[Bytes] = []
  let embedded_crls_raw : Array[Bytes] = []
  let embedded_ocsp_raw : Array[(Bytes, Bool)] = []
  let mut has_other_rev_info = false
  let mut idx = 3
  if idx < sd.length() && sd[idx].tag == b'\xa0' {
    let cert_choices = der_read_children(sd[idx].value, 4) catch {
      err => raise InvalidCms(cms_error_message(err))
    }
    if collect_embedded_certs {
      if cert_choices.length() > MaxEmbeddedCmsCerts {
        raise InvalidCms("too many embedded certificates in SignedData")
      }
      for choice in cert_choices {
        if choice.tag == b'\x30' {
          embedded_certs_raw.push(choice.raw.to_owned())
        }
      }
    }
    idx += 1
  }
  if idx < sd.length() && sd[idx].tag == b'\xa1' {
    let crl_choices = der_read_children(sd[idx].value, 4) catch {
      err => raise InvalidCms(cms_error_message(err))
    }
    for choice in crl_choices {
      if choice.tag == b'\x30' {
        if collect_embedded_certs {
          if embedded_crls_raw.length() >= MaxEmbeddedCmsCrls {
            raise InvalidCms("too many embedded CRLs in SignedData")
          }
          embedded_crls_raw.push(choice.raw.to_owned())
        }
      } else if choice.tag == b'\xa1' {
        has_other_rev_info = true
        let ori_parts = der_read_children(choice.value, 5) catch {
          err => raise InvalidCms(cms_error_message(err))
        }
        if ori_parts.length() != 2 {
          raise InvalidCms("invalid OtherRevocationInfoFormat")
        }
        let ori_oid = der_read_oid(ori_parts[0]) catch {
          err => raise InvalidCms(cms_error_message(err))
        }
        if collect_embedded_certs {
          if ori_oid == oid_ri_ocsp_response[:] {
            if embedded_ocsp_raw.length() >= MaxEmbeddedCmsOcspResponses {
              raise InvalidCms("too many embedded OCSP responses in SignedData")
            }
            embedded_ocsp_raw.push((ori_parts[1].raw.to_owned(), true))
          } else if ori_oid == oid_ocsp_basic[:] {
            if embedded_ocsp_raw.length() >= MaxEmbeddedCmsOcspResponses {
              raise InvalidCms("too many embedded OCSP responses in SignedData")
            }
            embedded_ocsp_raw.push((ori_parts[1].raw.to_owned(), false))
          }
        }
      } else {
        raise InvalidCms("unsupported RevocationInfoChoice in SignedData")
      }
    }
    idx += 1
  }
  if has_other_rev_info && sd_version != 5 {
    raise InvalidCms(
      "SignedData with OtherRevocationInfoFormat requires version 5",
    )
  }
  if !has_other_rev_info && sd_version != 1 {
    raise InvalidCms(
      "only CMS SignedData v1 is supported without OtherRevocationInfoFormat",
    )
  }
  if idx != sd.length() - 1 {
    raise InvalidCms("unexpected elements in SignedData")
  }
  let signer_infos = der_expect_set(sd[idx], 4, "signerInfos") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if signer_infos.length() != 1 {
    raise InvalidCms("expected exactly one SignerInfo")
  }
  let si = der_expect_sequence(signer_infos[0], 5, "SignerInfo") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if si.length() < 5 {
    raise InvalidCms("incomplete SignerInfo")
  }
  let si_version = der_read_small_int(si[0]) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if si_version != 1 {
    raise InvalidCms("only SignerInfo v1 IssuerAndSerialNumber is supported")
  }
  let sid = der_expect_sequence(si[1], 6, "IssuerAndSerialNumber") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if sid.length() != 2 {
    raise InvalidCms("invalid IssuerAndSerialNumber")
  }
  ignore(der_expect_sequence(sid[0], 7, "SignerInfo issuer"))
  ignore(der_read_nonneg_integer(sid[1]))
  let si_digest_alg = parse_digest_alg(si[2], 6)
  if !sd_digest_algs.contains(si_digest_alg) {
    raise UnsupportedAlgorithm(
      "SignerInfo digestAlgorithm missing from SignedData digestAlgorithms",
    )
  }

  let has_signed_attrs = 3 < si.length() && si[3].tag == b'\xa0'
  let sig_alg_idx = if has_signed_attrs { 4 } else { 3 }
  if sig_alg_idx + 2 > si.length() {
    raise InvalidCms("missing signatureAlgorithm or signature in SignerInfo")
  }
  let sig_alg = parse_signer_sig_alg(si[sig_alg_idx], 6, si_digest_alg)
  let sig_bytes = der_read_octet_string(si[sig_alg_idx + 1]).to_owned()
  let si_idx = sig_alg_idx + 2
  let signed_input = if has_signed_attrs {
    let payload_digest = match si_digest_alg {
      Sha256 => @crypto.sha256_bytes(payload)
      Sha512 => @crypto.sha512_bytes(payload)
    }
    verify_signed_attrs(si[3], payload_digest, 6)
  } else {
    payload
  }
  let signature_timestamp_tokens_raw : Array[Bytes] = []
  if si_idx < si.length() {
    if si_idx == si.length() - 1 && si[si_idx].tag == b'\xa1' {
      let uattrs = der_read_children(si[si_idx].value, 6) catch {
        err => raise InvalidCms(cms_error_message(err))
      }
      if uattrs.is_empty() {
        raise InvalidCms("unsignedAttrs cannot be empty")
      }
      if uattrs.length() > MaxUnsignedCmsAttrs {
        raise InvalidCms("too many unsigned attributes in SignerInfo")
      }
      let seen_uattr_oids : Array[Bytes] = []
      for uattr in uattrs {
        let pair = der_expect_sequence(uattr, 7, "UnsignedAttribute") catch {
          err => raise InvalidCms(cms_error_message(err))
        }
        if pair.length() != 2 {
          raise InvalidCms("UnsignedAttribute must contain type and values")
        }
        let attr_oid = der_read_oid(pair[0]).to_owned() catch {
          err => raise InvalidCms(cms_error_message(err))
        }
        if seen_uattr_oids.contains(attr_oid) {
          raise InvalidCms("duplicate unsigned attribute OID in SignerInfo")
        }
        seen_uattr_oids.push(attr_oid)
        let values = der_expect_set(pair[1], 8, "UnsignedAttribute values") catch {
          err => raise InvalidCms(cms_error_message(err))
        }
        if values.is_empty() {
          raise InvalidCms("UnsignedAttribute values SET cannot be empty")
        }
        if collect_embedded_certs &&
          attr_oid[:] == oid_aa_signature_timestamp_token[:] {
          for tok_elem in values {
            if signature_timestamp_tokens_raw.length() >=
              MaxSignatureTimestampTokens {
              raise InvalidCms("too many signatureTimeStampToken values")
            }
            if tok_elem.tag != b'\x30' {
              raise InvalidCms(
                "signatureTimeStampToken must be ContentInfo SEQUENCE",
              )
            }
            signature_timestamp_tokens_raw.push(tok_elem.raw.to_owned())
          }
        }
      }
    } else {
      raise InvalidCms("unexpected trailing element in SignerInfo")
    }
  }
  if sig_alg is EcdsaSha256 {
    ignore(decode_ecdsa_sig_value(sig_bytes))
  } else if sig_alg is Ed25519 && sig_bytes.length() != 64 {
    raise SignatureInvalid
  }
  {
    payload,
    embedded_certs_raw,
    embedded_crls_raw,
    embedded_ocsp_raw,
    signature_timestamp_tokens_raw,
    issuer_der: sid[0].raw.to_owned(),
    serial_der: sid[1].raw.to_owned(),
    signed_input,
    sig_alg,
    sig_bytes,
  }
}

///|
fn sign_attached_inner(
  payload : Bytes,
  cert_der : Bytes,
  chain_certs_der : Array[Bytes],
  private_key : Bytes,
  allow_only_p256 : Bool,
) -> Bytes raise CmsError {
  if chain_certs_der.length() > 7 {
    raise InvalidCms("too many chain certificates")
  }
  if payload.length() == 0 || payload.length() >= DerMaxBytes {
    raise InvalidCms("CMS payload size out of bounds")
  }
  let cert = parse_x509_certificate(cert_der)
  if allow_only_p256 && !(cert.public_key is P256(_)) {
    raise UnsupportedAlgorithm("only id-ecPublicKey with prime256v1 is supported")
  }
  let priv_key = parse_private_key_for_cert(private_key, cert)
  let all_certs : Array[Bytes] = [cert.der]
  for extra_der in chain_certs_der {
    let extra = parse_x509_certificate(extra_der)
    if allow_only_p256 && !(extra.public_key is P256(_)) {
      raise UnsupportedAlgorithm(
        "only id-ecPublicKey with prime256v1 is supported",
      )
    }
    if !all_certs.contains(extra.der) {
      all_certs.push(extra.der)
    }
  }
  let mut total_cert_bytes = 0
  for c in all_certs {
    total_cert_bytes += c.length()
  }
  if total_cert_bytes >= DerMaxBytes ||
    payload.length() >= DerMaxBytes - total_cert_bytes {
    raise InvalidCms("CMS output exceeds DER size limit")
  }
  let digest = match priv_key {
    Ed25519Priv(_) => @crypto.sha512_bytes(payload)
    _ => @crypto.sha256_bytes(payload)
  }
  let attr_content_type = der_sequence([
    der_oid(oid_content_type),
    der_set_sorted([der_oid(oid_data)]),
  ])
  let attr_message_digest = der_sequence([
    der_oid(oid_message_digest),
    der_set_sorted([der_octet_string(digest)]),
  ])
  let sorted_attrs_body = der_set_body_sorted([
    attr_content_type,
    attr_message_digest,
  ])
  let signed_input = der_tlv(b'\x31', sorted_attrs_body)
  let (digest_alg_der, sig_alg_der, sig_bytes) = match priv_key {
    P256Priv(d) => {
      let (r, s) = @crypto.p256_ecdsa_sign(d, signed_input) catch {
        _ => raise InvalidPrivateKey
      }
      let sig_der = der_sequence([
        der_integer_unsigned_bytes(r),
        der_integer_unsigned_bytes(s),
      ])
      (
        der_sequence([der_oid(oid_sha256)]),
        der_sequence([der_oid(oid_ecdsa_sha256)]),
        sig_der,
      )
    }
    RsaPriv(n, e, p, q, dp, dq, qinv) => {
      let sig_raw = @crypto.rsa_pkcs1v15_sha256_sign_crt(
        n, e, p, q, dp, dq, qinv, signed_input,
      ) catch {
        _ => raise InvalidPrivateKey
      }
      (
        der_sequence([der_oid(oid_sha256)]),
        der_sequence([der_oid(oid_rsa_encryption), der_tlv(b'\x05', b"")]),
        sig_raw,
      )
    }
    Ed25519Priv(seed) => {
      let sig_raw = @crypto.ed25519_sign(seed, signed_input) catch {
        _ => raise InvalidPrivateKey
      }
      (
        der_sequence([der_oid(oid_sha512)]),
        der_sequence([der_oid(oid_ed25519)]),
        sig_raw,
      )
    }
  }
  let sid = der_sequence([cert.issuer_der, cert.serial_der])
  let signer_info = der_sequence([
    der_integer_uint(1),
    sid,
    digest_alg_der,
    der_tlv(b'\xa0', sorted_attrs_body),
    sig_alg_der,
    der_octet_string(sig_bytes),
  ])
  let encap = der_sequence([
    der_oid(oid_data),
    der_tlv(b'\xa0', der_octet_string(payload)),
  ])
  let certs_content = if all_certs.length() == 1 {
    cert.der
  } else {
    der_set_body_sorted(all_certs)
  }
  let signed_data = der_sequence([
    der_integer_uint(1),
    der_set_sorted([digest_alg_der]),
    encap,
    der_tlv(b'\xa0', certs_content),
    der_set_sorted([signer_info]),
  ])
  let cms_der = der_sequence([
    der_oid(oid_signed_data),
    der_tlv(b'\xa0', signed_data),
  ])
  if cms_der.length() > DerMaxBytes {
    raise InvalidCms("CMS output exceeds DER size limit")
  }
  cms_der
}

///|
/// Sign `payload` into an attached RFC 5652 CMS SignedData DER using the
/// certificate's key algorithm (P-256/SHA-256, RSA-2048..4096/SHA-256, or
/// Ed25519/SHA-512), optionally embedding `chain_certs_der`.
pub fn sign_attached(
  payload : Bytes,
  cert_der : Bytes,
  private_key : Bytes,
  chain_certs_der~ : Array[Bytes] = [],
) -> Bytes raise CmsError {
  sign_attached_inner(payload, cert_der, chain_certs_der, private_key, false)
}

///|
/// Sign `payload` into an attached RFC 5652 CMS SignedData DER using P-256 / SHA-256
/// and embed `chain_certs_der` alongside the signer certificate.
pub fn sign_p256_attached_with_chain(
  payload : Bytes,
  cert_der : Bytes,
  chain_certs_der : Array[Bytes],
  private_key : Bytes,
) -> Bytes raise CmsError {
  sign_attached_inner(payload, cert_der, chain_certs_der, private_key, true)
}

///|
/// Sign `payload` into an attached RFC 5652 CMS SignedData DER using P-256 / SHA-256.
pub fn sign_p256_attached(
  payload : Bytes,
  cert_der : Bytes,
  private_key : Bytes,
) -> Bytes raise CmsError {
  sign_p256_attached_with_chain(payload, cert_der, [], private_key)
}

///|
fn verify_attached_inner(
  cms_der : Bytes,
  trusted_certs_der : Array[Bytes],
  allow_only_p256 : Bool,
) -> Bytes raise CmsError {
  if trusted_certs_der.is_empty() {
    raise UntrustedSigner
  }
  let trusted : Array[X509Certificate] = []
  for cert_der in trusted_certs_der {
    let cert = parse_x509_certificate(cert_der)
    if allow_only_p256 && !(cert.public_key is P256(_)) {
      raise UnsupportedAlgorithm(
        "only id-ecPublicKey with prime256v1 is supported",
      )
    }
    trusted.push(cert)
  }
  let parsed = parse_cms_signed_data(cms_der, collect_embedded_certs=false)
  if allow_only_p256 && !(parsed.sig_alg is EcdsaSha256) {
    raise UnsupportedAlgorithm(
      "only ecdsa-with-SHA256 signatureAlgorithm is supported",
    )
  }
  let matched = match
    find_trusted_x509(trusted, parsed.issuer_der[:], parsed.serial_der[:]) {
    Some(cert) => cert
    None => raise UntrustedSigner
  }
  if !key_matches_sig_alg(matched.public_key, parsed.sig_alg) ||
    !verify_signature_for_key(
      matched.public_key,
      parsed.sig_alg,
      parsed.signed_input,
      parsed.sig_bytes,
    ) {
    raise SignatureInvalid
  }
  parsed.payload
}

///|
/// Verify an attached RFC 5652 CMS SignedData DER against an explicit set of
/// trusted P-256, RSA, or Ed25519 certificates, returning the authenticated payload.
pub fn verify_attached(
  cms_der : Bytes,
  trusted_certs_der : Array[Bytes],
) -> Bytes raise CmsError {
  verify_attached_inner(cms_der, trusted_certs_der, false)
}

///|
/// Verify an attached RFC 5652 CMS SignedData DER against an explicit set of trusted
/// NIST P-256 certificates, requiring a single signer and returning the authenticated payload.
pub fn verify_p256_attached(
  cms_der : Bytes,
  trusted_certs_der : Array[Bytes],
) -> Bytes raise CmsError {
  verify_attached_inner(cms_der, trusted_certs_der, true)
}

///|
fn check_cert_time(
  cert : ParsedX509,
  now_unix_seconds : Int64?,
  now_nanos~ : Int32 = 0,
) -> CmsError? {
  match now_unix_seconds {
    None => None
    Some(now) =>
      if now < cert.not_before {
        Some(CertificateNotYetValid)
      } else if now > cert.not_after ||
        (now == cert.not_after && now_nanos > 0) {
        Some(CertificateExpired)
      } else {
        None
      }
  }
}

///|
fn verify_cert_signature(child : ParsedX509, issuer : ParsedX509) -> CmsError? {
  if child.tbs_sig_alg_raw != child.outer_sig_alg_raw {
    return Some(InvalidChain("certificate signatureAlgorithm mismatch"))
  }
  guard child.outer_sig_alg is Some(sig_alg) else {
    return Some(
      UnsupportedAlgorithm("unsupported certificate signatureAlgorithm"),
    )
  }
  if !key_matches_sig_alg(issuer.cert.public_key, sig_alg) {
    return Some(
      InvalidChain("certificate signatureAlgorithm does not match issuer key"),
    )
  }
  if child.signature_value.length() < 2 || child.signature_value[0] != b'\x00' {
    return Some(InvalidCertificate("invalid certificate signature BIT STRING"))
  }
  let sig_bytes = child.signature_value[1:].to_owned()
  if !verify_signature_for_key(
      issuer.cert.public_key,
      sig_alg,
      child.tbs_raw,
      sig_bytes,
    ) {
    return Some(InvalidChain("certificate signature verification failed"))
  }
  None
}

///|
fn narrow_eku(
  cert : ParsedX509,
  required_eku : Array[Bytes],
) -> Array[Bytes]? {
  if required_eku.is_empty() {
    return Some([])
  }
  if !cert.has_ext_key_usage || cert.ext_key_usage.contains(oid_eku_any) {
    return Some(required_eku)
  }
  let narrowed : Array[Bytes] = []
  for oid in required_eku {
    if cert.ext_key_usage.contains(oid) {
      narrowed.push(oid)
    }
  }
  if narrowed.is_empty() {
    None
  } else {
    Some(narrowed)
  }
}

///|
fn check_revocation_for_link(
  child : ParsedX509,
  issuer : ParsedX509,
  anchors : Array[ParsedX509],
  untrusted_pool : Array[ParsedX509],
  crls : Array[ParsedCrl],
  ocsps : Array[ParsedOcspResponse],
  now_unix_seconds : Int64?,
  max_ocsp_age_seconds : Int64?,
  require_crl : Bool,
  require_ocsp : Bool,
  require_revocation : Bool,
  checks_remaining : Ref[Int32],
) -> CmsError? {
  let crl_res = evaluate_crl_for_link(
    child, issuer, crls, now_unix_seconds, checks_remaining,
  )
  let ocsp_res = evaluate_ocsp_for_link(
    child,
    issuer,
    ocsps,
    anchors,
    untrusted_pool,
    crls,
    now_unix_seconds,
    max_ocsp_age_seconds,
    require_crl || require_ocsp || require_revocation,
    checks_remaining,
  )
  if crl_res.revoked || ocsp_res.revoked {
    return Some(CertificateRevoked)
  }
  if crl_res.matched_issuer && !crl_res.valid_crl_found {
    return crl_res.first_err
  }
  if ocsp_res.matched_cert && !ocsp_res.valid_good_found {
    return ocsp_res.first_err
  }
  if require_crl && !crl_res.valid_crl_found {
    return Some(InvalidChain("missing valid CRL for issuer"))
  }
  if require_ocsp && !ocsp_res.valid_good_found {
    return Some(InvalidChain("missing valid OCSP response for certificate"))
  }
  if require_revocation &&
    !crl_res.valid_crl_found &&
    !ocsp_res.valid_good_found {
    return Some(InvalidChain("missing valid CRL or OCSP revocation proof"))
  }
  None
}

///|
fn verify_chain_to_anchor(
  leaf : ParsedX509,
  anchors : Array[ParsedX509],
  untrusted_pool : Array[ParsedX509],
  crls : Array[ParsedCrl],
  ocsps : Array[ParsedOcspResponse],
  cert_time_unix_seconds : Int64?,
  cert_time_nanos : Int32,
  revocation_now_unix_seconds : Int64?,
  max_ocsp_age_seconds : Int64?,
  max_chain_depth : Int32,
  require_crl : Bool,
  require_ocsp : Bool,
  require_revocation : Bool,
  required_eku_oids : Array[Bytes],
) -> Unit raise CmsError {
  if leaf.has_unknown_critical_ext {
    raise InvalidChain("unknown critical extension in signer certificate")
  }
  if check_cert_time(leaf, cert_time_unix_seconds, now_nanos=cert_time_nanos)
    is Some(err) {
    raise err
  }
  if leaf.has_key_usage &&
    (leaf.key_usage & (KeyUsageDigitalSignature | KeyUsageContentCommitment)) ==
    0 {
    raise InvalidChain("signer certificate keyUsage forbids signing")
  }
  let leaf_eku = match narrow_eku(leaf, required_eku_oids) {
    Some(v) => v
    None =>
      raise InvalidChain("signer certificate extendedKeyUsage forbids required purpose")
  }
  for anchor in anchors {
    if anchor.cert.der == leaf.cert.der {
      return
    }
  }
  let checks_remaining = Ref(MaxChainVerificationSignatures)
  let best_err : Ref[CmsError?] = Ref(None)
  let record_err = (err : CmsError) => if err is CertificateRevoked ||
    best_err.val is None {
    best_err.val = Some(err)
  }
  let visited : Array[Bytes] = [leaf.cert.der]
  fn dfs(
    current : ParsedX509,
    depth : Int32,
    intermediates_seen : Int32,
    current_eku : Array[Bytes],
  ) -> Bool {
    for anchor in anchors {
      if anchor.cert.subject_der != current.cert.issuer_der ||
        visited.contains(anchor.cert.der) {
        continue
      }
      if anchor.has_unknown_critical_ext {
        record_err(InvalidChain("unknown critical extension in trust anchor"))
        continue
      }
      if check_cert_time(
          anchor,
          cert_time_unix_seconds,
          now_nanos=cert_time_nanos,
        )
        is Some(err) {
        record_err(err)
        continue
      }
      if anchor.version >= 2 &&
        (!anchor.has_basic_constraints || !anchor.is_ca) {
        record_err(InvalidChain("trust anchor is not a CA"))
        continue
      }
      if anchor.has_key_usage && (anchor.key_usage & KeyUsageKeyCertSign) == 0 {
        record_err(
          InvalidChain("trust anchor keyUsage forbids certificate signing"),
        )
        continue
      }
      if narrow_eku(anchor, current_eku) is None {
        record_err(
          InvalidChain("trust anchor extendedKeyUsage forbids required purpose"),
        )
        continue
      }
      if anchor.path_len_constraint is Some(limit) &&
        intermediates_seen > limit {
        record_err(InvalidChain("pathLenConstraint exceeded"))
        continue
      }
      if checks_remaining.val <= 0 {
        record_err(InvalidChain("certificate chain check budget exceeded"))
        return false
      }
      checks_remaining.val -= 1
      match verify_cert_signature(current, anchor) {
        Some(err) => {
          record_err(err)
          continue
        }
        None => ()
      }
      match
        check_revocation_for_link(
          current, anchor, anchors, untrusted_pool, crls, ocsps,
          revocation_now_unix_seconds, max_ocsp_age_seconds, require_crl,
          require_ocsp, require_revocation, checks_remaining,
        ) {
        None => return true
        Some(err) => record_err(err)
      }
    }
    for inter in untrusted_pool {
      if inter.cert.subject_der != current.cert.issuer_der ||
        visited.contains(inter.cert.der) {
        continue
      }
      if depth + 1 >= max_chain_depth {
        record_err(InvalidChain("certificate chain exceeds maximum depth"))
        continue
      }
      if inter.has_unknown_critical_ext {
        record_err(InvalidChain("unknown critical extension in intermediate CA"))
        continue
      }
      if check_cert_time(
          inter,
          cert_time_unix_seconds,
          now_nanos=cert_time_nanos,
        )
        is Some(err) {
        record_err(err)
        continue
      }
      if !inter.has_basic_constraints || !inter.is_ca {
        record_err(InvalidChain("intermediate certificate is not a CA"))
        continue
      }
      if inter.has_key_usage && (inter.key_usage & KeyUsageKeyCertSign) == 0 {
        record_err(
          InvalidChain("intermediate keyUsage forbids certificate signing"),
        )
        continue
      }
      let inter_eku = match narrow_eku(inter, current_eku) {
        Some(v) => v
        None => {
          record_err(
            InvalidChain(
              "intermediate extendedKeyUsage forbids required purpose",
            ),
          )
          continue
        }
      }
      if inter.path_len_constraint is Some(limit) && intermediates_seen > limit {
        record_err(InvalidChain("pathLenConstraint exceeded"))
        continue
      }
      if checks_remaining.val <= 0 {
        record_err(InvalidChain("certificate chain check budget exceeded"))
        return false
      }
      checks_remaining.val -= 1
      match verify_cert_signature(current, inter) {
        Some(err) => {
          record_err(err)
          continue
        }
        None => ()
      }
      match
        check_revocation_for_link(
          current, inter, anchors, untrusted_pool, crls, ocsps,
          revocation_now_unix_seconds, max_ocsp_age_seconds, require_crl,
          require_ocsp, require_revocation, checks_remaining,
        ) {
        Some(err) => {
          record_err(err)
          continue
        }
        None => ()
      }
      visited.push(inter.cert.der)
      let next_intermediates = if inter.cert.subject_der != inter.cert.issuer_der {
        intermediates_seen + 1
      } else {
        intermediates_seen
      }
      if dfs(inter, depth + 1, next_intermediates, inter_eku) {
        ignore(visited.pop())
        return true
      }
      ignore(visited.pop())
    }
    false
  }

  if !dfs(leaf, 0, 0, leaf_eku) {
    match best_err.val {
      Some(err) => raise err
      None => raise UntrustedSigner
    }
  }
}

///|
fn verify_attached_with_ca_inner(
  cms_der : Bytes,
  trust_anchors_der : Array[Bytes],
  intermediate_certs_der : Array[Bytes],
  crls_der : Array[Bytes],
  ocsp_responses_der : Array[Bytes],
  now_unix_seconds : Int64?,
  max_ocsp_age_seconds : Int64?,
  max_chain_depth : Int32,
  require_crl : Bool,
  require_ocsp : Bool,
  require_revocation : Bool,
  required_eku_oids : Array[Bytes],
  tsa_trust_anchors_der : Array[Bytes],
  tsa_intermediate_certs_der : Array[Bytes],
  tsa_crls_der : Array[Bytes],
  tsa_ocsp_responses_der : Array[Bytes],
  require_timestamp : Bool,
  tsa_expected_policy_oid : Bytes?,
  allow_only_p256 : Bool,
) -> Bytes raise CmsError {
  if trust_anchors_der.is_empty() {
    raise UntrustedSigner
  }
  if max_chain_depth < 1 || max_chain_depth > 8 {
    raise InvalidChain("invalid max_chain_depth")
  }
  if crls_der.length() > MaxCallerCrls {
    raise InvalidChain("too many CRLs")
  }
  if ocsp_responses_der.length() > MaxCallerOcspResponses {
    raise InvalidChain("too many OCSP responses")
  }
  if (require_crl || require_ocsp || require_revocation) &&
    now_unix_seconds is None {
    raise InvalidChain(
      "now_unix_seconds is required when strict revocation checking is enabled",
    )
  }
  if max_ocsp_age_seconds is Some(max_age) {
    if max_age < 0L {
      raise InvalidChain("invalid max_ocsp_age_seconds")
    }
    if now_unix_seconds is None {
      raise InvalidChain(
        "now_unix_seconds is required when max_ocsp_age_seconds is set",
      )
    }
  }
  for oid in required_eku_oids {
    if oid.length() == 0 {
      raise InvalidChain("invalid required EKU OID")
    }
  }
  let verify_tsa = require_timestamp || !tsa_trust_anchors_der.is_empty()
  if (require_timestamp ||
    tsa_expected_policy_oid is Some(_) ||
    !tsa_intermediate_certs_der.is_empty() ||
    !tsa_crls_der.is_empty() ||
    !tsa_ocsp_responses_der.is_empty()) &&
    tsa_trust_anchors_der.is_empty() {
    raise InvalidChain(
      "tsa_trust_anchors_der is required when timestamp verification is enabled",
    )
  }
  if verify_tsa {
    ignore(
      validate_timestamp_verifier_inputs(
        tsa_trust_anchors_der, tsa_intermediate_certs_der, tsa_crls_der, tsa_ocsp_responses_der,
        now_unix_seconds, max_chain_depth, require_crl, require_ocsp, require_revocation,
        max_ocsp_age_seconds, tsa_expected_policy_oid, None, false, allow_only_p256,
      ),
    )
  }
  let anchors : Array[ParsedX509] = []
  for cert_der in trust_anchors_der {
    let parsed_cert = parse_x509_detailed(cert_der)
    if allow_only_p256 && !(parsed_cert.cert.public_key is P256(_)) {
      raise UnsupportedAlgorithm(
        "only id-ecPublicKey with prime256v1 is supported",
      )
    }
    anchors.push(parsed_cert)
  }
  let untrusted_pool : Array[ParsedX509] = []
  let pool_ders : Array[Bytes] = []
  for cert_der in intermediate_certs_der {
    let parsed_cert = parse_x509_detailed(cert_der)
    if allow_only_p256 && !(parsed_cert.cert.public_key is P256(_)) {
      raise UnsupportedAlgorithm(
        "only id-ecPublicKey with prime256v1 is supported",
      )
    }
    if !pool_ders.contains(parsed_cert.cert.der) {
      pool_ders.push(parsed_cert.cert.der)
      untrusted_pool.push(parsed_cert)
    }
  }
  let crls : Array[ParsedCrl] = []
  let crl_ders : Array[Bytes] = []
  for crl_der in crls_der {
    let parsed_crl = parse_x509_crl(crl_der, allow_only_p256~)
    if !crl_ders.contains(parsed_crl.der) {
      crl_ders.push(parsed_crl.der)
      crls.push(parsed_crl)
    }
  }
  let ocsps : Array[ParsedOcspResponse] = []
  let ocsp_ders : Array[Bytes] = []
  for ocsp_der in ocsp_responses_der {
    let parsed_ocsp = parse_ocsp_response(ocsp_der, allow_only_p256~)
    if !ocsp_ders.contains(parsed_ocsp.der) {
      ocsp_ders.push(parsed_ocsp.der)
      ocsps.push(parsed_ocsp)
    }
  }
  let parsed = parse_cms_signed_data(cms_der, collect_embedded_certs=true)
  if allow_only_p256 && !(parsed.sig_alg is EcdsaSha256) {
    raise UnsupportedAlgorithm(
      "only ecdsa-with-SHA256 signatureAlgorithm is supported",
    )
  }
  for cert_der in parsed.embedded_certs_raw {
    if pool_ders.contains(cert_der) {
      continue
    }
    let parsed_cert = try {
      let c = parse_x509_detailed(cert_der)
      if allow_only_p256 && !(c.cert.public_key is P256(_)) {
        None
      } else {
        Some(c)
      }
    } catch {
      UnsupportedAlgorithm(_) => None
      err => raise err
    }
    if parsed_cert is Some(c) {
      pool_ders.push(c.cert.der)
      untrusted_pool.push(c)
    }
  }
  for crl_der in parsed.embedded_crls_raw {
    if crl_ders.contains(crl_der) {
      continue
    }
    let parsed_crl = try {
      Some(parse_x509_crl(crl_der, allow_only_p256~))
    } catch {
      UnsupportedAlgorithm(_) => None
      err => raise err
    }
    if parsed_crl is Some(c) {
      crl_ders.push(c.der)
      crls.push(c)
    }
  }
  for entry in parsed.embedded_ocsp_raw {
    let (raw_der, is_full_resp) = entry
    if ocsp_ders.contains(raw_der) {
      continue
    }
    let parsed_ocsp = try {
      Some(
        if is_full_resp {
          parse_ocsp_response(raw_der, allow_only_p256~)
        } else {
          parse_basic_ocsp_response(raw_der, allow_only_p256~)
        },
      )
    } catch {
      UnsupportedAlgorithm(_) => None
      err => raise err
    }
    if parsed_ocsp is Some(r) {
      ocsp_ders.push(r.der)
      ocsps.push(r)
    }
  }
  let candidates : Array[ParsedX509] = []
  for anchor in anchors {
    if anchor.cert.issuer_der[:] == parsed.issuer_der[:] &&
      anchor.cert.serial_der[:] == parsed.serial_der[:] {
      candidates.push(anchor)
    }
  }
  for cert in untrusted_pool {
    if cert.cert.issuer_der[:] == parsed.issuer_der[:] &&
      cert.cert.serial_der[:] == parsed.serial_der[:] &&
      !candidates.iter().any(existing => existing.cert.der == cert.cert.der) {
      candidates.push(cert)
    }
  }
  if candidates.is_empty() {
    raise UntrustedSigner
  }
  let verified_timestamps : Array[VerifiedTimestamp] = []
  let mut first_tsa_err : CmsError? = None
  if verify_tsa && !parsed.signature_timestamp_tokens_raw.is_empty() {
    for tok_der in parsed.signature_timestamp_tokens_raw {
      let ts_res : VerifiedTimestamp? = try {
        Some(
          verify_timestamp_token_inner(
            tok_der,
            parsed.sig_bytes,
            tsa_trust_anchors_der,
            tsa_intermediate_certs_der,
            tsa_crls_der,
            tsa_ocsp_responses_der,
            now_unix_seconds,
            max_chain_depth,
            require_crl,
            require_ocsp,
            require_revocation,
            max_ocsp_age_seconds,
            tsa_expected_policy_oid,
            None,
            None,
            None,
            false,
            allow_only_p256,
          ),
        )
      } catch {
        err => {
          if err is CertificateRevoked || first_tsa_err is None {
            first_tsa_err = Some(err)
          }
          None
        }
      }
      if ts_res is Some(verified_ts) {
        let mut already_seen = false
        for existing in verified_timestamps {
          if existing.gen_time_unix_seconds == verified_ts.gen_time_unix_seconds &&
            existing.gen_time_nanos == verified_ts.gen_time_nanos {
            already_seen = true
            break
          }
        }
        if !already_seen {
          verified_timestamps.push(verified_ts)
          let mut i = verified_timestamps.length() - 1
          while i > 0 &&
            timestamp_is_earlier(
              verified_timestamps[i],
              verified_timestamps[i - 1],
            ) {
            let tmp = verified_timestamps[i - 1]
            verified_timestamps[i - 1] = verified_timestamps[i]
            verified_timestamps[i] = tmp
            i -= 1
          }
        }
      }
    }
    if verified_timestamps.is_empty() {
      match first_tsa_err {
        Some(err) => raise err
        None => raise InvalidChain("missing signature timestamp token")
      }
    }
  }
  let mut first_err : CmsError? = None
  for leaf in candidates {
    let chain_err : CmsError? = if verified_timestamps.is_empty() {
      try {
        verify_chain_to_anchor(
          leaf, anchors, untrusted_pool, crls, ocsps, now_unix_seconds, 0,
          now_unix_seconds, max_ocsp_age_seconds, max_chain_depth, require_crl,
          require_ocsp, require_revocation, required_eku_oids,
        )
        None
      } catch {
        err => Some(err)
      }
    } else {
      let mut leaf_ts_err : CmsError? = None
      let mut matched_ts = false
      for verified_ts in verified_timestamps {
        if check_timestamp_within_cert(verified_ts, leaf) is Some(err) {
          if leaf_ts_err is None {
            leaf_ts_err = Some(err)
          }
          continue
        }
        let res : CmsError? = try {
          verify_chain_to_anchor(
            leaf,
            anchors,
            untrusted_pool,
            crls,
            ocsps,
            Some(verified_ts.gen_time_unix_seconds),
            verified_ts.gen_time_nanos,
            now_unix_seconds,
            max_ocsp_age_seconds,
            max_chain_depth,
            require_crl,
            require_ocsp,
            require_revocation,
            required_eku_oids,
          )
          None
        } catch {
          err => Some(err)
        }
        match res {
          None => {
            matched_ts = true
            break
          }
          Some(err) =>
            if err is CertificateRevoked || leaf_ts_err is None {
              leaf_ts_err = Some(err)
            }
        }
      }
      if matched_ts {
        None
      } else {
        leaf_ts_err
      }
    }
    match chain_err {
      Some(err) =>
        if err is CertificateRevoked || first_err is None {
          first_err = Some(err)
        }
      None =>
        if key_matches_sig_alg(leaf.cert.public_key, parsed.sig_alg) &&
          verify_signature_for_key(
            leaf.cert.public_key,
            parsed.sig_alg,
            parsed.signed_input,
            parsed.sig_bytes,
          ) {
          if verify_tsa && parsed.signature_timestamp_tokens_raw.is_empty() {
            if require_timestamp {
              let err = InvalidChain("missing signature timestamp token")
              if first_err is None {
                first_err = Some(err)
              }
              continue
            }
          }
          return parsed.payload
        } else if first_err is None {
          first_err = Some(SignatureInvalid)
        }
    }
  }
  match first_err {
    Some(err) => raise err
    None => raise UntrustedSigner
  }
}

///|
/// Verify an attached RFC 5652 CMS SignedData DER against X.509 trust anchors
/// (P-256, RSA-2048..4096, and Ed25519), validating intermediate CA chains,
/// BasicConstraints/KeyUsage/ExtendedKeyUsage, CRL and RFC 6960 OCSP
/// revocation, critical extensions, optional UTC validity time, and optional
/// RFC 3161 signature timestamps.
pub fn verify_attached_with_ca(
  cms_der : Bytes,
  trust_anchors_der : Array[Bytes],
  intermediate_certs_der~ : Array[Bytes] = [],
  crls_der~ : Array[Bytes] = [],
  ocsp_responses_der~ : Array[Bytes] = [],
  now_unix_seconds~ : Int64? = None,
  max_chain_depth~ : Int32 = 4,
  require_crl~ : Bool = false,
  require_ocsp~ : Bool = false,
  require_revocation~ : Bool = false,
  max_ocsp_age_seconds~ : Int64? = None,
  required_eku_oids~ : Array[Bytes] = [],
  tsa_trust_anchors_der~ : Array[Bytes] = [],
  tsa_intermediate_certs_der~ : Array[Bytes] = [],
  tsa_crls_der~ : Array[Bytes] = [],
  tsa_ocsp_responses_der~ : Array[Bytes] = [],
  require_timestamp~ : Bool = false,
  tsa_expected_policy_oid~ : Bytes? = None,
) -> Bytes raise CmsError {
  verify_attached_with_ca_inner(
    cms_der,
    trust_anchors_der,
    intermediate_certs_der,
    crls_der,
    ocsp_responses_der,
    now_unix_seconds,
    max_ocsp_age_seconds,
    max_chain_depth,
    require_crl,
    require_ocsp,
    require_revocation,
    required_eku_oids,
    tsa_trust_anchors_der,
    tsa_intermediate_certs_der,
    tsa_crls_der,
    tsa_ocsp_responses_der,
    require_timestamp,
    tsa_expected_policy_oid,
    false,
  )
}

///|
/// Verify an attached RFC 5652 CMS SignedData DER against NIST P-256 X.509 trust
/// anchors, validating intermediate CA chains, BasicConstraints/KeyUsage/EKU,
/// CRL and RFC 6960 OCSP revocation, critical extensions, optional UTC
/// validity time, and optional RFC 3161 signature timestamps.
pub fn verify_p256_attached_with_ca(
  cms_der : Bytes,
  trust_anchors_der : Array[Bytes],
  intermediate_certs_der~ : Array[Bytes] = [],
  crls_der~ : Array[Bytes] = [],
  ocsp_responses_der~ : Array[Bytes] = [],
  now_unix_seconds~ : Int64? = None,
  max_chain_depth~ : Int32 = 4,
  require_crl~ : Bool = false,
  require_ocsp~ : Bool = false,
  require_revocation~ : Bool = false,
  max_ocsp_age_seconds~ : Int64? = None,
  required_eku_oids~ : Array[Bytes] = [],
  tsa_trust_anchors_der~ : Array[Bytes] = [],
  tsa_intermediate_certs_der~ : Array[Bytes] = [],
  tsa_crls_der~ : Array[Bytes] = [],
  tsa_ocsp_responses_der~ : Array[Bytes] = [],
  require_timestamp~ : Bool = false,
  tsa_expected_policy_oid~ : Bytes? = None,
) -> Bytes raise CmsError {
  verify_attached_with_ca_inner(
    cms_der,
    trust_anchors_der,
    intermediate_certs_der,
    crls_der,
    ocsp_responses_der,
    now_unix_seconds,
    max_ocsp_age_seconds,
    max_chain_depth,
    require_crl,
    require_ocsp,
    require_revocation,
    required_eku_oids,
    tsa_trust_anchors_der,
    tsa_intermediate_certs_der,
    tsa_crls_der,
    tsa_ocsp_responses_der,
    require_timestamp,
    tsa_expected_policy_oid,
    true,
  )
}

///|
/// Return a synchronous `sign_cms` callback for `f4ah6o/bdf/sign/document`
/// supporting P-256, RSA, and Ed25519 keys with optional intermediate chain certs.
pub fn cms_signer(
  cert_der : Bytes,
  private_key : Bytes,
  chain_certs_der~ : Array[Bytes] = [],
) -> (Bytes) -> Bytes raise {
  let chain = chain_certs_der.copy()
  payload => sign_attached(payload, cert_der, private_key, chain_certs_der=chain)
}

///|
/// Return a synchronous `verify_cms` callback for `f4ah6o/bdf/sign/document`
/// authenticating against explicit trusted P-256, RSA, or Ed25519 certificates.
pub fn cms_verifier(
  trusted_certs_der : Array[Bytes],
) -> (Bytes) -> Bytes raise {
  let trusted = trusted_certs_der.copy()
  der => verify_attached(der, trusted)
}

///|
/// Return a synchronous `verify_cms` callback for `f4ah6o/bdf/sign/document`
/// verifying CA chains up to `trust_anchors_der` across P-256, RSA, and Ed25519.
pub fn cms_ca_verifier(
  trust_anchors_der : Array[Bytes],
  intermediate_certs_der~ : Array[Bytes] = [],
  crls_der~ : Array[Bytes] = [],
  ocsp_responses_der~ : Array[Bytes] = [],
  now_unix_seconds~ : Int64? = None,
  max_chain_depth~ : Int32 = 4,
  require_crl~ : Bool = false,
  require_ocsp~ : Bool = false,
  require_revocation~ : Bool = false,
  max_ocsp_age_seconds~ : Int64? = None,
  required_eku_oids~ : Array[Bytes] = [],
  tsa_trust_anchors_der~ : Array[Bytes] = [],
  tsa_intermediate_certs_der~ : Array[Bytes] = [],
  tsa_crls_der~ : Array[Bytes] = [],
  tsa_ocsp_responses_der~ : Array[Bytes] = [],
  require_timestamp~ : Bool = false,
  tsa_expected_policy_oid~ : Bytes? = None,
) -> (Bytes) -> Bytes raise {
  let anchors = trust_anchors_der.copy()
  let inters = intermediate_certs_der.copy()
  let crls = crls_der.copy()
  let ocsps = ocsp_responses_der.copy()
  let ekus = required_eku_oids.copy()
  let tsa_anchors = tsa_trust_anchors_der.copy()
  let tsa_inters = tsa_intermediate_certs_der.copy()
  let tsa_crls = tsa_crls_der.copy()
  let tsa_ocsps = tsa_ocsp_responses_der.copy()
  der => {
    verify_attached_with_ca(
      der,
      anchors,
      intermediate_certs_der=inters,
      crls_der=crls,
      ocsp_responses_der=ocsps,
      now_unix_seconds~,
      max_chain_depth~,
      require_crl~,
      require_ocsp~,
      require_revocation~,
      max_ocsp_age_seconds~,
      required_eku_oids=ekus,
      tsa_trust_anchors_der=tsa_anchors,
      tsa_intermediate_certs_der=tsa_inters,
      tsa_crls_der=tsa_crls,
      tsa_ocsp_responses_der=tsa_ocsps,
      require_timestamp~,
      tsa_expected_policy_oid~,
    )
  }
}

///|
/// Return a synchronous `sign_cms` callback embedding intermediate chain certs
/// alongside the signer certificate for `f4ah6o/bdf/sign/document`.
pub fn p256_chain_signer(
  cert_der : Bytes,
  chain_certs_der : Array[Bytes],
  private_key : Bytes,
) -> (Bytes) -> Bytes raise {
  let chain = chain_certs_der.copy()
  payload => sign_p256_attached_with_chain(payload, cert_der, chain, private_key)
}

///|
/// Return a synchronous `verify_cms` callback verifying signer CA chains up to
/// `trust_anchors_der` for `f4ah6o/bdf/sign/document`.
pub fn p256_ca_verifier(
  trust_anchors_der : Array[Bytes],
  intermediate_certs_der~ : Array[Bytes] = [],
  crls_der~ : Array[Bytes] = [],
  ocsp_responses_der~ : Array[Bytes] = [],
  now_unix_seconds~ : Int64? = None,
  max_chain_depth~ : Int32 = 4,
  require_crl~ : Bool = false,
  require_ocsp~ : Bool = false,
  require_revocation~ : Bool = false,
  max_ocsp_age_seconds~ : Int64? = None,
  required_eku_oids~ : Array[Bytes] = [],
  tsa_trust_anchors_der~ : Array[Bytes] = [],
  tsa_intermediate_certs_der~ : Array[Bytes] = [],
  tsa_crls_der~ : Array[Bytes] = [],
  tsa_ocsp_responses_der~ : Array[Bytes] = [],
  require_timestamp~ : Bool = false,
  tsa_expected_policy_oid~ : Bytes? = None,
) -> (Bytes) -> Bytes raise {
  let anchors = trust_anchors_der.copy()
  let inters = intermediate_certs_der.copy()
  let crls = crls_der.copy()
  let ocsps = ocsp_responses_der.copy()
  let ekus = required_eku_oids.copy()
  let tsa_anchors = tsa_trust_anchors_der.copy()
  let tsa_inters = tsa_intermediate_certs_der.copy()
  let tsa_crls = tsa_crls_der.copy()
  let tsa_ocsps = tsa_ocsp_responses_der.copy()
  der => {
    verify_p256_attached_with_ca(
      der,
      anchors,
      intermediate_certs_der=inters,
      crls_der=crls,
      ocsp_responses_der=ocsps,
      now_unix_seconds~,
      max_chain_depth~,
      require_crl~,
      require_ocsp~,
      require_revocation~,
      max_ocsp_age_seconds~,
      required_eku_oids=ekus,
      tsa_trust_anchors_der=tsa_anchors,
      tsa_intermediate_certs_der=tsa_inters,
      tsa_crls_der=tsa_crls,
      tsa_ocsp_responses_der=tsa_ocsps,
      require_timestamp~,
      tsa_expected_policy_oid~,
    )
  }
}

///|
/// Return a synchronous `sign_cms` callback compatible with `f4ah6o/bdf/sign/document`.
pub fn p256_signer(
  cert_der : Bytes,
  private_key : Bytes,
) -> (Bytes) -> Bytes raise {
  payload => sign_p256_attached(payload, cert_der, private_key)
}

///|
/// Return a synchronous `verify_cms` callback compatible with `f4ah6o/bdf/sign/document`.
pub fn p256_verifier(
  trusted_certs_der : Array[Bytes],
) -> (Bytes) -> Bytes raise {
  let trusted = trusted_certs_der.copy()
  der => verify_p256_attached(der, trusted)
}
