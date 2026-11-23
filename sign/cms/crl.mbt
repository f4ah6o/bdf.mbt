///|
const MaxCrlRevokedEntries : Int32 = 4096

///|
const MaxCallerCrls : Int32 = 32

///|
const MaxEmbeddedCmsCrls : Int32 = 16

///|
priv struct ParsedCrl {
  der : Bytes
  tbs_raw : Bytes
  issuer_der : Bytes
  this_update : Int64
  next_update : Int64?
  revoked_serials : Map[Bytes, Bool]
  sig_alg : CmsSigAlg
  signature_value : Bytes
}

///|
fn parse_crl_extension_fields(
  ext : DerElement,
  depth : Int32,
  seen_oids : Array[Bytes],
) -> (Bytes, Bool, BytesView) raise CmsError {
  let fields = der_expect_sequence(ext, depth, "CRL Extension") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if fields.length() < 2 || fields.length() > 3 {
    raise InvalidChain("invalid CRL Extension length")
  }
  let extn_id = der_read_oid(fields[0]).to_owned() catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if seen_oids.contains(extn_id) {
    raise InvalidChain("duplicate CRL extension OID")
  }
  seen_oids.push(extn_id)
  let (critical, val_elem) = if fields.length() == 3 {
    let c = der_read_boolean(fields[1]) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if !c {
      raise InvalidChain("non-minimal CRL Extension.critical DEFAULT FALSE")
    }
    (true, fields[2])
  } else {
    (false, fields[1])
  }
  let extn_val = der_read_octet_string(val_elem) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  (extn_id, critical, extn_val)
}

///|
fn parse_x509_crl(
  crl_der : Bytes,
  allow_only_p256~ : Bool = false,
) -> ParsedCrl raise CmsError {
  let root = der_parse_exact(crl_der)
  let top = der_expect_sequence(root, 1, "CertificateList") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if top.length() != 3 {
    raise InvalidChain("CertificateList must have 3 elements")
  }
  let tbs = der_expect_sequence(top[0], 2, "tbsCertList") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  let mut idx = 0
  let mut version : Int32 = 0
  if idx < tbs.length() && tbs[idx].tag == b'\x02' {
    let parsed_version = der_read_small_int(tbs[idx]) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if parsed_version != 1 {
      raise InvalidChain("unsupported CRL version")
    }
    version = parsed_version
    idx += 1
  }
  if idx + 3 > tbs.length() {
    raise InvalidChain("incomplete tbsCertList")
  }
  let tbs_sig_alg_raw = tbs[idx].raw.to_owned()
  ignore(
    der_expect_sequence(tbs[idx], 3, "CRL tbs signature") catch {
      err => raise InvalidChain(cms_error_message(err))
    },
  )
  let issuer_elem = tbs[idx + 1]
  ignore(
    der_expect_sequence(issuer_elem, 3, "CRL issuer") catch {
      err => raise InvalidChain(cms_error_message(err))
    },
  )
  let issuer_der = issuer_elem.raw.to_owned()
  let this_update = der_read_x509_time_utc(tbs[idx + 2]) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  idx += 3
  let mut next_update : Int64? = None
  if idx < tbs.length() &&
    (tbs[idx].tag == b'\x17' || tbs[idx].tag == b'\x18') {
    let next = der_read_x509_time_utc(tbs[idx]) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if next < this_update {
      raise InvalidChain("CRL nextUpdate precedes thisUpdate")
    }
    next_update = Some(next)
    idx += 1
  }
  let revoked_serials : Map[Bytes, Bool] = Map([])
  if idx < tbs.length() && tbs[idx].tag == b'\x30' {
    let entries = der_read_children(tbs[idx].value, 3) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if entries.is_empty() {
      raise InvalidChain("CRL revokedCertificates cannot be empty")
    }
    if entries.length() > MaxCrlRevokedEntries {
      raise InvalidChain("too many CRL revoked entries")
    }
    for entry in entries {
      let fields = der_expect_sequence(entry, 4, "RevokedCertificate") catch {
        err => raise InvalidChain(cms_error_message(err))
      }
      if fields.length() < 2 || fields.length() > 3 {
        raise InvalidChain("invalid CRL revoked entry")
      }
      ignore(
        der_read_nonneg_integer(fields[0]) catch {
          err => raise InvalidChain(cms_error_message(err))
        },
      )
      revoked_serials[fields[0].raw.to_owned()] = true
      ignore(
        der_read_x509_time_utc(fields[1]) catch {
          err => raise InvalidChain(cms_error_message(err))
        },
      )
      if fields.length() == 3 {
        if version != 1 {
          raise InvalidChain("CRL entry extensions require v2 CRL")
        }
        let entry_exts = der_expect_sequence(
          fields[2],
          5,
          "crlEntryExtensions",
        ) catch {
          err => raise InvalidChain(cms_error_message(err))
        }
        if entry_exts.is_empty() {
          raise InvalidChain("crlEntryExtensions cannot be empty")
        }
        if entry_exts.length() > 32 {
          raise InvalidChain("too many CRL entry extensions")
        }
        let seen_entry_oids : Array[Bytes] = []
        for entry_ext in entry_exts {
          let (extn_id, critical, extn_val) = parse_crl_extension_fields(
            entry_ext, 6, seen_entry_oids,
          )
          ignore(extn_val)
          if extn_id[:] == oid_certificate_issuer[:] {
            raise InvalidChain(
              "indirect CRL certificateIssuer entry extension is not supported",
            )
          }
          if critical {
            raise InvalidChain("unsupported critical CRL entry extension")
          }
          if extn_id[:] == oid_crl_reason[:] ||
            extn_id[:] == oid_invalidity_date[:] {
            ()
          }
        }
      }
    }
    idx += 1
  }
  if idx < tbs.length() && tbs[idx].tag == b'\xa0' {
    if version != 1 {
      raise InvalidChain("CRL extensions require v2 CRL")
    }
    let ext_wrap = der_read_children(tbs[idx].value, 3) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if ext_wrap.length() != 1 {
      raise InvalidChain("invalid CRL extensions wrapper")
    }
    let crl_exts = der_expect_sequence(ext_wrap[0], 4, "crlExtensions") catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if crl_exts.is_empty() {
      raise InvalidChain("crlExtensions cannot be empty")
    }
    if crl_exts.length() > 64 {
      raise InvalidChain("too many CRL extensions")
    }
    let seen_crl_oids : Array[Bytes] = []
    for crl_ext in crl_exts {
      let (extn_id, critical, extn_val) = parse_crl_extension_fields(
        crl_ext, 5, seen_crl_oids,
      )
      ignore(extn_val)
      if extn_id[:] == oid_delta_crl_indicator[:] {
        raise InvalidChain("delta CRLs are not supported")
      }
      if extn_id[:] == oid_issuing_distribution_point[:] {
        raise InvalidChain("CRL issuingDistributionPoint is not supported")
      }
      if extn_id[:] == oid_crl_number[:] ||
        extn_id[:] == oid_authority_key_identifier[:] {
        if critical {
          raise InvalidChain(
            "crlNumber and authorityKeyIdentifier must not be critical",
          )
        }
      } else if critical {
        raise InvalidChain("unknown critical CRL extension")
      }
    }
    idx += 1
  }
  if idx != tbs.length() {
    raise InvalidChain("unexpected trailing element in tbsCertList")
  }
  if top[1].raw.to_owned() != tbs_sig_alg_raw {
    raise InvalidChain("CRL signatureAlgorithm mismatch")
  }
  let sig_alg = parse_sig_alg_ident(top[1], 2, "CRL signatureAlgorithm") catch {
    UnsupportedAlgorithm(msg) => raise UnsupportedAlgorithm(msg)
    err => raise InvalidChain(cms_error_message(err))
  }
  if allow_only_p256 && !(sig_alg is EcdsaSha256) {
    raise UnsupportedAlgorithm("CRL must be signed with ecdsa-with-SHA256")
  }
  if top[2].tag != b'\x03' {
    raise InvalidChain("CRL signatureValue must be BIT STRING")
  }
  validate_bit_string_value(top[2].value, "CRL signatureValue") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if top[2].value.length() < 2 || top[2].value[0] != b'\x00' {
    raise InvalidChain("invalid CRL signature BIT STRING")
  }
  {
    der: crl_der,
    tbs_raw: top[0].raw.to_owned(),
    issuer_der,
    this_update,
    next_update,
    revoked_serials,
    sig_alg,
    signature_value: top[2].value.to_owned(),
  }
}

