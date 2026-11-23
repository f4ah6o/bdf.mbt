///|
const KeyUsageDigitalSignature : Int32 = 1

///|
const KeyUsageContentCommitment : Int32 = 2

///|
const KeyUsageKeyCertSign : Int32 = 32

///|
const KeyUsageCrlSign : Int32 = 64

///|
/// Public key extracted from a strict DER-encoded X.509 certificate.
#derive(Eq, Debug)
pub(all) enum CmsPublicKey {
  P256(Bytes)
  Rsa(Bytes, Bytes)
  Ed25519(Bytes)
}

///|
/// Validated X.509 certificate metadata preserved in raw DER form.
#derive(Eq, Debug)
pub(all) struct X509Certificate {
  der : Bytes
  serial_der : Bytes
  issuer_der : Bytes
  subject_der : Bytes
  public_key : CmsPublicKey
}

///|
/// Validated NIST P-256 X.509 certificate metadata preserved in raw DER form.
#derive(Eq, Debug)
pub(all) struct P256Certificate {
  der : Bytes
  serial_der : Bytes
  issuer_der : Bytes
  subject_der : Bytes
  public_key : Bytes
}

///|
priv enum CmsSigAlg {
  EcdsaSha256
  RsaSha256
  Ed25519
}

///|
priv enum X509GeneralName {
  Rfc822Name(Bytes)
  DnsName(Bytes)
  DirectoryName(Bytes)
  Uri(Bytes)
  IpAddress(Bytes)
  Other
}

///|
priv struct ParsedX509 {
  cert : X509Certificate
  spki_key_bytes : Bytes
  version : Int32
  tbs_raw : Bytes
  tbs_sig_alg_raw : Bytes
  outer_sig_alg_raw : Bytes
  outer_sig_alg : CmsSigAlg?
  signature_value : Bytes
  not_before : Int64
  not_after : Int64
  has_basic_constraints : Bool
  is_ca : Bool
  path_len_constraint : Int32?
  has_key_usage : Bool
  key_usage : Int32
  has_ext_key_usage : Bool
  ext_key_usage_critical : Bool
  ext_key_usage : Array[Bytes]
  san_entries : Array[X509GeneralName]
  has_ocsp_nocheck : Bool
  has_unknown_critical_ext : Bool
}

///|
priv struct ParsedX509Extensions {
  has_basic_constraints : Bool
  is_ca : Bool
  path_len_constraint : Int32?
  has_key_usage : Bool
  key_usage : Int32
  has_ext_key_usage : Bool
  ext_key_usage_critical : Bool
  ext_key_usage : Array[Bytes]
  san_entries : Array[X509GeneralName]
  has_ocsp_nocheck : Bool
  has_unknown_critical_ext : Bool
}

///|
fn parse_sig_alg_ident(
  elem : DerElement,
  depth : Int32,
  label : String,
) -> CmsSigAlg raise CmsError {
  let parts = der_expect_sequence(elem, depth, label)
  if parts.is_empty() || parts.length() > 2 {
    raise InvalidDer("invalid " + label + " length")
  }
  let oid = der_read_oid(parts[0])
  if oid == oid_ecdsa_sha256[:] {
    if parts.length() != 1 {
      raise UnsupportedAlgorithm("unexpected parameters on ecdsa-with-SHA256")
    }
    EcdsaSha256
  } else if oid == oid_sha256_with_rsa[:] {
    if parts.length() != 2 ||
      parts[1].tag != b'\x05' ||
      parts[1].value.length() != 0 {
      raise UnsupportedAlgorithm(
        "sha256WithRSAEncryption requires NULL parameters",
      )
    }
    RsaSha256
  } else if oid == oid_ed25519[:] {
    if parts.length() != 1 {
      raise UnsupportedAlgorithm("unexpected parameters on Ed25519")
    }
    Ed25519
  } else {
    raise UnsupportedAlgorithm("unsupported " + label)
  }
}

///|
fn key_matches_sig_alg(pub_key : CmsPublicKey, sig_alg : CmsSigAlg) -> Bool {
  match (pub_key, sig_alg) {
    (P256(_), EcdsaSha256)
    | (Rsa(_, _), RsaSha256)
    | (Ed25519(_), Ed25519) => true
    _ => false
  }
}

