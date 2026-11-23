///|
const MaxSignatureTimestampTokens : Int32 = 4

///|
const MaxUnsignedCmsAttrs : Int32 = 32

///|
const MaxEssCertIds : Int32 = 16

///|
/// Verified RFC 3161 TimeStampToken metadata authenticated by a trusted TSA.
#derive(Eq, Debug)
pub(all) struct VerifiedTimestamp {
  policy_oid : Bytes
  hash_alg_oid : Bytes
  hashed_message : Bytes
  serial_der : Bytes
  gen_time_unix_seconds : Int64
  gen_time_nanos : Int32
  accuracy_seconds : Int32?
  accuracy_millis : Int32?
  accuracy_micros : Int32?
  ordering : Bool
  nonce : Bytes?
  tsa_cert : X509Certificate
}

///|
priv struct ParsedTstInfo {
  policy_oid : Bytes
  hash_alg_oid : Bytes
  hashed_message : Bytes
  serial_der : Bytes
  gen_time_unix_seconds : Int64
  gen_time_nanos : Int32
  accuracy_seconds : Int32?
  accuracy_millis : Int32?
  accuracy_micros : Int32?
  ordering : Bool
  nonce : Bytes?
  tsa_name : X509GeneralName?
}

///|
priv struct ParsedTimestampRequest {
  hash_alg_oid : Bytes
  hashed_message : Bytes
  policy_oid : Bytes?
  nonce : Bytes?
}

///|
priv struct ParsedEssCertId {
  hash_alg_oid : Bytes
  cert_hash : Bytes
  issuer_dir_names : Array[Bytes]?
  serial_der : Bytes?
}

///|
priv struct ParsedTimestampToken {
  tst : ParsedTstInfo
  embedded_certs_raw : Array[Bytes]
  embedded_crls_raw : Array[Bytes]
  embedded_ocsp_raw : Array[(Bytes, Bool)]
  issuer_der : Bytes
  serial_der : Bytes
  signed_input : Bytes
  sig_alg : CmsSigAlg
  sig_bytes : Bytes
  ess_bindings : Array[ParsedEssCertId]
}

///|
priv struct ParsedTsaPools {
  anchors : Array[ParsedX509]
  untrusted_pool : Array[ParsedX509]
  crls : Array[ParsedCrl]
  ocsps : Array[ParsedOcspResponse]
}

///|
fn tsa_digest_for_oid(
  hash_alg_oid : BytesView,
  data : Bytes,
) -> (Bytes, Bytes)? {
  if hash_alg_oid == oid_sha1[:] {
    Some((oid_sha1, @crypto.sha1_bytes(data)))
  } else if hash_alg_oid == oid_digest_sha256[:] {
    Some((oid_digest_sha256, @crypto.sha256_bytes(data)))
  } else if hash_alg_oid == oid_digest_sha512[:] {
    Some((oid_digest_sha512, @crypto.sha512_bytes(data)))
  } else {
    None
  }
}

///|
fn tsa_digest_len_for_oid(hash_alg_oid : BytesView) -> (Bytes, Int32)? {
  if hash_alg_oid == oid_sha1[:] {
    Some((oid_sha1, 20))
  } else if hash_alg_oid == oid_digest_sha256[:] {
    Some((oid_digest_sha256, 32))
  } else if hash_alg_oid == oid_digest_sha512[:] {
    Some((oid_digest_sha512, 64))
  } else {
    None
  }
}

///|
fn parse_tsa_digest_alg_ident(
  elem : DerElement,
  depth : Int32,
  label : String,
) -> (Bytes, Int32) raise CmsError {
  let parts = der_expect_sequence(elem, depth, label) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if parts.is_empty() || parts.length() > 2 {
    raise InvalidChain("invalid " + label + " length")
  }
  if parts.length() == 2 &&
    (parts[1].tag != b'\x05' || parts[1].value.length() != 0) {
    raise UnsupportedAlgorithm(label + " parameters must be NULL")
  }
  let oid = der_read_oid(parts[0]) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  match tsa_digest_len_for_oid(oid) {
    Some(pair) => pair
    None => raise UnsupportedAlgorithm("unsupported " + label + " hash algorithm")
  }
}

///|
fn normalize_nonce_bytes(nonce : Bytes) -> Bytes raise CmsError {
  if nonce.is_empty() || nonce.length() > 32 {
    raise InvalidCms("TSA nonce must be 1..32 bytes")
  }
  let mut start = 0
  while start < nonce.length() - 1 && nonce[start] == b'\x00' {
    start += 1
  }
  nonce[start:].to_owned()
}

///|
fn parse_tst_general_names(
  elem : DerElement,
  depth : Int32,
  label : String,
) -> Array[Bytes] raise CmsError {
  let items = der_expect_sequence(elem, depth, label) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if items.is_empty() || items.length() > 32 {
    raise InvalidCms("invalid " + label + " count")
  }
  let dir_names : Array[Bytes] = []
  for gn in items {
    match (
      parse_general_name(gn, depth, label) catch {
        err => raise InvalidCms(cms_error_message(err))
      }
    ) {
      DirectoryName(dn) => dir_names.push(dn)
      _ => ()
    }
  }
  dir_names
}

///|
fn parse_tst_accuracy(
  elem : DerElement,
  depth : Int32,
) -> (Int32?, Int32?, Int32?) raise CmsError {
  let parts = der_expect_sequence(elem, depth, "Accuracy") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if parts.is_empty() || parts.length() > 3 {
    raise InvalidChain("invalid TSTInfo Accuracy element count")
  }
  let mut idx = 0
  let mut seconds : Int32? = None
  let mut millis : Int32? = None
  let mut micros : Int32? = None
  if idx < parts.length() && parts[idx].tag == b'\x02' {
    let s = der_read_small_int(parts[idx]) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    seconds = Some(s)
    idx += 1
  }
  if idx < parts.length() && parts[idx].tag == b'\x80' {
    let ms = der_mag_to_small_int(
      der_read_nonneg_mag(parts[idx], b'\x80', "Accuracy millis"),
      "Accuracy millis",
    ) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if ms < 1 || ms > 999 {
      raise InvalidChain("TSTInfo Accuracy millis must be 1..999")
    }
    millis = Some(ms)
    idx += 1
  }
  if idx < parts.length() && parts[idx].tag == b'\x81' {
    let us = der_mag_to_small_int(
      der_read_nonneg_mag(parts[idx], b'\x81', "Accuracy micros"),
      "Accuracy micros",
    ) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if us < 1 || us > 999 {
      raise InvalidChain("TSTInfo Accuracy micros must be 1..999")
    }
    micros = Some(us)
    idx += 1
  }
  if idx != parts.length() {
    raise InvalidChain("unexpected or out-of-order element in TSTInfo Accuracy")
  }
  (seconds, millis, micros)
}