///|
fn verify_crl_signature(crl : ParsedCrl, issuer : ParsedX509) -> CmsError? {
  if !key_matches_sig_alg(issuer.cert.public_key, crl.sig_alg) {
    return Some(
      InvalidChain("CRL signatureAlgorithm does not match issuer key"),
    )
  }
  let sig_bytes = crl.signature_value[1:].to_owned()
  if !verify_signature_for_key(
      issuer.cert.public_key,
      crl.sig_alg,
      crl.tbs_raw,
      sig_bytes,
    ) {
    return Some(InvalidChain("CRL signature verification failed"))
  }
  None
}

///|
priv struct CrlCheckResult {
  matched_issuer : Bool
  valid_crl_found : Bool
  revoked : Bool
  first_err : CmsError?
}

///|
fn evaluate_crl_for_link(
  child : ParsedX509,
  issuer : ParsedX509,
  crls : Array[ParsedCrl],
  now_unix_seconds : Int64?,
  checks_remaining : Ref[Int32],
) -> CrlCheckResult {
  let mut matched_issuer = false
  let mut valid_crl_found = false
  let mut first_err : CmsError? = None
  for crl in crls {
    if crl.issuer_der != issuer.cert.subject_der {
      continue
    }
    matched_issuer = true
    if issuer.has_key_usage && (issuer.key_usage & KeyUsageCrlSign) == 0 {
      if first_err is None {
        first_err = Some(InvalidChain("issuer keyUsage forbids CRL signing"))
      }
      continue
    }
    if checks_remaining.val <= 0 {
      return {
        matched_issuer: true,
        valid_crl_found: false,
        revoked: false,
        first_err: Some(InvalidChain("certificate chain check budget exceeded")),
      }
    }
    checks_remaining.val -= 1
    match verify_crl_signature(crl, issuer) {
      Some(err) => {
        if first_err is None {
          first_err = Some(err)
        }
        continue
      }
      None => ()
    }
    if now_unix_seconds is Some(now) {
      if now < crl.this_update {
        if first_err is None {
          first_err = Some(InvalidChain("CRL is not yet valid"))
        }
        continue
      }
      if crl.next_update is Some(next) && now > next {
        if first_err is None {
          first_err = Some(InvalidChain("CRL expired"))
        }
        continue
      }
    }
    valid_crl_found = true
    if crl.revoked_serials.contains(child.cert.serial_der) {
      return {
        matched_issuer: true,
        valid_crl_found: true,
        revoked: true,
        first_err: None,
      }
    }
  }
  { matched_issuer, valid_crl_found, revoked: false, first_err }
}