///|
fn verify_signature_for_key(
  pub_key : CmsPublicKey,
  sig_alg : CmsSigAlg,
  message : Bytes,
  sig_bytes : Bytes,
) -> Bool {
  match (pub_key, sig_alg) {
    (P256(pk), EcdsaSha256) => {
      let (r, s) = decode_ecdsa_sig_value(sig_bytes) catch {
        _ => return false
      }
      @crypto.p256_ecdsa_verify(pk, message, r, s)
    }
    (Rsa(n, e), RsaSha256) =>
      @crypto.rsa_pkcs1v15_sha256_verify(n, e, message, sig_bytes)
    (Ed25519(pk), Ed25519) => @crypto.ed25519_verify(pk, message, sig_bytes)
    _ => false
  }
}

///|
fn parse_x509_spki(
  spki : DerElement,
  depth : Int32,
) -> (CmsPublicKey, Bytes) raise CmsError {
  let parts = der_expect_sequence(spki, depth, "subjectPublicKeyInfo") catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  if parts.length() != 2 {
    raise InvalidCertificate("subjectPublicKeyInfo must have 2 elements")
  }
  let alg = der_expect_sequence(parts[0], depth + 1, "spki algorithm") catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  if alg.is_empty() || alg.length() > 2 {
    raise InvalidCertificate("invalid SPKI algorithm length")
  }
  let alg_oid = der_read_oid(alg[0]) catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  if alg_oid == oid_ec_public_key[:] {
    if alg.length() != 2 {
      raise UnsupportedAlgorithm("unsupported SPKI algorithm parameters")
    }
    let curve_oid = der_read_oid(alg[1]) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }
    if curve_oid != oid_prime256v1[:] {
      raise UnsupportedAlgorithm("only id-ecPublicKey with prime256v1 is supported")
    }
    let key = (der_read_bit_string_zero_unused(parts[1]) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }).to_owned()
    if !@crypto.p256_validate_public_key(key) {
      raise InvalidCertificate("invalid NIST P-256 public key in certificate")
    }
    (P256(key), key)
  } else if alg_oid == oid_rsa_encryption[:] {
    if alg.length() != 2 ||
      alg[1].tag != b'\x05' ||
      alg[1].value.length() != 0 {
      raise UnsupportedAlgorithm("unsupported RSA SPKI parameters")
    }
    let rsa_der = (der_read_bit_string_zero_unused(parts[1]) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }).to_owned()
    let rsa_root = der_parse_exact(rsa_der) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }
    let rsa_fields = der_expect_sequence(rsa_root, 1, "RSAPublicKey") catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }
    if rsa_fields.length() != 2 {
      raise InvalidCertificate("RSAPublicKey must have 2 integers")
    }
    let n = (der_read_nonneg_integer(rsa_fields[0]) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }).to_owned()
    let e = (der_read_nonneg_integer(rsa_fields[1]) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }).to_owned()
    if !@crypto.rsa_validate_public_key(n, e) {
      raise InvalidCertificate("invalid RSA public key in certificate")
    }
    (Rsa(n, e), rsa_der)
  } else if alg_oid == oid_ed25519[:] {
    if alg.length() != 1 {
      raise UnsupportedAlgorithm("unexpected parameters on Ed25519 SPKI")
    }
    let key = (der_read_bit_string_zero_unused(parts[1]) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }).to_owned()
    if key.length() != 32 || !@crypto.ed25519_validate_public_key(key) {
      raise InvalidCertificate("invalid Ed25519 public key in certificate")
    }
    (Ed25519(key), key)
  } else {
    raise UnsupportedAlgorithm("unsupported certificate public key algorithm")
  }
}

///|
fn validate_bit_string_value(
  value : BytesView,
  label : String,
) -> Unit raise CmsError {
  if value.length() == 0 {
    raise InvalidCertificate("invalid " + label + " BIT STRING")
  }
  let unused = value[0].to_int()
  if unused > 7 {
    raise InvalidCertificate("invalid " + label + " BIT STRING")
  }
  if value.length() == 1 {
    if unused != 0 {
      raise InvalidCertificate("invalid " + label + " BIT STRING")
    }
    return
  }
  if unused > 0 {
    let mask = (1 << unused) - 1
    let last = value[value.length() - 1].to_int()
    if (last & mask) != 0 {
      raise InvalidCertificate("invalid " + label + " BIT STRING")
    }
  }
}