///|
fn parse_tst_extensions(
  ext_elem : DerElement,
  depth : Int32,
  label~ : String = "TSTInfo",
) -> Unit raise CmsError {
  let exts = der_read_children(ext_elem.value, depth) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if exts.is_empty() || exts.length() > 64 {
    raise InvalidChain("invalid " + label + " extensions count")
  }
  let seen_oids : Array[Bytes] = []
  for ext in exts {
    let fields = der_expect_sequence(ext, depth + 1, label + " Extension") catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if fields.length() < 2 || fields.length() > 3 {
      raise InvalidChain("invalid " + label + " Extension length")
    }
    let extn_id = der_read_oid(fields[0]).to_owned() catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if seen_oids.contains(extn_id) {
      raise InvalidChain("duplicate " + label + " extension OID")
    }
    seen_oids.push(extn_id)
    let (critical, val_elem) = if fields.length() == 3 {
      let c = der_read_boolean(fields[1]) catch {
        err => raise InvalidChain(cms_error_message(err))
      }
      if !c {
        raise InvalidChain(
          "non-minimal " + label + " Extension.critical DEFAULT FALSE",
        )
      }
      (true, fields[2])
    } else {
      (false, fields[1])
    }
    ignore(
      der_read_octet_string(val_elem) catch {
        err => raise InvalidChain(cms_error_message(err))
      },
    )
    if critical {
      raise InvalidChain("unsupported critical " + label + " extension")
    }
  }
}

///|
fn parse_tst_info(tst_der : Bytes) -> ParsedTstInfo raise CmsError {
  let root = der_parse_exact(tst_der) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  let top = der_expect_sequence(root, 1, "TSTInfo") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if top.length() < 5 {
    raise InvalidChain("incomplete TSTInfo")
  }
  let version = der_read_small_int(top[0]) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if version != 1 {
    raise InvalidChain("unsupported TSTInfo version")
  }
  let policy_oid = (der_read_oid(top[1]) catch {
    err => raise InvalidChain(cms_error_message(err))
  }).to_owned()
  let mi = der_expect_sequence(top[2], 2, "MessageImprint") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if mi.length() != 2 {
    raise InvalidChain("MessageImprint must have 2 elements")
  }
  let (hash_alg_oid, expected_digest_len) = parse_tsa_digest_alg_ident(
    mi[0],
    3,
    "MessageImprint hashAlgorithm",
  )
  let hashed_message = (der_read_octet_string(mi[1]) catch {
    err => raise InvalidChain(cms_error_message(err))
  }).to_owned()
  if hashed_message.length() != expected_digest_len {
    raise InvalidChain("TSTInfo hashedMessage length mismatch")
  }
  ignore(
    der_read_nonneg_integer(top[3]) catch {
      err => raise InvalidChain(cms_error_message(err))
    },
  )
  let serial_der = top[3].raw.to_owned()
  let (gen_time_unix_seconds, gen_time_nanos) = der_read_tst_generalized_time_utc(
    top[4],
  )

  let mut idx = 5
  let mut accuracy_seconds : Int32? = None
  let mut accuracy_millis : Int32? = None
  let mut accuracy_micros : Int32? = None
  let mut ordering = false
  let mut nonce : Bytes? = None
  let mut tsa_name : X509GeneralName? = None

  if idx < top.length() && top[idx].tag == b'\x30' {
    let (s, ms, us) = parse_tst_accuracy(top[idx], 2)
    accuracy_seconds = s
    accuracy_millis = ms
    accuracy_micros = us
    idx += 1
  }
  if idx < top.length() && top[idx].tag == b'\x01' {
    let ord = der_read_boolean(top[idx]) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if !ord {
      raise InvalidChain("non-minimal TSTInfo.ordering DEFAULT FALSE")
    }
    ordering = true
    idx += 1
  }
  if idx < top.length() && top[idx].tag == b'\x02' {
    let raw_nonce = (der_read_nonneg_integer(top[idx]) catch {
      err => raise InvalidChain(cms_error_message(err))
    }).to_owned()
    if raw_nonce.length() > 32 {
      raise InvalidChain("TSTInfo nonce exceeds 32 bytes")
    }
    nonce = Some(raw_nonce)
    idx += 1
  }
  if idx < top.length() && top[idx].tag == b'\xa0' {
    let wrap = der_read_children(top[idx].value, 2) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if wrap.length() != 1 {
      raise InvalidChain("invalid TSTInfo tsa GeneralName wrapper")
    }
    let parsed_gn = parse_general_name(wrap[0], 3, "TSTInfo tsa") catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    tsa_name = Some(parsed_gn)
    idx += 1
  }
  if idx < top.length() && top[idx].tag == b'\xa1' {
    parse_tst_extensions(top[idx], 2)
    idx += 1
  }
  if idx != top.length() {
    raise InvalidChain("unexpected or out-of-order element in TSTInfo")
  }
  {
    policy_oid,
    hash_alg_oid,
    hashed_message,
    serial_der,
    gen_time_unix_seconds,
    gen_time_nanos,
    accuracy_seconds,
    accuracy_millis,
    accuracy_micros,
    ordering,
    nonce,
    tsa_name,
  }
}

///|
fn parse_timestamp_request(req_der : Bytes) -> ParsedTimestampRequest raise CmsError {
  let root = der_parse_exact(req_der) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  let top = der_expect_sequence(root, 1, "TimeStampReq") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if top.length() < 2 {
    raise InvalidCms("incomplete TimeStampReq")
  }
  let version = der_read_small_int(top[0]) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if version != 1 {
    raise InvalidCms("unsupported TimeStampReq version")
  }
  let mi = der_expect_sequence(top[1], 2, "TimeStampReq MessageImprint") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if mi.length() != 2 {
    raise InvalidCms("TimeStampReq MessageImprint must have 2 elements")
  }
  let (hash_alg_oid, expected_digest_len) = parse_tsa_digest_alg_ident(
    mi[0],
    3,
    "TimeStampReq hashAlgorithm",
  )
  let hashed_message = (der_read_octet_string(mi[1]) catch {
    err => raise InvalidCms(cms_error_message(err))
  }).to_owned()
  if hashed_message.length() != expected_digest_len {
    raise InvalidCms("TimeStampReq hashedMessage length mismatch")
  }
  let mut idx = 2
  let mut policy_oid : Bytes? = None
  let mut nonce : Bytes? = None
  if idx < top.length() && top[idx].tag == b'\x06' {
    policy_oid = Some(
      (der_read_oid(top[idx]) catch {
        err => raise InvalidCms(cms_error_message(err))
      }).to_owned(),
    )
    idx += 1
  }
  if idx < top.length() && top[idx].tag == b'\x02' {
    let raw_nonce = (der_read_nonneg_integer(top[idx]) catch {
      err => raise InvalidCms(cms_error_message(err))
    }).to_owned()
    nonce = Some(normalize_nonce_bytes(raw_nonce))
    idx += 1
  }
  if idx < top.length() && top[idx].tag == b'\x01' {
    let cert_req = der_read_boolean(top[idx]) catch {
      err => raise InvalidCms(cms_error_message(err))
    }
    if !cert_req {
      raise InvalidCms("non-minimal TimeStampReq.certReq DEFAULT FALSE")
    }
    idx += 1
  }
  if idx < top.length() && top[idx].tag == b'\xa0' {
    parse_tst_extensions(top[idx], 2, label="TimeStampReq")
    idx += 1
  }
  if idx != top.length() {
    raise InvalidCms("unexpected or out-of-order element in TimeStampReq")
  }
  { hash_alg_oid, hashed_message, policy_oid, nonce }
}

