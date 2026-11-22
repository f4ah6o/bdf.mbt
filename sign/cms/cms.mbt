///|
fn check_sha256_alg(elem : DerElement, depth : Int32) -> Unit raise CmsError {
  let parts = der_expect_sequence(elem, depth, "digestAlgorithm") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if parts.length() == 0 || parts.length() > 2 {
    raise InvalidCms("invalid digestAlgorithm length")
  }
  if der_read_oid(parts[0]) != oid_sha256[:] {
    raise UnsupportedAlgorithm("only SHA-256 digestAlgorithm is supported")
  }
  if parts.length() == 2 && (parts[1].tag != b'\x05' || parts[1].value.length() != 0) {
    raise InvalidCms("expected NULL parameters on SHA-256 algorithm")
  }
}

///|
fn check_ecdsa_sig_alg(elem : DerElement, depth : Int32) -> Unit raise CmsError {
  let parts = der_expect_sequence(elem, depth, "signatureAlgorithm") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if parts.length() == 0 || parts.length() > 2 {
    raise InvalidCms("invalid signatureAlgorithm length")
  }
  let oid = der_read_oid(parts[0])
  if oid == oid_ecdsa_sha256[:] {
    if parts.length() != 1 {
      raise UnsupportedAlgorithm("unexpected parameters on ecdsa-with-SHA256")
    }
    return
  }
  if oid == oid_ec_public_key[:] {
    if parts.length() == 2 && der_read_oid(parts[1]) != oid_prime256v1[:] {
      raise UnsupportedAlgorithm("unsupported EC curve in signatureAlgorithm")
    }
    return
  }
  raise UnsupportedAlgorithm("only ECDSA P-256 SHA-256 signatures are supported")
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
fn find_trusted_cert(
  trusted : Array[P256Certificate],
  issuer_der : BytesView,
  serial_der : BytesView,
) -> P256Certificate? {
  for cert in trusted {
    if cert.issuer_der[:] == issuer_der && cert.serial_der[:] == serial_der {
      return Some(cert)
    }
  }
  None
}

///|
/// Sign `payload` into an attached RFC 5652 CMS SignedData DER using P-256 / SHA-256.
pub fn sign_p256_attached(
  payload : Bytes,
  cert_der : Bytes,
  private_key : Bytes,
) -> Bytes raise CmsError {
  if payload.length() == 0 || payload.length() > DerMaxBytes {
    raise InvalidCms("CMS payload size out of bounds")
  }
  let cert = parse_p256_certificate(cert_der)
  let public_key = @crypto.p256_public_key(private_key) catch {
    _ => raise InvalidPrivateKey
  }
  if public_key != cert.public_key {
    raise KeyCertificateMismatch
  }
  let digest = @crypto.sha256_bytes(payload)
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
  let (r, s) = @crypto.p256_ecdsa_sign(private_key, signed_input) catch {
    _ => raise InvalidPrivateKey
  }
  let sig_der = der_sequence([
    der_integer_unsigned_bytes(r),
    der_integer_unsigned_bytes(s),
  ])
  let sha256_alg = der_sequence([der_oid(oid_sha256)])
  let ecdsa_alg = der_sequence([der_oid(oid_ecdsa_sha256)])
  let sid = der_sequence([cert.issuer_der, cert.serial_der])
  let signer_info = der_sequence([
    der_integer_uint(1),
    sid,
    sha256_alg,
    der_tlv(b'\xa0', sorted_attrs_body),
    ecdsa_alg,
    der_octet_string(sig_der),
  ])
  let encap = der_sequence([
    der_oid(oid_data),
    der_tlv(b'\xa0', der_octet_string(payload)),
  ])
  let signed_data = der_sequence([
    der_integer_uint(1),
    der_set_sorted([sha256_alg]),
    encap,
    der_tlv(b'\xa0', cert.der),
    der_set_sorted([signer_info]),
  ])
  der_sequence([der_oid(oid_signed_data), der_tlv(b'\xa0', signed_data)])
}

///|
/// Verify an attached RFC 5652 CMS SignedData DER against an explicit set of trusted
/// NIST P-256 certificates, requiring a single signer and returning the authenticated payload.
pub fn verify_p256_attached(
  cms_der : Bytes,
  trusted_certs_der : Array[Bytes],
) -> Bytes raise CmsError {
  if trusted_certs_der.is_empty() {
    raise UntrustedSigner
  }
  let trusted : Array[P256Certificate] = []
  for cert_der in trusted_certs_der {
    trusted.push(parse_p256_certificate(cert_der))
  }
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
  if sd_version != 1 {
    raise InvalidCms("only CMS SignedData v1 is supported")
  }
  let digest_algs = der_expect_set(sd[1], 4, "digestAlgorithms") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if digest_algs.is_empty() {
    raise InvalidCms("digestAlgorithms cannot be empty")
  }
  let mut has_sha256 = false
  for alg in digest_algs {
    check_sha256_alg(alg, 5)
    has_sha256 = true
  }
  if !has_sha256 {
    raise UnsupportedAlgorithm("missing SHA-256 in digestAlgorithms")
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

  let mut idx = 3
  if idx < sd.length() && sd[idx].tag == b'\xa0' {
    ignore(der_read_children(sd[idx].value, 4))
    idx += 1
  }
  if idx < sd.length() && sd[idx].tag == b'\xa1' {
    ignore(der_read_children(sd[idx].value, 4))
    idx += 1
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
  let matched = match find_trusted_cert(trusted, sid[0].raw, sid[1].raw) {
    Some(cert) => cert
    None => raise UntrustedSigner
  }
  check_sha256_alg(si[2], 6)

  let mut si_idx = 3
  let signed_input = if si_idx < si.length() && si[si_idx].tag == b'\xa0' {
    let payload_digest = @crypto.sha256_bytes(payload)
    let input = verify_signed_attrs(si[si_idx], payload_digest, 6)
    si_idx += 1
    input
  } else {
    payload
  }
  if si_idx + 2 > si.length() {
    raise InvalidCms("missing signatureAlgorithm or signature in SignerInfo")
  }
  check_ecdsa_sig_alg(si[si_idx], 6)
  let sig_bytes = der_read_octet_string(si[si_idx + 1]).to_owned()
  si_idx += 2
  if si_idx < si.length() {
    if si_idx == si.length() - 1 && si[si_idx].tag == b'\xa1' {
      ignore(der_read_children(si[si_idx].value, 6))
    } else {
      raise InvalidCms("unexpected trailing element in SignerInfo")
    }
  }
  let (r, s) = decode_ecdsa_sig_value(sig_bytes)
  if !@crypto.p256_ecdsa_verify(matched.public_key, signed_input, r, s) {
    raise SignatureInvalid
  }
  payload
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