///|
fn is_ascii_bytes(bytes : BytesView) -> Bool {
  if bytes.is_empty() {
    return false
  }
  for b in bytes {
    if b == b'\x00' || b > b'\x7f' {
      return false
    }
  }
  true
}

///|
fn parse_general_name(
  gn : DerElement,
  depth : Int32,
  label : String,
) -> X509GeneralName raise CmsError {
  let tag_int = gn.tag.to_int()
  let gn_choice = tag_int & 0x1f
  if (tag_int & 0xc0) != 0x80 || gn_choice > 8 {
    raise InvalidDer("invalid GeneralName in " + label)
  }
  match gn.tag {
    b'\x81' => {
      if !is_ascii_bytes(gn.value) {
        raise InvalidDer("invalid rfc822Name in " + label)
      }
      Rfc822Name(gn.value.to_owned())
    }
    b'\x82' => {
      if !is_ascii_bytes(gn.value) {
        raise InvalidDer("invalid dNSName in " + label)
      }
      DnsName(gn.value.to_owned())
    }
    b'\xa4' => {
      let wrap = der_read_children(gn.value, depth + 1)
      if wrap.length() != 1 {
        raise InvalidDer("invalid directoryName wrapper in " + label)
      }
      ignore(der_expect_sequence(wrap[0], depth + 2, label + " Name"))
      DirectoryName(wrap[0].raw.to_owned())
    }
    b'\x86' => {
      if !is_ascii_bytes(gn.value) {
        raise InvalidDer("invalid uniformResourceIdentifier in " + label)
      }
      Uri(gn.value.to_owned())
    }
    b'\x87' => {
      if gn.value.length() != 4 && gn.value.length() != 16 {
        raise InvalidDer("invalid iPAddress length in " + label)
      }
      IpAddress(gn.value.to_owned())
    }
    b'\xa0' | b'\xa3' | b'\xa5' => Other
    b'\x88' => {
      if gn.value.length() == 0 {
        raise InvalidDer("invalid registeredID in " + label)
      }
      Other
    }
    _ => raise InvalidDer("invalid GeneralName tag in " + label)
  }
}