///|
fn parse_ess_cert_id(
  elem : DerElement,
  depth : Int32,
  is_v2 : Bool,
) -> ParsedEssCertId raise CmsError {
  let parts = der_expect_sequence(
    elem,
    depth,
    if is_v2 {
      "ESSCertIDv2"
    } else {
      "ESSCertID"
    },
  ) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  let mut idx = 0
  let (hash_alg_oid, expected_len) = if is_v2 {
    if parts.is_empty() || parts.length() > 3 {
      raise InvalidCms("invalid ESSCertIDv2 element count")
    }
    if parts[0].tag == b'\x30' {
      idx = 1
      parse_tsa_digest_alg_ident(parts[0], depth + 1, "ESSCertIDv2 hashAlgorithm")
    } else {
      (oid_digest_sha256, 32)
    }
  } else {
    if parts.is_empty() || parts.length() > 2 {
      raise InvalidCms("invalid ESSCertID element count")
    }
    (oid_sha1, 20)
  }
  if idx >= parts.length() {
    raise InvalidCms("missing certHash in ESSCertID")
  }
  let cert_hash = (der_read_octet_string(parts[idx]) catch {
    err => raise InvalidCms(cms_error_message(err))
  }).to_owned()
  if cert_hash.length() != expected_len {
    raise InvalidCms("ESSCertID certHash length mismatch")
  }
  idx += 1
  let mut issuer_dir_names : Array[Bytes]? = None
  let mut serial_der : Bytes? = None
  if idx < parts.length() {
    let is_parts = der_expect_sequence(parts[idx], depth + 1, "IssuerSerial") catch {
      err => raise InvalidCms(cms_error_message(err))
    }
    if is_parts.length() != 2 {
      raise InvalidCms("ESSCertID IssuerSerial must have 2 elements")
    }
    issuer_dir_names = Some(
      parse_tst_general_names(
        is_parts[0],
        depth + 2,
        "ESSCertID IssuerSerial.issuer",
      ),
    )
    ignore(
      der_read_nonneg_integer(is_parts[1]) catch {
        err => raise InvalidCms(cms_error_message(err))
      },
    )
    serial_der = Some(is_parts[1].raw.to_owned())
    idx += 1
  }
  if idx != parts.length() {
    raise InvalidCms("unexpected trailing element in ESSCertID")
  }
  { hash_alg_oid, cert_hash, issuer_dir_names, serial_der }
}

///|
fn parse_signing_cert_attr(
  attr_val : DerElement,
  depth : Int32,
  is_v2 : Bool,
) -> ParsedEssCertId raise CmsError {
  let outer = der_expect_sequence(
    attr_val,
    depth,
    if is_v2 {
      "SigningCertificateV2"
    } else {
      "SigningCertificate"
    },
  ) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if outer.is_empty() || outer.length() > 2 {
    raise InvalidCms("invalid SigningCertificate attribute length")
  }
  let certs = der_expect_sequence(outer[0], depth + 1, "SigningCertificate.certs") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if certs.is_empty() || certs.length() > MaxEssCertIds {
    raise InvalidCms("invalid SigningCertificate.certs count")
  }
  let mut first_binding : ParsedEssCertId? = None
  for cert_elem in certs {
    let parsed = parse_ess_cert_id(cert_elem, depth + 2, is_v2)
    if first_binding is None {
      first_binding = Some(parsed)
    }
  }
  if outer.length() == 2 {
    ignore(
      der_expect_sequence(outer[1], depth + 1, "SigningCertificate.policies") catch {
        err => raise InvalidCms(cms_error_message(err))
      },
    )
  }
  guard first_binding is Some(b) else {
    raise InvalidCms("SigningCertificate.certs cannot be empty")
  }
  b
}

///|
fn verify_tsa_signed_attrs(
  attrs_elem : DerElement,
  expected_digest : Bytes,
  depth : Int32,
) -> (Bytes, Array[ParsedEssCertId]) raise CmsError {
  let attrs = der_read_children(attrs_elem.value, depth) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if attrs.is_empty() {
    raise InvalidCms("TSA signedAttrs cannot be empty")
  }
  let seen_oids : Array[Bytes] = []
  let ess_bindings : Array[ParsedEssCertId] = []
  let mut content_types = 0
  let mut message_digests = 0
  for attr in attrs {
    let pair = der_expect_sequence(attr, depth + 1, "Attribute") catch {
      err => raise InvalidCms(cms_error_message(err))
    }
    if pair.length() != 2 {
      raise InvalidCms("Attribute must contain type and values")
    }
    let attr_oid = (der_read_oid(pair[0]) catch {
      err => raise InvalidCms(cms_error_message(err))
    }).to_owned()
    if seen_oids.contains(attr_oid) {
      raise InvalidCms("duplicate Attribute OID in TSA signedAttrs")
    }
    seen_oids.push(attr_oid)
    let values = der_expect_set(pair[1], depth + 2, "Attribute values") catch {
      err => raise InvalidCms(cms_error_message(err))
    }
    if values.is_empty() {
      raise InvalidCms("Attribute values SET cannot be empty")
    }
    if attr_oid[:] == oid_content_type[:] {
      if values.length() != 1 {
        raise InvalidCms("contentType attribute must have one value")
      }
      if der_read_oid(values[0]) != oid_ct_tst_info[:] {
        raise InvalidCms("TSA signedAttrs contentType must be id-ct-TSTInfo")
      }
      content_types += 1
    } else if attr_oid[:] == oid_message_digest[:] {
      if values.length() != 1 {
        raise InvalidCms("messageDigest attribute must have one value")
      }
      let digest = der_read_octet_string(values[0]) catch {
        err => raise InvalidCms(cms_error_message(err))
      }
      if digest != expected_digest[:] {
        raise SignatureInvalid
      }
      message_digests += 1
    } else if attr_oid[:] == oid_aa_signing_certificate[:] {
      if values.length() != 1 {
        raise InvalidCms("signingCertificate attribute must have one value")
      }
      ess_bindings.push(parse_signing_cert_attr(values[0], depth + 3, false))
    } else if attr_oid[:] == oid_aa_signing_certificate_v2[:] {
      if values.length() != 1 {
        raise InvalidCms("signingCertificateV2 attribute must have one value")
      }
      ess_bindings.push(parse_signing_cert_attr(values[0], depth + 3, true))
    }
  }
  if content_types != 1 || message_digests != 1 {
    raise InvalidCms(
      "TSA signedAttrs must contain exactly one contentType and messageDigest",
    )
  }
  if ess_bindings.is_empty() {
    raise InvalidCms(
      "TSA signedAttrs missing SigningCertificate or SigningCertificateV2",
    )
  }
  (der_tlv(b'\x31', attrs_elem.value.to_owned()), ess_bindings)
}

