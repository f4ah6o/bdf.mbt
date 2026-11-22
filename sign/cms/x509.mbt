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
fn check_p256_spki(spki : DerElement, depth : Int32) -> Bytes raise CmsError {
  let parts = der_expect_sequence(spki, depth, "subjectPublicKeyInfo") catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  if parts.length() != 2 {
    raise InvalidCertificate("subjectPublicKeyInfo must have 2 elements")
  }
  let alg = der_expect_sequence(parts[0], depth + 1, "spki algorithm") catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  if alg.length() != 2 {
    raise UnsupportedAlgorithm("unsupported SPKI algorithm parameters")
  }
  let alg_oid = der_read_oid(alg[0]) catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  let curve_oid = der_read_oid(alg[1]) catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  if alg_oid != oid_ec_public_key[:] || curve_oid != oid_prime256v1[:] {
    raise UnsupportedAlgorithm("only id-ecPublicKey with prime256v1 is supported")
  }
  let key_bytes = der_read_bit_string_zero_unused(parts[1]) catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
  let key = key_bytes.to_owned()
  if !@crypto.p256_validate_public_key(key) {
    raise InvalidCertificate("invalid NIST P-256 public key in certificate")
  }
  key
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
/// Parse a strict DER-encoded X.509 certificate carrying a NIST P-256 public key.
/// Does not evaluate trust chains, validity timestamps, key usage, or revocation.
pub fn parse_p256_certificate(
  cert_der : Bytes,
) -> P256Certificate raise CmsError {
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
  let _sig_alg = der_expect_sequence(tbs[idx + 1], 3, "tbs signature") catch {
    err => raise InvalidCertificate(cms_error_message(err))
  }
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
  let subject_elem = tbs[idx + 4]
  ignore(
    der_expect_sequence(subject_elem, 3, "subject") catch {
      err => raise InvalidCertificate(cms_error_message(err))
    },
  )
  let public_key = check_p256_spki(tbs[idx + 5], 3)
  idx += 6
  let mut min_opt_tag = 1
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
      min_opt_tag = 4
    } else {
      raise InvalidCertificate("unexpected trailing element in tbsCertificate")
    }
    idx += 1
  }
  ignore(
    der_expect_sequence(top[1], 2, "signatureAlgorithm") catch {
      err => raise InvalidCertificate(cms_error_message(err))
    },
  )
  if top[2].tag != b'\x03' {
    raise InvalidCertificate("certificate signatureValue must be BIT STRING")
  }
  validate_bit_string_value(top[2].value, "certificate signatureValue")
  {
    der: cert_der,
    serial_der: serial_elem.raw.to_owned(),
    issuer_der: issuer_elem.raw.to_owned(),
    subject_der: subject_elem.raw.to_owned(),
    public_key,
  }
}