///|
fn parse_x509_extensions(
  exts : Array[DerElement],
) -> ParsedX509Extensions raise CmsError {
  if exts.length() > 64 {
    raise InvalidCertificate("too many certificate extensions")
  }
  let mut has_basic_constraints = false
  let mut is_ca = false
  let mut path_len_constraint : Int32? = None
  let mut has_key_usage = false
  let mut key_usage = 0
  let mut has_ext_key_usage = false
  let mut ext_key_usage_critical = false
  let ext_key_usage : Array[Bytes] = []
  let san_entries : Array[X509GeneralName] = []
  let mut has_ocsp_nocheck = false
  let mut has_unknown_critical_ext = false
  let seen_oids : Array[Bytes] = []
  for ext in exts {
    let fields = der_expect_sequence(ext, 5, "Extension") catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }
    if fields.length() < 2 || fields.length() > 3 {
      raise InvalidCertificate("invalid certificate Extension length")
    }
    let extn_id = der_read_oid(fields[0]).to_owned() catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }
    if seen_oids.contains(extn_id) {
      raise InvalidCertificate("duplicate certificate extension OID")
    }
    seen_oids.push(extn_id)
    let (critical, val_elem) = if fields.length() == 3 {
      let c = der_read_boolean(fields[1]) catch {
        err => raise InvalidCertificate(cms_error_message(err))
      }
      if !c {
        raise InvalidCertificate(
          "non-minimal Extension.critical DEFAULT FALSE",
        )
      }
      (true, fields[2])
    } else {
      (false, fields[1])
    }
    let extn_val = der_read_octet_string(val_elem) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }
    if extn_id[:] == oid_basic_constraints[:] {
      let bc_root = der_parse_exact(extn_val.to_owned()) catch {
        err => raise InvalidCertificate(cms_error_message(err))
      }
      let bc = der_expect_sequence(bc_root, 1, "BasicConstraints") catch {
        err => raise InvalidCertificate(cms_error_message(err))
      }
      has_basic_constraints = true
      if bc.length() == 0 {
        is_ca = false
        path_len_constraint = None
      } else if bc.length() == 1 {
        let ca = der_read_boolean(bc[0]) catch {
          err => raise InvalidCertificate(cms_error_message(err))
        }
        if !ca {
          raise InvalidCertificate(
            "non-minimal BasicConstraints.cA DEFAULT FALSE",
          )
        }
        is_ca = true
        path_len_constraint = None
      } else if bc.length() == 2 {
        let ca = der_read_boolean(bc[0]) catch {
          err => raise InvalidCertificate(cms_error_message(err))
        }
        if !ca {
          raise InvalidCertificate(
            "BasicConstraints pathLenConstraint requires cA=TRUE",
          )
        }
        let pathlen = der_read_small_int(bc[1]) catch {
          err => raise InvalidCertificate(cms_error_message(err))
        }
        is_ca = true
        path_len_constraint = Some(pathlen)
      } else {
        raise InvalidCertificate("invalid BasicConstraints extension")
      }
    } else if extn_id[:] == oid_key_usage[:] {
      let ku_root = der_parse_exact(extn_val.to_owned()) catch {
        err => raise InvalidCertificate(cms_error_message(err))
      }
      if ku_root.tag != b'\x03' {
        raise InvalidCertificate("KeyUsage must be BIT STRING")
      }
      validate_bit_string_value(ku_root.value, "KeyUsage")
      if ku_root.value.length() < 2 {
        raise InvalidCertificate("KeyUsage BIT STRING cannot be empty")
      }
      has_key_usage = true
      let mut bits = 0
      for bit_idx in 0..<9 {
        let byte_idx = 1 + bit_idx / 8
        if byte_idx < ku_root.value.length() {
          let shift = 7 - bit_idx % 8
          if ((ku_root.value[byte_idx].to_int() >> shift) & 1) != 0 {
            bits = bits | (1 << bit_idx)
          }
        }
      }
      key_usage = bits
    } else if extn_id[:] == oid_ext_key_usage[:] {
      let eku_root = der_parse_exact(extn_val.to_owned()) catch {
        err => raise InvalidCertificate(cms_error_message(err))
      }
      let oids = der_expect_sequence(eku_root, 1, "ExtKeyUsageSyntax") catch {
        err => raise InvalidCertificate(cms_error_message(err))
      }
      if oids.is_empty() {
        raise InvalidCertificate("ExtKeyUsage cannot be empty")
      }
      if oids.length() > 64 {
        raise InvalidCertificate("too many ExtKeyUsage OIDs")
      }
      for oid_elem in oids {
        let oid = der_read_oid(oid_elem).to_owned() catch {
          err => raise InvalidCertificate(cms_error_message(err))
        }
        ext_key_usage.push(oid)
      }
      has_ext_key_usage = true
      ext_key_usage_critical = critical
    } else if extn_id[:] == oid_subject_alt_name[:] {
      let san_root = der_parse_exact(extn_val.to_owned()) catch {
        err => raise InvalidCertificate(cms_error_message(err))
      }
      let gns = der_expect_sequence(san_root, 1, "SubjectAltName") catch {
        err => raise InvalidCertificate(cms_error_message(err))
      }
      if gns.is_empty() || gns.length() > 64 {
        raise InvalidCertificate("invalid SubjectAltName count")
      }
      for gn in gns {
        let parsed_gn = parse_general_name(gn, 2, "SubjectAltName") catch {
          err => raise InvalidCertificate(cms_error_message(err))
        }
        san_entries.push(parsed_gn)
      }
    } else if extn_id[:] == oid_ocsp_nocheck[:] {
      let val = der_parse_exact(extn_val.to_owned()) catch {
        err => raise InvalidCertificate(cms_error_message(err))
      }
      if val.tag != b'\x05' || val.value.length() != 0 {
        raise InvalidCertificate("invalid id-pkix-ocsp-nocheck extension")
      }
      has_ocsp_nocheck = true
    } else if critical {
      has_unknown_critical_ext = true
    }
  }
  {
    has_basic_constraints,
    is_ca,
    path_len_constraint,
    has_key_usage,
    key_usage,
    has_ext_key_usage,
    ext_key_usage_critical,
    ext_key_usage,
    san_entries,
    has_ocsp_nocheck,
    has_unknown_critical_ext,
  }
}