///|
fn parse_timestamp_token_signed_data(
  token_der : Bytes,
) -> ParsedTimestampToken raise CmsError {
  let root = der_parse_exact(token_der)
  let content_info = der_expect_sequence(root, 1, "TimeStampToken ContentInfo") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if content_info.length() != 2 ||
    der_read_oid(content_info[0]) != oid_signed_data[:] ||
    content_info[1].tag != b'\xa0' {
    raise InvalidCms("expected CMS SignedData ContentInfo in TimeStampToken")
  }
  let sd_elems = der_read_children(content_info[1].value, 2) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if sd_elems.length() != 1 {
    raise InvalidCms("invalid TimeStampToken SignedData wrapper")
  }
  let sd = der_expect_sequence(sd_elems[0], 3, "TimeStampToken SignedData") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if sd.length() < 4 {
    raise InvalidCms("incomplete TimeStampToken SignedData")
  }
  let sd_version = der_read_small_int(sd[0]) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if sd_version != 3 && sd_version != 5 {
    raise InvalidCms("unsupported TimeStampToken SignedData version")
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
    der_read_oid(encap[0]) != oid_ct_tst_info[:] ||
    encap[1].tag != b'\xa0' {
    raise InvalidCms("expected id-ct-TSTInfo encapContentInfo in TimeStampToken")
  }
  let econtent_items = der_read_children(encap[1].value, 5) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if econtent_items.length() != 1 {
    raise InvalidCms("invalid TSTInfo encapContentInfo eContent")
  }
  let tst_raw = (der_read_octet_string(econtent_items[0]) catch {
    err => raise InvalidCms(cms_error_message(err))
  }).to_owned()
  if tst_raw.is_empty() {
    raise InvalidCms("TimeStampToken TSTInfo eContent cannot be empty")
  }
  let tst = parse_tst_info(tst_raw)

  let embedded_certs_raw : Array[Bytes] = []
  let embedded_crls_raw : Array[Bytes] = []
  let embedded_ocsp_raw : Array[(Bytes, Bool)] = []
  let mut has_other_rev_info = false
  let mut idx = 3
  if idx < sd.length() && sd[idx].tag == b'\xa0' {
    let cert_choices = der_read_children(sd[idx].value, 4) catch {
      err => raise InvalidCms(cms_error_message(err))
    }
    if cert_choices.length() > MaxEmbeddedCmsCerts {
      raise InvalidCms("too many embedded certificates in TimeStampToken")
    }
    for choice in cert_choices {
      if choice.tag == b'\x30' {
        embedded_certs_raw.push(choice.raw.to_owned())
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
        if embedded_crls_raw.length() >= MaxEmbeddedCmsCrls {
          raise InvalidCms("too many embedded CRLs in TimeStampToken")
        }
        embedded_crls_raw.push(choice.raw.to_owned())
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
        if ori_oid == oid_ri_ocsp_response[:] {
          if embedded_ocsp_raw.length() >= MaxEmbeddedCmsOcspResponses {
            raise InvalidCms("too many embedded OCSP responses in TimeStampToken")
          }
          embedded_ocsp_raw.push((ori_parts[1].raw.to_owned(), true))
        } else if ori_oid == oid_ocsp_basic[:] {
          if embedded_ocsp_raw.length() >= MaxEmbeddedCmsOcspResponses {
            raise InvalidCms("too many embedded OCSP responses in TimeStampToken")
          }
          embedded_ocsp_raw.push((ori_parts[1].raw.to_owned(), false))
        }
      } else {
        raise InvalidCms("unsupported RevocationInfoChoice in TimeStampToken")
      }
    }
    idx += 1
  }
  if has_other_rev_info && sd_version != 5 {
    raise InvalidCms(
      "TimeStampToken with OtherRevocationInfoFormat requires SignedData v5",
    )
  }
  if !has_other_rev_info && sd_version != 3 {
    raise InvalidCms("TimeStampToken SignedData must be version 3 for id-ct-TSTInfo")
  }
  if idx != sd.length() - 1 {
    raise InvalidCms("unexpected elements in TimeStampToken SignedData")
  }
  let signer_infos = der_expect_set(sd[idx], 4, "signerInfos") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if signer_infos.length() != 1 {
    raise InvalidCms("TimeStampToken must contain exactly one SignerInfo")
  }
  let si = der_expect_sequence(signer_infos[0], 5, "SignerInfo") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if si.length() < 6 {
    raise InvalidCms("incomplete TimeStampToken SignerInfo")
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
      "TimeStampToken SignerInfo digestAlgorithm missing from SignedData",
    )
  }
  if si[3].tag != b'\xa0' {
    raise InvalidCms("TimeStampToken SignerInfo requires signedAttrs")
  }
  let tst_digest = match si_digest_alg {
    Sha256 => @crypto.sha256_bytes(tst_raw)
    Sha512 => @crypto.sha512_bytes(tst_raw)
  }
  let (signed_input, ess_bindings) = verify_tsa_signed_attrs(
    si[3],
    tst_digest,
    6,
  )
  let sig_alg = parse_signer_sig_alg(si[4], 6, si_digest_alg)
  let sig_bytes = (der_read_octet_string(si[5]) catch {
    err => raise InvalidCms(cms_error_message(err))
  }).to_owned()
  if si.length() > 6 {
    if si.length() == 7 && si[6].tag == b'\xa1' {
      let uattrs = der_read_children(si[6].value, 6) catch {
        err => raise InvalidCms(cms_error_message(err))
      }
      if uattrs.is_empty() || uattrs.length() > MaxUnsignedCmsAttrs {
        raise InvalidCms("invalid TimeStampToken unsignedAttrs")
      }
      for uattr in uattrs {
        let pair = der_expect_sequence(uattr, 7, "UnsignedAttribute") catch {
          err => raise InvalidCms(cms_error_message(err))
        }
        if pair.length() != 2 {
          raise InvalidCms("UnsignedAttribute must contain type and values")
        }
        ignore(der_read_oid(pair[0]))
        let vals = der_expect_set(pair[1], 8, "UnsignedAttribute values") catch {
          err => raise InvalidCms(cms_error_message(err))
        }
        if vals.is_empty() {
          raise InvalidCms("UnsignedAttribute values SET cannot be empty")
        }
      }
    } else {
      raise InvalidCms("unexpected trailing element in TimeStampToken SignerInfo")
    }
  }
  if sig_alg is EcdsaSha256 {
    ignore(decode_ecdsa_sig_value(sig_bytes))
  } else if sig_alg is Ed25519 && sig_bytes.length() != 64 {
    raise SignatureInvalid
  }
  {
    tst,
    embedded_certs_raw,
    embedded_crls_raw,
    embedded_ocsp_raw,
    issuer_der: sid[0].raw.to_owned(),
    serial_der: sid[1].raw.to_owned(),
    signed_input,
    sig_alg,
    sig_bytes,
    ess_bindings,
  }
}

///|
fn check_ess_bindings_match_cert(
  bindings : Array[ParsedEssCertId],
  cert : ParsedX509,
) -> CmsError? {
  for b in bindings {
    guard tsa_digest_for_oid(b.hash_alg_oid[:], cert.cert.der) is Some(
      (_, actual_hash),
    ) else {
      return Some(UnsupportedAlgorithm("unsupported ESSCertID hash algorithm"))
    }
    if actual_hash != b.cert_hash {
      return Some(
        InvalidChain("TSA SigningCertificate certHash does not match TSA cert"),
      )
    }
    if b.serial_der is Some(serial) && serial != cert.cert.serial_der {
      return Some(
        InvalidChain(
          "TSA SigningCertificate issuerSerial serial does not match TSA cert",
        ),
      )
    }
    if b.issuer_dir_names is Some(dir_names) &&
      !dir_names.contains(cert.cert.issuer_der) {
      return Some(
        InvalidChain(
          "TSA SigningCertificate issuerSerial issuer does not match TSA cert",
        ),
      )
    }
  }
  None
}

///|
fn check_timestamp_within_cert(
  ts : VerifiedTimestamp,
  cert : ParsedX509,
) -> CmsError? {
  if ts.gen_time_unix_seconds < cert.not_before ||
    ts.gen_time_unix_seconds > cert.not_after ||
    (ts.gen_time_unix_seconds == cert.not_after && ts.gen_time_nanos > 0) {
    Some(
      InvalidChain("timestamp genTime falls outside signer certificate validity"),
    )
  } else {
    None
  }
}

///|
fn ascii_lower_byte(b : Byte) -> Byte {
  if b >= b'A' && b <= b'Z' {
    (b.to_int() + 32).to_byte()
  } else {
    b
  }
}

