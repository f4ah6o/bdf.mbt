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
  if oid != oid_ecdsa_sha256[:] {
    raise UnsupportedAlgorithm(
      "only ecdsa-with-SHA256 signatureAlgorithm is supported",
    )
  }
  if parts.length() != 1 {
    raise UnsupportedAlgorithm("unexpected parameters on ecdsa-with-SHA256")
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
const MaxEmbeddedCmsCerts : Int32 = 16

///|
const MaxChainVerificationSignatures : Int32 = 64

///|
priv struct ParsedCmsSignedData {
  payload : Bytes
  embedded_certs_raw : Array[Bytes]
  embedded_crls_raw : Array[Bytes]
  issuer_der : Bytes
  serial_der : Bytes
  signed_input : Bytes
  r : Bytes
  s : Bytes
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

  let embedded_certs_raw : Array[Bytes] = []
  let embedded_crls_raw : Array[Bytes] = []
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
    if collect_embedded_certs {
      if crl_choices.length() > MaxEmbeddedCmsCrls {
        raise InvalidCms("too many embedded CRLs in SignedData")
      }
      for choice in crl_choices {
        if choice.tag == b'\x30' {
          embedded_crls_raw.push(choice.raw.to_owned())
        }
      }
    }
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
  {
    payload,
    embedded_certs_raw,
    embedded_crls_raw,
    issuer_der: sid[0].raw.to_owned(),
    serial_der: sid[1].raw.to_owned(),
    signed_input,
    r,
    s,
  }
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
  if chain_certs_der.length() > 7 {
    raise InvalidCms("too many chain certificates")
  }
  if payload.length() == 0 || payload.length() >= DerMaxBytes {
    raise InvalidCms("CMS payload size out of bounds")
  }
  let cert = parse_p256_certificate(cert_der)
  let public_key = @crypto.p256_public_key(private_key) catch {
    _ => raise InvalidPrivateKey
  }
  if public_key != cert.public_key {
    raise KeyCertificateMismatch
  }
  let all_certs : Array[Bytes] = [cert.der]
  for extra_der in chain_certs_der {
    let extra = parse_p256_certificate(extra_der)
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
  let certs_content = if all_certs.length() == 1 {
    cert.der
  } else {
    der_set_body_sorted(all_certs)
  }
  let signed_data = der_sequence([
    der_integer_uint(1),
    der_set_sorted([sha256_alg]),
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
/// Sign `payload` into an attached RFC 5652 CMS SignedData DER using P-256 / SHA-256.
pub fn sign_p256_attached(
  payload : Bytes,
  cert_der : Bytes,
  private_key : Bytes,
) -> Bytes raise CmsError {
  sign_p256_attached_with_chain(payload, cert_der, [], private_key)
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
  let parsed = parse_cms_signed_data(cms_der, collect_embedded_certs=false)
  let matched = match
    find_trusted_cert(trusted, parsed.issuer_der[:], parsed.serial_der[:]) {
    Some(cert) => cert
    None => raise UntrustedSigner
  }
  if !@crypto.p256_ecdsa_verify(
      matched.public_key,
      parsed.signed_input,
      parsed.r,
      parsed.s,
    ) {
    raise SignatureInvalid
  }
  parsed.payload
}

///|
fn check_cert_time(
  cert : ParsedX509,
  now_unix_seconds : Int64?,
) -> CmsError? {
  match now_unix_seconds {
    None => None
    Some(now) =>
      if now < cert.not_before {
        Some(CertificateNotYetValid)
      } else if now > cert.not_after {
        Some(CertificateExpired)
      } else {
        None
      }
  }
}

///|
fn verify_p256_cert_signature(
  child : ParsedX509,
  issuer : ParsedX509,
) -> CmsError? {
  if child.tbs_sig_alg_raw != child.outer_sig_alg_raw {
    return Some(InvalidChain("certificate signatureAlgorithm mismatch"))
  }
  if child.outer_sig_alg_oid[:] != oid_ecdsa_sha256[:] ||
    child.outer_sig_alg_has_params {
    return Some(
      UnsupportedAlgorithm("certificate must be signed with ecdsa-with-SHA256"),
    )
  }
  if child.signature_value.length() < 2 || child.signature_value[0] != b'\x00' {
    return Some(InvalidCertificate("invalid certificate signature BIT STRING"))
  }
  let sig_der = child.signature_value[1:].to_owned()
  let (r, s) = decode_ecdsa_sig_value(sig_der) catch { err => return Some(err) }
  if !@crypto.p256_ecdsa_verify(issuer.cert.public_key, child.tbs_raw, r, s) {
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
fn verify_chain_to_anchor(
  leaf : ParsedX509,
  anchors : Array[ParsedX509],
  untrusted_pool : Array[ParsedX509],
  crls : Array[ParsedCrl],
  now_unix_seconds : Int64?,
  max_chain_depth : Int32,
  require_crl : Bool,
  required_eku_oids : Array[Bytes],
) -> Unit raise CmsError {
  if leaf.has_unknown_critical_ext {
    raise InvalidChain("unknown critical extension in signer certificate")
  }
  if check_cert_time(leaf, now_unix_seconds) is Some(err) {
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
      if check_cert_time(anchor, now_unix_seconds) is Some(err) {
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
      match verify_p256_cert_signature(current, anchor) {
        Some(err) => {
          record_err(err)
          continue
        }
        None => ()
      }
      match
        check_revocation_for_link(
          current, anchor, crls, now_unix_seconds, require_crl, checks_remaining,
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
      if check_cert_time(inter, now_unix_seconds) is Some(err) {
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
      match verify_p256_cert_signature(current, inter) {
        Some(err) => {
          record_err(err)
          continue
        }
        None => ()
      }
      match
        check_revocation_for_link(
          current, inter, crls, now_unix_seconds, require_crl, checks_remaining,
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
/// Verify an attached RFC 5652 CMS SignedData DER against X.509 trust anchors,
/// validating intermediate CA chains, BasicConstraints/KeyUsage/ExtendedKeyUsage,
/// CRL revocation, critical extensions, and optional UTC validity time.
pub fn verify_p256_attached_with_ca(
  cms_der : Bytes,
  trust_anchors_der : Array[Bytes],
  intermediate_certs_der~ : Array[Bytes] = [],
  crls_der~ : Array[Bytes] = [],
  now_unix_seconds~ : Int64? = None,
  max_chain_depth~ : Int32 = 4,
  require_crl~ : Bool = false,
  required_eku_oids~ : Array[Bytes] = [],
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
  for oid in required_eku_oids {
    if oid.length() == 0 {
      raise InvalidChain("invalid required EKU OID")
    }
  }
  let anchors : Array[ParsedX509] = []
  for cert_der in trust_anchors_der {
    anchors.push(parse_x509_detailed(cert_der))
  }
  let untrusted_pool : Array[ParsedX509] = []
  let pool_ders : Array[Bytes] = []
  for cert_der in intermediate_certs_der {
    let parsed_cert = parse_x509_detailed(cert_der)
    if !pool_ders.contains(parsed_cert.cert.der) {
      pool_ders.push(parsed_cert.cert.der)
      untrusted_pool.push(parsed_cert)
    }
  }
  let crls : Array[ParsedCrl] = []
  let crl_ders : Array[Bytes] = []
  for crl_der in crls_der {
    let parsed_crl = parse_x509_crl(crl_der)
    if !crl_ders.contains(parsed_crl.der) {
      crl_ders.push(parsed_crl.der)
      crls.push(parsed_crl)
    }
  }
  let parsed = parse_cms_signed_data(cms_der, collect_embedded_certs=true)
  for cert_der in parsed.embedded_certs_raw {
    if pool_ders.contains(cert_der) {
      continue
    }
    let parsed_cert = try {
      Some(parse_x509_detailed(cert_der))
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
      Some(parse_x509_crl(crl_der))
    } catch {
      UnsupportedAlgorithm(_) => None
      err => raise err
    }
    if parsed_crl is Some(c) {
      crl_ders.push(c.der)
      crls.push(c)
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
  let mut first_err : CmsError? = None
  for leaf in candidates {
    let chain_err : CmsError? = try {
      verify_chain_to_anchor(
        leaf, anchors, untrusted_pool, crls, now_unix_seconds, max_chain_depth,
        require_crl, required_eku_oids,
      )
      None
    } catch {
      err => Some(err)
    }
    match chain_err {
      Some(err) =>
        if err is CertificateRevoked || first_err is None {
          first_err = Some(err)
        }
      None =>
        if @crypto.p256_ecdsa_verify(
            leaf.cert.public_key,
            parsed.signed_input,
            parsed.r,
            parsed.s,
          ) {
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
  now_unix_seconds~ : Int64? = None,
  max_chain_depth~ : Int32 = 4,
  require_crl~ : Bool = false,
  required_eku_oids~ : Array[Bytes] = [],
) -> (Bytes) -> Bytes raise {
  let anchors = trust_anchors_der.copy()
  let inters = intermediate_certs_der.copy()
  let crls = crls_der.copy()
  let ekus = required_eku_oids.copy()
  der => {
    verify_p256_attached_with_ca(
      der,
      anchors,
      intermediate_certs_der=inters,
      crls_der=crls,
      now_unix_seconds~,
      max_chain_depth~,
      require_crl~,
      required_eku_oids=ekus,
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