///|
fn parse_x509_detailed(cert_der : Bytes) -> ParsedX509 raise CmsError {
  let root = der_parse_exact(cert_der)
  let top = der_expect_sequence(root, 1, "Certificate") catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  if top.length() != 3 {
    raise InvalidCertificate("Certificate must have 3 elements")
  }
  let tbs = der_expect_sequence(top[0], 2, "tbsCertificate") catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  let mut version : Int32 = 0
  let mut idx = 0
  if idx < tbs.length() && tbs[idx].tag == b'\xa0' {
    let ver_items = der_read_children(tbs[idx].value, 3) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }
    if ver_items.length() != 1 {
      raise InvalidCertificate("invalid certificate version")
    }
    let parsed_version = der_read_small_int(ver_items[0]) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    }
    if parsed_version < 0 || parsed_version > 2 {
      raise InvalidCertificate("unsupported certificate version")
    }
    version = parsed_version
    idx += 1
  }
  if idx + 6 > tbs.length() {
    raise InvalidCertificate("incomplete tbsCertificate")
  }
  let serial_elem = tbs[idx]
  ignore(
    der_read_nonneg_integer(serial_elem) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    },
  )
  let tbs_sig_alg_raw = tbs[idx + 1].raw.to_owned()
  ignore(
    der_expect_sequence(tbs[idx + 1], 3, "tbs signature") catch {
      err => raise InvalidCertificate(cms_error_message(err))
    },
  )
  let issuer_elem = tbs[idx + 2]
  ignore(
    der_expect_sequence(issuer_elem, 3, "issuer") catch {
      err => raise InvalidCertificate(cms_error_message(err))
    },
  )
  let validity = der_expect_sequence(tbs[idx + 3], 3, "validity") catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  if validity.length() != 2 {
    raise InvalidCertificate("invalid certificate validity")
  }
  let not_before = der_read_x509_time_utc(validity[0])
  let not_after = der_read_x509_time_utc(validity[1])
  if not_before > not_after {
    raise InvalidCertificate("certificate notBefore exceeds notAfter")
  }
  let subject_elem = tbs[idx + 4]
  ignore(
    der_expect_sequence(subject_elem, 3, "subject") catch {
      err => raise InvalidCertificate(cms_error_message(err))
    },
  )
  let (public_key, spki_key_bytes) = parse_x509_spki(tbs[idx + 5], 3)
  idx += 6
  let mut min_opt_tag = 1
  let mut has_basic_constraints = false
  let mut is_ca = false
  let mut path_len_constraint : Int32? = None
  let mut has_key_usage = false
  let mut key_usage = 0
  let mut has_ext_key_usage = false
  let mut ext_key_usage_critical = false
  let mut ext_key_usage : Array[Bytes] = []
  let mut san_entries : Array[X509GeneralName] = []
  let mut has_ocsp_nocheck = false
  let mut has_unknown_critical_ext = false
  while idx < tbs.length() {
    let tag = tbs[idx].tag.to_int()
    if tag == 0x81 && min_opt_tag <= 1 {
      if version < 1 {
        raise InvalidCertificate(
          "issuerUniqueID is only permitted in X.509 v2 or v3",
        )
      }
      validate_bit_string_value(tbs[idx].value, "issuerUniqueID")
      min_opt_tag = 2
    } else if tag == 0x82 && min_opt_tag <= 2 {
      if version < 1 {
        raise InvalidCertificate(
          "subjectUniqueID is only permitted in X.509 v2 or v3",
        )
      }
      validate_bit_string_value(tbs[idx].value, "subjectUniqueID")
      min_opt_tag = 3
    } else if tag == 0xa3 && min_opt_tag <= 3 {
      if version < 2 {
        raise InvalidCertificate("extensions are only permitted in X.509 v3")
      }
      let ext_wrap = der_read_children(tbs[idx].value, 3) catch {
        err => raise InvalidCertificate(cms_error_message(err))
      }
      if ext_wrap.length() != 1 {
        raise InvalidCertificate("invalid certificate extensions wrapper")
      }
      let exts = der_expect_sequence(ext_wrap[0], 4, "extensions") catch {
        err => raise InvalidCertificate(cms_error_message(err))
      }
      if exts.is_empty() {
        raise InvalidCertificate("certificate extensions cannot be empty")
      }
      let parsed_ext = parse_x509_extensions(exts)
      has_basic_constraints = parsed_ext.has_basic_constraints
      is_ca = parsed_ext.is_ca
      path_len_constraint = parsed_ext.path_len_constraint
      has_key_usage = parsed_ext.has_key_usage
      key_usage = parsed_ext.key_usage
      has_ext_key_usage = parsed_ext.has_ext_key_usage
      ext_key_usage_critical = parsed_ext.ext_key_usage_critical
      ext_key_usage = parsed_ext.ext_key_usage
      san_entries = parsed_ext.san_entries
      has_ocsp_nocheck = parsed_ext.has_ocsp_nocheck
      has_unknown_critical_ext = parsed_ext.has_unknown_critical_ext
      min_opt_tag = 4
    } else {
      raise InvalidCertificate("unexpected trailing element in tbsCertificate")
    }
    idx += 1
  }
  let outer_sig_alg_parts = der_expect_sequence(
    top[1],
    2,
    "signatureAlgorithm",
  ) catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  if outer_sig_alg_parts.is_empty() || outer_sig_alg_parts.length() > 2 {
    raise InvalidCertificate("invalid certificate signatureAlgorithm")
  }
  ignore(
    der_read_oid(outer_sig_alg_parts[0]) catch {
      err => raise InvalidCertificate(cms_error_message(err))
    },
  )
  let outer_sig_alg : CmsSigAlg? = try {
    Some(parse_sig_alg_ident(top[1], 2, "signatureAlgorithm"))
  } catch {
    UnsupportedAlgorithm(_) => None
    err => raise InvalidCertificate(cms_error_message(err))
  }
  if top[2].tag != b'\x03' {
    raise InvalidCertificate("certificate signatureValue must be BIT STRING")
  }
  validate_bit_string_value(top[2].value, "certificate signatureValue")
  {
    cert: {
      der: cert_der,
      serial_der: serial_elem.raw.to_owned(),
      issuer_der: issuer_elem.raw.to_owned(),
      subject_der: subject_elem.raw.to_owned(),
      public_key,
    },
    spki_key_bytes,
    version,
    tbs_raw: top[0].raw.to_owned(),
    tbs_sig_alg_raw,
    outer_sig_alg_raw: top[1].raw.to_owned(),
    outer_sig_alg,
    signature_value: top[2].value.to_owned(),
    not_before,
    not_after,
    has_basic_constraints,
    is_ca,
    path_len_constraint,
    has_key_usage,
    key_usage,
    has_ext_key_usage,
    ext_key_usage_critical,
    ext_key_usage,
    san_entries,
    has_ocsp_nocheck,
    has_unknown_critical_ext,
  }
}

///|
/// Parse a strict DER-encoded X.509 certificate carrying a P-256, RSA
/// (2048..4096-bit), or Ed25519 public key. Does not evaluate trust chains,
/// validity timestamps, key usage, or revocation.
pub fn parse_x509_certificate(
  cert_der : Bytes,
) -> X509Certificate raise CmsError {
  parse_x509_detailed(cert_der).cert
}

///|
/// Parse a strict DER-encoded X.509 certificate carrying a NIST P-256 public key.
/// Does not evaluate trust chains, validity timestamps, key usage, or revocation.
pub fn parse_p256_certificate(
  cert_der : Bytes,
) -> P256Certificate raise CmsError {
  let cert = parse_x509_detailed(cert_der).cert
  guard cert.public_key is P256(pk) else {
    raise UnsupportedAlgorithm("only id-ecPublicKey with prime256v1 is supported")
  }
  {
    der: cert.der,
    serial_der: cert.serial_der,
    issuer_der: cert.issuer_der,
    subject_der: cert.subject_der,
    public_key: pk,
  }
}