///|
fn bytes_eq_ascii_ignore_case(a : BytesView, b : BytesView) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if ascii_lower_byte(a[i]) != ascii_lower_byte(b[i]) {
      return false
    }
  }
  true
}

///|
fn rfc822_names_match(a : BytesView, b : BytesView) -> Bool {
  let mut a_at = -1
  for i in 0..<a.length() {
    if a[i] == b'@' {
      a_at = i
    }
  }
  let mut b_at = -1
  for i in 0..<b.length() {
    if b[i] == b'@' {
      b_at = i
    }
  }
  if a_at <= 0 ||
    b_at <= 0 ||
    a_at != b_at ||
    a_at == a.length() - 1 ||
    b_at == b.length() - 1 {
    return a == b
  }
  a[:a_at] == b[:b_at] &&
  bytes_eq_ascii_ignore_case(a[a_at + 1:], b[b_at + 1:])
}

///|
fn tsa_name_matches_cert(
  tsa_name : X509GeneralName,
  tsa_leaf : ParsedX509,
) -> CmsError? {
  match tsa_name {
    DirectoryName(dn) => {
      if dn == tsa_leaf.cert.subject_der {
        return None
      }
      for entry in tsa_leaf.san_entries {
        if entry is DirectoryName(san_dn) && dn == san_dn {
          return None
        }
      }
      Some(
        InvalidChain(
          "TSTInfo tsa directoryName does not match TSA certificate subject or SAN",
        ),
      )
    }
    DnsName(dns) => {
      for entry in tsa_leaf.san_entries {
        if entry is DnsName(san_dns) &&
          bytes_eq_ascii_ignore_case(dns[:], san_dns[:]) {
          return None
        }
      }
      Some(InvalidChain("TSTInfo tsa dNSName does not match TSA certificate SAN"))
    }
    Rfc822Name(mail) => {
      for entry in tsa_leaf.san_entries {
        if entry is Rfc822Name(san_mail) && rfc822_names_match(mail[:], san_mail[:]) {
          return None
        }
      }
      Some(
        InvalidChain("TSTInfo tsa rfc822Name does not match TSA certificate SAN"),
      )
    }
    Uri(uri) => {
      for entry in tsa_leaf.san_entries {
        if entry is Uri(san_uri) && uri == san_uri {
          return None
        }
      }
      Some(InvalidChain("TSTInfo tsa URI does not match TSA certificate SAN"))
    }
    IpAddress(ip) => {
      for entry in tsa_leaf.san_entries {
        if entry is IpAddress(san_ip) && ip == san_ip {
          return None
        }
      }
      Some(
        InvalidChain("TSTInfo tsa iPAddress does not match TSA certificate SAN"),
      )
    }
    Other => Some(InvalidChain("unsupported TSTInfo tsa GeneralName type"))
  }
}

///|
fn verify_tsa_cert_profile(
  tsa_leaf : ParsedX509,
  tst : ParsedTstInfo,
  now_unix_seconds : Int64?,
) -> CmsError? {
  if tsa_leaf.is_ca {
    return Some(InvalidChain("TSA signer certificate cannot be a CA"))
  }
  if !tsa_leaf.has_ext_key_usage || !tsa_leaf.ext_key_usage_critical {
    return Some(
      InvalidChain("TSA certificate must carry critical ExtendedKeyUsage"),
    )
  }
  if tsa_leaf.ext_key_usage.length() != 1 ||
    tsa_leaf.ext_key_usage[0] != oid_eku_time_stamping {
    return Some(
      InvalidChain(
        "TSA certificate ExtendedKeyUsage must contain only id-kp-timeStamping",
      ),
    )
  }
  if tsa_leaf.has_key_usage &&
    (
      tsa_leaf.key_usage &
      (KeyUsageDigitalSignature | KeyUsageContentCommitment)
    ) ==
    0 {
    return Some(InvalidChain("TSA certificate keyUsage forbids signing"))
  }
  if tst.gen_time_unix_seconds < tsa_leaf.not_before ||
    tst.gen_time_unix_seconds > tsa_leaf.not_after ||
    (tst.gen_time_unix_seconds == tsa_leaf.not_after && tst.gen_time_nanos > 0) {
    return Some(
      InvalidChain("timestamp genTime falls outside TSA certificate validity"),
    )
  }
  if now_unix_seconds is Some(now) &&
    (
      tst.gen_time_unix_seconds > now ||
      (tst.gen_time_unix_seconds == now && tst.gen_time_nanos > 0)
    ) {
    return Some(InvalidChain("timestamp genTime is in the future"))
  }
  if tst.tsa_name is Some(tsa_name) &&
    tsa_name_matches_cert(tsa_name, tsa_leaf) is Some(err) {
    return Some(err)
  }
  None
}

///|
fn parse_tsa_pools(
  tsa_trust_anchors_der : Array[Bytes],
  tsa_intermediate_certs_der : Array[Bytes],
  tsa_crls_der : Array[Bytes],
  tsa_ocsp_responses_der : Array[Bytes],
  allow_only_p256 : Bool,
) -> ParsedTsaPools raise CmsError {
  let anchors : Array[ParsedX509] = []
  for cert_der in tsa_trust_anchors_der {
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
  for cert_der in tsa_intermediate_certs_der {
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
  for crl_der in tsa_crls_der {
    let parsed_crl = parse_x509_crl(crl_der, allow_only_p256~)
    if !crl_ders.contains(parsed_crl.der) {
      crl_ders.push(parsed_crl.der)
      crls.push(parsed_crl)
    }
  }
  let ocsps : Array[ParsedOcspResponse] = []
  let ocsp_ders : Array[Bytes] = []
  for ocsp_der in tsa_ocsp_responses_der {
    let parsed_ocsp = parse_ocsp_response(ocsp_der, allow_only_p256~)
    if !ocsp_ders.contains(parsed_ocsp.der) {
      ocsp_ders.push(parsed_ocsp.der)
      ocsps.push(parsed_ocsp)
    }
  }
  { anchors, untrusted_pool, crls, ocsps }
}

///|
fn validate_timestamp_verifier_inputs(
  tsa_trust_anchors_der : Array[Bytes],
  tsa_intermediate_certs_der : Array[Bytes],
  tsa_crls_der : Array[Bytes],
  tsa_ocsp_responses_der : Array[Bytes],
  now_unix_seconds : Int64?,
  max_chain_depth : Int32,
  require_crl : Bool,
  require_ocsp : Bool,
  require_revocation : Bool,
  max_ocsp_age_seconds : Int64?,
  expected_policy_oid : Bytes?,
  expected_hash_alg_oid : Bytes?,
  allow_sha1_imprint : Bool,
  allow_only_p256 : Bool,
) -> ParsedTsaPools raise CmsError {
  if tsa_trust_anchors_der.is_empty() {
    raise UntrustedSigner
  }
  if max_chain_depth < 1 || max_chain_depth > 8 {
    raise InvalidChain("invalid max_chain_depth")
  }
  if tsa_crls_der.length() > MaxCallerCrls {
    raise InvalidChain("too many CRLs")
  }
  if tsa_ocsp_responses_der.length() > MaxCallerOcspResponses {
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
  if expected_policy_oid is Some(oid) && oid.is_empty() {
    raise InvalidChain("invalid expected TSA policy OID")
  }
  if expected_hash_alg_oid is Some(oid) {
    if oid.is_empty() {
      raise InvalidChain("invalid expected hash algorithm OID")
    }
    guard tsa_digest_len_for_oid(oid[:]) is Some(_) else {
      raise UnsupportedAlgorithm("unsupported expected hash algorithm OID")
    }
    if oid[:] == oid_sha1[:] && !allow_sha1_imprint {
      raise UnsupportedAlgorithm("SHA-1 messageImprint is disabled by default")
    }
  }
  parse_tsa_pools(
    tsa_trust_anchors_der, tsa_intermediate_certs_der, tsa_crls_der, tsa_ocsp_responses_der,
    allow_only_p256,
  )
}

///|
fn verify_timestamp_token_inner(
  timestamp_token_der : Bytes,
  data : Bytes,
  tsa_trust_anchors_der : Array[Bytes],
  tsa_intermediate_certs_der : Array[Bytes],
  tsa_crls_der : Array[Bytes],
  tsa_ocsp_responses_der : Array[Bytes],
  now_unix_seconds : Int64?,
  max_chain_depth : Int32,
  require_crl : Bool,
  require_ocsp : Bool,
  require_revocation : Bool,
  max_ocsp_age_seconds : Int64?,
  expected_policy_oid : Bytes?,
  expected_nonce : Bytes?,
  expected_hash_alg_oid : Bytes?,
  request_der : Bytes?,
  allow_sha1_imprint : Bool,
  allow_only_p256 : Bool,
) -> VerifiedTimestamp raise CmsError {
  let pools = validate_timestamp_verifier_inputs(
    tsa_trust_anchors_der, tsa_intermediate_certs_der, tsa_crls_der, tsa_ocsp_responses_der,
    now_unix_seconds, max_chain_depth, require_crl, require_ocsp, require_revocation,
    max_ocsp_age_seconds, expected_policy_oid, expected_hash_alg_oid, allow_sha1_imprint,
    allow_only_p256,
  )
  let normalized_expected_nonce = match expected_nonce {
    Some(n) => Some(normalize_nonce_bytes(n))
    None => None
  }
  let mut eff_hash_alg_oid = expected_hash_alg_oid
  let mut eff_policy_oid = expected_policy_oid
  let mut eff_nonce = normalized_expected_nonce
  if request_der is Some(req_der) {
    let req = parse_timestamp_request(req_der)
    if expected_hash_alg_oid is Some(exp_alg) && exp_alg != req.hash_alg_oid {
      raise InvalidChain("expected_hash_alg_oid conflicts with TimeStampReq")
    }
    if expected_policy_oid is Some(exp_pol) &&
      req.policy_oid is Some(req_pol) &&
      exp_pol != req_pol {
      raise InvalidChain("expected_policy_oid conflicts with TimeStampReq")
    }
    if normalized_expected_nonce is Some(exp_n) &&
      req.nonce is Some(req_n) &&
      exp_n != req_n {
      raise InvalidChain("expected_nonce conflicts with TimeStampReq")
    }
    if req.hash_alg_oid[:] == oid_sha1[:] && !allow_sha1_imprint {
      raise UnsupportedAlgorithm("SHA-1 messageImprint is disabled by default")
    }
    guard tsa_digest_for_oid(req.hash_alg_oid[:], data) is Some(
      (_, req_data_hash),
    ) else {
      raise UnsupportedAlgorithm("unsupported TimeStampReq hashAlgorithm")
    }
    if req_data_hash != req.hashed_message {
      raise SignatureInvalid
    }
    eff_hash_alg_oid = Some(req.hash_alg_oid)
    if eff_policy_oid is None {
      eff_policy_oid = req.policy_oid
    }
    if eff_nonce is None {
      eff_nonce = req.nonce
    }
  }
  let parsed = parse_timestamp_token_signed_data(timestamp_token_der)
  if allow_only_p256 && !(parsed.sig_alg is EcdsaSha256) {
    raise UnsupportedAlgorithm(
      "only ecdsa-with-SHA256 signatureAlgorithm is supported",
    )
  }
  if eff_hash_alg_oid is Some(exp_alg) &&
    parsed.tst.hash_alg_oid != exp_alg {
    raise InvalidChain("TSTInfo hashAlgorithm OID mismatch")
  }
  if parsed.tst.hash_alg_oid[:] == oid_sha1[:] && !allow_sha1_imprint {
    raise UnsupportedAlgorithm("SHA-1 messageImprint is disabled by default")
  }
  guard tsa_digest_for_oid(parsed.tst.hash_alg_oid[:], data) is Some(
    (_, expected_hash),
  ) else {
    raise UnsupportedAlgorithm("unsupported TSTInfo messageImprint hashAlgorithm")
  }
  if expected_hash != parsed.tst.hashed_message {
    raise SignatureInvalid
  }
  if eff_policy_oid is Some(pol) && parsed.tst.policy_oid != pol {
    raise InvalidChain("TSTInfo policy OID mismatch")
  }
  if eff_nonce is Some(exp_nonce) {
    guard parsed.tst.nonce is Some(tok_nonce) && tok_nonce == exp_nonce else {
      raise InvalidChain("TSTInfo nonce mismatch")
    }
  }

  let pool_ders : Array[Bytes] = []
  for c in pools.untrusted_pool {
    pool_ders.push(c.cert.der)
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
      pools.untrusted_pool.push(c)
    }
  }
  let crl_ders : Array[Bytes] = []
  for c in pools.crls {
    crl_ders.push(c.der)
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
      pools.crls.push(c)
    }
  }
  let ocsp_ders : Array[Bytes] = []
  for r in pools.ocsps {
    ocsp_ders.push(r.der)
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
      pools.ocsps.push(r)
    }
  }

  let candidates : Array[ParsedX509] = []
  for anchor in pools.anchors {
    if anchor.cert.issuer_der[:] == parsed.issuer_der[:] &&
      anchor.cert.serial_der[:] == parsed.serial_der[:] {
      candidates.push(anchor)
    }
  }
  for cert in pools.untrusted_pool {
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
  for tsa_leaf in candidates {
    if check_ess_bindings_match_cert(parsed.ess_bindings, tsa_leaf) is Some(err) {
      if first_err is None {
        first_err = Some(err)
      }
      continue
    }
    if verify_tsa_cert_profile(tsa_leaf, parsed.tst, now_unix_seconds)
      is Some(err) {
      if first_err is None {
        first_err = Some(err)
      }
      continue
    }
    let chain_err : CmsError? = try {
      verify_chain_to_anchor(
        tsa_leaf,
        pools.anchors,
        pools.untrusted_pool,
        pools.crls,
        pools.ocsps,
        Some(parsed.tst.gen_time_unix_seconds),
        parsed.tst.gen_time_nanos,
        now_unix_seconds,
        max_ocsp_age_seconds,
        max_chain_depth,
        require_crl,
        require_ocsp,
        require_revocation,
        [oid_eku_time_stamping],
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
        if key_matches_sig_alg(tsa_leaf.cert.public_key, parsed.sig_alg) &&
          verify_signature_for_key(
            tsa_leaf.cert.public_key,
            parsed.sig_alg,
            parsed.signed_input,
            parsed.sig_bytes,
          ) {
          return {
            policy_oid: parsed.tst.policy_oid,
            hash_alg_oid: parsed.tst.hash_alg_oid,
            hashed_message: parsed.tst.hashed_message,
            serial_der: parsed.tst.serial_der,
            gen_time_unix_seconds: parsed.tst.gen_time_unix_seconds,
            gen_time_nanos: parsed.tst.gen_time_nanos,
            accuracy_seconds: parsed.tst.accuracy_seconds,
            accuracy_millis: parsed.tst.accuracy_millis,
            accuracy_micros: parsed.tst.accuracy_micros,
            ordering: parsed.tst.ordering,
            nonce: parsed.tst.nonce,
            tsa_cert: tsa_leaf.cert,
          }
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
/// Build an RFC 3161 DER-encoded TimeStampReq over `data` using `hash_alg_oid`
/// (default SHA-256; SHA-512 also supported).
pub fn build_timestamp_request(
  data : Bytes,
  hash_alg_oid~ : Bytes = oid_digest_sha256,
  policy_oid~ : Bytes? = None,
  nonce~ : Bytes? = None,
  cert_req~ : Bool = true,
) -> Bytes raise CmsError {
  guard tsa_digest_for_oid(hash_alg_oid[:], data) is Some((norm_oid, digest)) else {
    raise UnsupportedAlgorithm(
      "unsupported TimeStampReq messageImprint hashAlgorithm",
    )
  }
  if norm_oid[:] == oid_sha1[:] {
    raise UnsupportedAlgorithm("SHA-1 TimeStampReq creation is not supported")
  }
  let alg = der_sequence([der_oid(norm_oid), der_tlv(b'\x05', b"")])
  let imprint = der_sequence([alg, der_octet_string(digest)])
  let items : Array[Bytes] = [der_integer_uint(1), imprint]
  if policy_oid is Some(pol) {
    if pol.is_empty() {
      raise InvalidCms("TSA policy OID cannot be empty")
    }
    items.push(der_oid(pol))
  }
  if nonce is Some(n) {
    let norm = normalize_nonce_bytes(n)
    items.push(der_integer_unsigned_bytes(norm))
  }
  if cert_req {
    items.push(der_tlv(b'\x01', b"\xff"))
  }
  der_sequence(items)
}

///|
/// Build an RFC 3161 TimeStampReq over the SignerInfo signature bytes of a
/// single-signer attached CMS SignedData DER (`SignatureValue`).
pub fn build_signature_timestamp_request(
  cms_der : Bytes,
  hash_alg_oid~ : Bytes = oid_digest_sha256,
  policy_oid~ : Bytes? = None,
  nonce~ : Bytes? = None,
  cert_req~ : Bool = true,
) -> Bytes raise CmsError {
  let parsed = parse_cms_signed_data(cms_der, collect_embedded_certs=false)
  build_timestamp_request(
    parsed.sig_bytes,
    hash_alg_oid~,
    policy_oid~,
    nonce~,
    cert_req~,
  )
}

///|
/// Parse an RFC 3161 DER-encoded TimeStampResp, enforce granted PKIStatusInfo
/// (`granted` or `grantedWithMods`), and return the embedded TimeStampToken DER.
pub fn extract_timestamp_token(ts_resp_der : Bytes) -> Bytes raise CmsError {
  let root = der_parse_exact(ts_resp_der)
  let top = der_expect_sequence(root, 1, "TimeStampResp") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if top.is_empty() || top.length() > 2 {
    raise InvalidCms("TimeStampResp must have 1 or 2 elements")
  }
  let pki_status = der_expect_sequence(top[0], 2, "PKIStatusInfo") catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if pki_status.is_empty() || pki_status.length() > 3 {
    raise InvalidCms("invalid PKIStatusInfo length")
  }
  let status = der_read_small_int(pki_status[0]) catch {
    err => raise InvalidCms(cms_error_message(err))
  }
  if status < 0 || status > 5 {
    raise InvalidCms("invalid PKIStatus value")
  }
  let mut idx = 1
  if idx < pki_status.length() && pki_status[idx].tag == b'\x30' {
    let free_text = der_expect_sequence(pki_status[idx], 3, "PKIFreeText") catch {
      err => raise InvalidCms(cms_error_message(err))
    }
    if free_text.is_empty() || free_text.length() > 32 {
      raise InvalidCms("invalid PKIFreeText count")
    }
    for s in free_text {
      if s.tag != b'\x0c' {
        raise InvalidCms("PKIFreeText entries must be UTF8String")
      }
    }
    idx += 1
  }
  if idx < pki_status.length() && pki_status[idx].tag == b'\x03' {
    validate_bit_string_value(pki_status[idx].value, "PKIFailureInfo") catch {
      err => raise InvalidCms(cms_error_message(err))
    }
    idx += 1
  }
  if idx != pki_status.length() {
    raise InvalidCms("unexpected element in PKIStatusInfo")
  }
  if status != 0 && status != 1 {
    if top.length() != 1 {
      raise InvalidCms(
        "non-granted TimeStampResp must not carry timeStampToken",
      )
    }
    raise InvalidCms("TimeStampResp status is not granted")
  }
  if top.length() != 2 {
    raise InvalidCms("granted TimeStampResp missing timeStampToken")
  }
  top[1].raw.to_owned()
}

///|
/// Verify an RFC 3161 DER-encoded TimeStampToken against `data` and trusted TSA
/// anchors, enforcing RFC 3161 §2.3 EKU profile, ESSCertID/ESSCertIDv2,
/// X.509 CA path, CRL/OCSP revocation, and optional policy/nonce constraints.
pub fn verify_timestamp_token(
  timestamp_token_der : Bytes,
  data : Bytes,
  tsa_trust_anchors_der : Array[Bytes],
  tsa_intermediate_certs_der~ : Array[Bytes] = [],
  tsa_crls_der~ : Array[Bytes] = [],
  tsa_ocsp_responses_der~ : Array[Bytes] = [],
  now_unix_seconds~ : Int64? = None,
  max_chain_depth~ : Int32 = 4,
  require_crl~ : Bool = false,
  require_ocsp~ : Bool = false,
  require_revocation~ : Bool = false,
  max_ocsp_age_seconds~ : Int64? = None,
  expected_policy_oid~ : Bytes? = None,
  expected_nonce~ : Bytes? = None,
  expected_hash_alg_oid~ : Bytes? = None,
  request_der~ : Bytes? = None,
  allow_sha1_imprint~ : Bool = false,
) -> VerifiedTimestamp raise CmsError {
  verify_timestamp_token_inner(
    timestamp_token_der,
    data,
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
    expected_policy_oid,
    expected_nonce,
    expected_hash_alg_oid,
    request_der,
    allow_sha1_imprint,
    false,
  )
}

///|
/// Verify an RFC 3161 DER-encoded TimeStampResp against `data` and trusted TSA
/// anchors.
pub fn verify_timestamp_response(
  ts_resp_der : Bytes,
  data : Bytes,
  tsa_trust_anchors_der : Array[Bytes],
  tsa_intermediate_certs_der~ : Array[Bytes] = [],
  tsa_crls_der~ : Array[Bytes] = [],
  tsa_ocsp_responses_der~ : Array[Bytes] = [],
  now_unix_seconds~ : Int64? = None,
  max_chain_depth~ : Int32 = 4,
  require_crl~ : Bool = false,
  require_ocsp~ : Bool = false,
  require_revocation~ : Bool = false,
  max_ocsp_age_seconds~ : Int64? = None,
  expected_policy_oid~ : Bytes? = None,
  expected_nonce~ : Bytes? = None,
  expected_hash_alg_oid~ : Bytes? = None,
  request_der~ : Bytes? = None,
  allow_sha1_imprint~ : Bool = false,
) -> VerifiedTimestamp raise CmsError {
  let token_der = extract_timestamp_token(ts_resp_der)
  verify_timestamp_token_inner(
    token_der,
    data,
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
    expected_policy_oid,
    expected_nonce,
    expected_hash_alg_oid,
    request_der,
    allow_sha1_imprint,
    false,
  )
}

///|
/// Attach an RFC 3161 TimeStampToken (imprinting `SignerInfo.signature`) as an
/// `id-aa-signatureTimeStampToken` unsigned attribute without invalidating the
/// CMS signature.
pub fn attach_signature_timestamp(
  cms_der : Bytes,
  timestamp_token_der : Bytes,
) -> Bytes raise CmsError {
  let parsed = parse_cms_signed_data(cms_der, collect_embedded_certs=false)
  let tok = parse_timestamp_token_signed_data(timestamp_token_der)
  guard tsa_digest_for_oid(tok.tst.hash_alg_oid[:], parsed.sig_bytes)
    is Some((_, expected_hash)) else {
    raise UnsupportedAlgorithm("unsupported TSTInfo messageImprint hashAlgorithm")
  }
  if expected_hash != tok.tst.hashed_message {
    raise SignatureInvalid
  }

  let root = der_parse_exact(cms_der)
  let ci = der_expect_sequence(root, 1, "ContentInfo")
  let sd_elems = der_read_children(ci[1].value, 2)
  let sd = der_expect_sequence(sd_elems[0], 3, "SignedData")
  let signer_infos = der_expect_set(sd[sd.length() - 1], 4, "signerInfos")
  let si = der_expect_sequence(signer_infos[0], 5, "SignerInfo")
  let has_signed_attrs = 3 < si.length() && si[3].tag == b'\xa0'
  let sig_val_idx = if has_signed_attrs { 5 } else { 4 }
  let uattr_idx = sig_val_idx + 1

  let existing_uattrs_raw : Array[Bytes] = []
  let existing_ts_values : Array[Bytes] = []
  if uattr_idx < si.length() {
    let uattrs = der_read_children(si[uattr_idx].value, 6)
    if uattrs.length() >= MaxUnsignedCmsAttrs {
      raise InvalidCms("too many unsigned attributes in SignerInfo")
    }
    for uattr in uattrs {
      let pair = der_expect_sequence(uattr, 7, "UnsignedAttribute")
      let oid = der_read_oid(pair[0])
      if oid == oid_aa_signature_timestamp_token[:] {
        let vals = der_expect_set(pair[1], 8, "UnsignedAttribute values")
        for v in vals {
          existing_ts_values.push(v.raw.to_owned())
        }
      } else {
        existing_uattrs_raw.push(uattr.raw.to_owned())
      }
    }
  }
  if existing_ts_values.length() >= MaxSignatureTimestampTokens {
    raise InvalidCms("too many signatureTimeStampToken values")
  }
  existing_ts_values.push(timestamp_token_der)
  let ts_attr = der_sequence([
    der_oid(oid_aa_signature_timestamp_token),
    der_set_sorted(existing_ts_values),
  ])
  let all_uattrs : Array[Bytes] = []
  for u in existing_uattrs_raw {
    all_uattrs.push(u)
  }
  all_uattrs.push(ts_attr)
  let new_uattr_elem = der_tlv(b'\xa1', der_set_body_sorted(all_uattrs))

  let new_si_parts : Array[Bytes] = []
  for i in 0..<=sig_val_idx {
    new_si_parts.push(si[i].raw.to_owned())
  }
  new_si_parts.push(new_uattr_elem)
  let new_signer_info = der_sequence(new_si_parts)

  let new_sd_parts : Array[Bytes] = []
  for i in 0..<(sd.length() - 1) {
    new_sd_parts.push(sd[i].raw.to_owned())
  }
  new_sd_parts.push(der_set_sorted([new_signer_info]))
  let out = der_sequence([
    der_oid(oid_signed_data),
    der_tlv(b'\xa0', der_sequence(new_sd_parts)),
  ])
  if out.length() > DerMaxBytes {
    raise InvalidCms("CMS output exceeds DER size limit")
  }
  out
}

///|
fn timestamp_is_earlier(a : VerifiedTimestamp, b : VerifiedTimestamp) -> Bool {
  a.gen_time_unix_seconds < b.gen_time_unix_seconds ||
  (
    a.gen_time_unix_seconds == b.gen_time_unix_seconds &&
    a.gen_time_nanos < b.gen_time_nanos
  )
}

///|
/// Verify an embedded `id-aa-signatureTimeStampToken` unsigned attribute in an
/// attached CMS SignedData DER against trusted TSA anchors (returning the
/// earliest qualifying `VerifiedTimestamp`, constrained within
/// `signer_cert_der` validity when supplied).
pub fn verify_signature_timestamp(
  cms_der : Bytes,
  tsa_trust_anchors_der : Array[Bytes],
  tsa_intermediate_certs_der~ : Array[Bytes] = [],
  tsa_crls_der~ : Array[Bytes] = [],
  tsa_ocsp_responses_der~ : Array[Bytes] = [],
  signer_cert_der~ : Bytes? = None,
  now_unix_seconds~ : Int64? = None,
  max_chain_depth~ : Int32 = 4,
  require_crl~ : Bool = false,
  require_ocsp~ : Bool = false,
  require_revocation~ : Bool = false,
  max_ocsp_age_seconds~ : Int64? = None,
  expected_policy_oid~ : Bytes? = None,
  expected_hash_alg_oid~ : Bytes? = None,
  request_der~ : Bytes? = None,
  allow_sha1_imprint~ : Bool = false,
) -> VerifiedTimestamp raise CmsError {
  ignore(
    validate_timestamp_verifier_inputs(
      tsa_trust_anchors_der, tsa_intermediate_certs_der, tsa_crls_der, tsa_ocsp_responses_der,
      now_unix_seconds, max_chain_depth, require_crl, require_ocsp, require_revocation,
      max_ocsp_age_seconds, expected_policy_oid, expected_hash_alg_oid, allow_sha1_imprint,
      false,
    ),
  )
  let parsed = parse_cms_signed_data(cms_der, collect_embedded_certs=true)
  if parsed.signature_timestamp_tokens_raw.is_empty() {
    raise InvalidChain("missing signature timestamp token")
  }
  let signer_cert : ParsedX509? = match signer_cert_der {
    Some(cert_der) => {
      let c = parse_x509_detailed(cert_der)
      if c.cert.issuer_der != parsed.issuer_der ||
        c.cert.serial_der != parsed.serial_der {
        raise InvalidChain("signer certificate does not match CMS SignerInfo")
      }
      Some(c)
    }
    None => None
  }
  let mut best_verified : VerifiedTimestamp? = None
  let mut first_err : CmsError? = None
  let record_err = (err : CmsError) => if err is CertificateRevoked ||
    first_err is None {
    first_err = Some(err)
  }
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
          expected_policy_oid,
          None,
          expected_hash_alg_oid,
          request_der,
          allow_sha1_imprint,
          false,
        ),
      )
    } catch {
      err => {
        record_err(err)
        None
      }
    }
    guard ts_res is Some(ts) else { continue }
    if signer_cert is Some(sc) && check_timestamp_within_cert(ts, sc) is Some(err) {
      record_err(err)
      continue
    }
    match best_verified {
      None => best_verified = Some(ts)
      Some(prev) =>
        if timestamp_is_earlier(ts, prev) {
          best_verified = Some(ts)
        }
    }
  }
  match best_verified {
    Some(v) => v
    None =>
      match first_err {
        Some(err) => raise err
        None => raise InvalidChain("missing signature timestamp token")
      }
  }
}
