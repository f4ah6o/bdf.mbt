///|
const MaxCallerOcspResponses : Int32 = 32

///|
const MaxEmbeddedCmsOcspResponses : Int32 = 16

///|
const MaxOcspSingleResponses : Int32 = 64

///|
const MaxOcspEmbeddedCerts : Int32 = 8

///|
priv enum OcspHashAlg {
  HashSha1
  HashSha256
}

///|
priv enum OcspResponderId {
  ByName(Bytes)
  ByKey(Bytes)
}

///|
priv enum OcspCertStatus {
  OcspGood
  OcspRevoked
  OcspUnknown
}

///|
priv struct OcspSingleResponse {
  hash_alg : OcspHashAlg
  issuer_name_hash : Bytes
  issuer_key_hash : Bytes
  serial_der : Bytes
  status : OcspCertStatus
  this_update : Int64
  next_update : Int64?
}

///|
priv struct ParsedOcspResponse {
  der : Bytes
  tbs_raw : Bytes
  responder_id : OcspResponderId
  produced_at : Int64
  responses : Array[OcspSingleResponse]
  sig_alg : CmsSigAlg
  signature_value : Bytes
  certs : Array[ParsedX509]
}

///|
priv struct OcspCheckResult {
  matched_cert : Bool
  valid_good_found : Bool
  revoked : Bool
  first_err : CmsError?
}

///|
fn ocsp_hash_len(alg : OcspHashAlg) -> Int32 {
  match alg {
    HashSha1 => 20
    HashSha256 => 32
  }
}

///|
fn parse_ocsp_hash_alg(
  elem : DerElement,
  depth : Int32,
) -> OcspHashAlg raise CmsError {
  let parts = der_expect_sequence(elem, depth, "OCSP hashAlgorithm") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if parts.is_empty() || parts.length() > 2 {
    raise InvalidChain("invalid OCSP hashAlgorithm length")
  }
  if parts.length() == 2 &&
    (parts[1].tag != b'\x05' || parts[1].value.length() != 0) {
    raise UnsupportedAlgorithm("OCSP hashAlgorithm parameters must be NULL")
  }
  let oid = der_read_oid(parts[0]) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if oid == oid_sha1[:] {
    HashSha1
  } else if oid == oid_sha256[:] {
    HashSha256
  } else {
    raise UnsupportedAlgorithm("unsupported OCSP CertID hashAlgorithm")
  }
}

///|
fn parse_ocsp_extensions(
  ext_wrap : DerElement,
  depth : Int32,
  label : String,
  allowed_oids : Array[Bytes],
  allow_critical_known : Bool,
) -> Unit raise CmsError {
  let wrap = der_read_children(ext_wrap.value, depth) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if wrap.length() != 1 {
    raise InvalidChain("invalid " + label + " wrapper")
  }
  let exts = der_expect_sequence(wrap[0], depth + 1, label) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if exts.is_empty() {
    raise InvalidChain(label + " cannot be empty")
  }
  if exts.length() > 64 {
    raise InvalidChain("too many " + label)
  }
  let seen_oids : Array[Bytes] = []
  for ext in exts {
    let fields = der_expect_sequence(ext, depth + 2, label + " entry") catch {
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
        raise InvalidChain("non-minimal OCSP Extension.critical DEFAULT FALSE")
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
      if !allow_critical_known || !allowed_oids.contains(extn_id) {
        raise InvalidChain("unsupported critical " + label + " extension")
      }
    }
  }
}

///|
fn parse_ocsp_single_response(
  elem : DerElement,
  depth : Int32,
) -> OcspSingleResponse raise CmsError {
  let parts = der_expect_sequence(elem, depth, "SingleResponse") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if parts.length() < 3 || parts.length() > 5 {
    raise InvalidChain("invalid SingleResponse element count")
  }
  let cert_id = der_expect_sequence(parts[0], depth + 1, "CertID") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if cert_id.length() != 4 {
    raise InvalidChain("OCSP CertID must have 4 elements")
  }
  let hash_alg = parse_ocsp_hash_alg(cert_id[0], depth + 2)
  let expected_len = ocsp_hash_len(hash_alg)
  let issuer_name_hash = (der_read_octet_string(cert_id[1]) catch {
    err => raise InvalidChain(cms_error_message(err))
  }).to_owned()
  let issuer_key_hash = (der_read_octet_string(cert_id[2]) catch {
    err => raise InvalidChain(cms_error_message(err))
  }).to_owned()
  if issuer_name_hash.length() != expected_len ||
    issuer_key_hash.length() != expected_len {
    raise InvalidChain("OCSP CertID hash length mismatch")
  }
  ignore(
    der_read_nonneg_integer(cert_id[3]) catch {
      err => raise InvalidChain(cms_error_message(err))
    },
  )
  let serial_der = cert_id[3].raw.to_owned()
  let status = match parts[1].tag {
    b'\x80' => {
      if parts[1].value.length() != 0 {
        raise InvalidChain("invalid OCSP CertStatus.good")
      }
      OcspGood
    }
    b'\xa1' => {
      let rev_parts = der_read_children(parts[1].value, depth + 1) catch {
        err => raise InvalidChain(cms_error_message(err))
      }
      if rev_parts.length() < 1 || rev_parts.length() > 2 {
        raise InvalidChain("invalid OCSP RevokedInfo")
      }
      ignore(der_read_generalized_time_utc(rev_parts[0]))
      if rev_parts.length() == 2 {
        if rev_parts[1].tag != b'\xa0' {
          raise InvalidChain("invalid OCSP RevokedInfo revocationReason")
        }
        let reason_children = der_read_children(
          rev_parts[1].value,
          depth + 2,
        ) catch {
          err => raise InvalidChain(cms_error_message(err))
        }
        if reason_children.length() != 1 {
          raise InvalidChain("invalid OCSP CRLReason wrapper")
        }
        let reason = der_read_enumerated(reason_children[0]) catch {
          err => raise InvalidChain(cms_error_message(err))
        }
        if reason < 0 || reason > 10 || reason == 7 {
          raise InvalidChain("invalid OCSP CRLReason code")
        }
      }
      OcspRevoked
    }
    b'\x82' => {
      if parts[1].value.length() != 0 {
        raise InvalidChain("invalid OCSP CertStatus.unknown")
      }
      OcspUnknown
    }
    _ => raise InvalidChain("invalid OCSP CertStatus choice")
  }
  let this_update = der_read_generalized_time_utc(parts[2])
  let mut idx = 3
  let mut next_update : Int64? = None
  if idx < parts.length() && parts[idx].tag == b'\xa0' {
    let wrap = der_read_children(parts[idx].value, depth + 1) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if wrap.length() != 1 {
      raise InvalidChain("invalid OCSP nextUpdate wrapper")
    }
    let next = der_read_generalized_time_utc(wrap[0])
    if next < this_update {
      raise InvalidChain("OCSP nextUpdate precedes thisUpdate")
    }
    next_update = Some(next)
    idx += 1
  }
  if idx < parts.length() && parts[idx].tag == b'\xa1' {
    parse_ocsp_extensions(
      parts[idx],
      depth + 1,
      "singleExtensions",
      [
        oid_ocsp_archive_cutoff,
        oid_ocsp_extended_revoke,
        oid_crl_reason,
        oid_invalidity_date,
      ],
      false,
    )
    idx += 1
  }
  if idx != parts.length() {
    raise InvalidChain("unexpected trailing element in OCSP SingleResponse")
  }
  {
    hash_alg,
    issuer_name_hash,
    issuer_key_hash,
    serial_der,
    status,
    this_update,
    next_update,
  }
}

///|
fn parse_basic_ocsp_response_inner(
  basic_der : Bytes,
  source_der : Bytes,
  allow_only_p256 : Bool,
) -> ParsedOcspResponse raise CmsError {
  let root = der_parse_exact(basic_der) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  let top = der_expect_sequence(root, 1, "BasicOCSPResponse") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if top.length() < 3 || top.length() > 4 {
    raise InvalidChain("BasicOCSPResponse must have 3 or 4 elements")
  }
  let tbs = der_expect_sequence(top[0], 2, "ResponseData") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  let mut idx = 0
  if idx < tbs.length() && tbs[idx].tag == b'\xa0' {
    let ver_wrap = der_read_children(tbs[idx].value, 3) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if ver_wrap.length() != 1 {
      raise InvalidChain("invalid OCSP ResponseData version wrapper")
    }
    let ver = der_read_small_int(ver_wrap[0]) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if ver == 0 {
      raise InvalidChain("non-minimal OCSP ResponseData version DEFAULT v1")
    } else {
      raise InvalidChain("unsupported OCSP ResponseData version")
    }
  }
  if idx + 3 > tbs.length() {
    raise InvalidChain("incomplete OCSP ResponseData")
  }
  let responder_id = match tbs[idx].tag {
    b'\xa1' => {
      let wrap = der_read_children(tbs[idx].value, 3) catch {
        err => raise InvalidChain(cms_error_message(err))
      }
      if wrap.length() != 1 {
        raise InvalidChain("invalid OCSP ResponderID.byName wrapper")
      }
      ignore(
        der_expect_sequence(wrap[0], 4, "OCSP ResponderID Name") catch {
          err => raise InvalidChain(cms_error_message(err))
        },
      )
      ByName(wrap[0].raw.to_owned())
    }
    b'\xa2' => {
      let wrap = der_read_children(tbs[idx].value, 3) catch {
        err => raise InvalidChain(cms_error_message(err))
      }
      if wrap.length() != 1 {
        raise InvalidChain("invalid OCSP ResponderID.byKey wrapper")
      }
      let key_hash = (der_read_octet_string(wrap[0]) catch {
        err => raise InvalidChain(cms_error_message(err))
      }).to_owned()
      if key_hash.length() != 20 {
        raise InvalidChain("OCSP ResponderID.byKey must be 20 bytes")
      }
      ByKey(key_hash)
    }
    _ => raise InvalidChain("invalid OCSP ResponderID choice")
  }
  let produced_at = der_read_generalized_time_utc(tbs[idx + 1])
  let resp_elems = der_expect_sequence(tbs[idx + 2], 3, "OCSP responses") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if resp_elems.is_empty() {
    raise InvalidChain("OCSP responses list cannot be empty")
  }
  if resp_elems.length() > MaxOcspSingleResponses {
    raise InvalidChain("too many OCSP SingleResponse entries")
  }
  let responses : Array[OcspSingleResponse] = []
  for sr_elem in resp_elems {
    responses.push(parse_ocsp_single_response(sr_elem, 4))
  }
  idx += 3
  if idx < tbs.length() && tbs[idx].tag == b'\xa1' {
    parse_ocsp_extensions(
      tbs[idx],
      3,
      "responseExtensions",
      [oid_ocsp_nonce, oid_ocsp_extended_revoke],
      false,
    )
    idx += 1
  }
  if idx != tbs.length() {
    raise InvalidChain("unexpected trailing element in OCSP ResponseData")
  }
  let sig_alg = parse_sig_alg_ident(top[1], 2, "OCSP signatureAlgorithm") catch {
    UnsupportedAlgorithm(msg) => raise UnsupportedAlgorithm(msg)
    err => raise InvalidChain(cms_error_message(err))
  }
  if allow_only_p256 && !(sig_alg is EcdsaSha256) {
    raise UnsupportedAlgorithm(
      "OCSP response must be signed with ecdsa-with-SHA256",
    )
  }
  if top[2].tag != b'\x03' {
    raise InvalidChain("OCSP signature must be BIT STRING")
  }
  validate_bit_string_value(top[2].value, "OCSP signature") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if top[2].value.length() < 2 || top[2].value[0] != b'\x00' {
    raise InvalidChain("invalid OCSP signature BIT STRING")
  }
  let sig_bytes = top[2].value[1:].to_owned()
  if sig_alg is EcdsaSha256 {
    ignore(
      decode_ecdsa_sig_value(sig_bytes) catch {
        _ => raise InvalidChain("invalid OCSP ECDSA signature")
      },
    )
  } else if sig_alg is Ed25519 && sig_bytes.length() != 64 {
    raise InvalidChain("invalid OCSP Ed25519 signature length")
  }
  let certs : Array[ParsedX509] = []
  if top.length() == 4 {
    if top[3].tag != b'\xa0' {
      raise InvalidChain("unexpected fourth element in BasicOCSPResponse")
    }
    let cert_wrap = der_read_children(top[3].value, 2) catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if cert_wrap.length() != 1 {
      raise InvalidChain("invalid OCSP certs wrapper")
    }
    let cert_elems = der_expect_sequence(cert_wrap[0], 3, "OCSP certs") catch {
      err => raise InvalidChain(cms_error_message(err))
    }
    if cert_elems.is_empty() {
      raise InvalidChain("OCSP certs field cannot be empty")
    }
    if cert_elems.length() > MaxOcspEmbeddedCerts {
      raise InvalidChain("too many certificates in OCSP response")
    }
    for cert_elem in cert_elems {
      let parsed_cert = try {
        let c = parse_x509_detailed(cert_elem.raw.to_owned())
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
        certs.push(c)
      }
    }
  }
  {
    der: source_der,
    tbs_raw: top[0].raw.to_owned(),
    responder_id,
    produced_at,
    responses,
    sig_alg,
    signature_value: top[2].value.to_owned(),
    certs,
  }
}

///|
fn parse_ocsp_response(
  ocsp_der : Bytes,
  allow_only_p256~ : Bool = false,
) -> ParsedOcspResponse raise CmsError {
  let root = der_parse_exact(ocsp_der) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  let top = der_expect_sequence(root, 1, "OCSPResponse") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if top.is_empty() || top.length() > 2 {
    raise InvalidChain("OCSPResponse must have 1 or 2 elements")
  }
  let status = der_read_enumerated(top[0]) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if status < 0 || status > 6 || status == 4 {
    raise InvalidChain("invalid OCSPResponseStatus")
  }
  if status != 0 {
    if top.length() != 1 {
      raise InvalidChain("non-successful OCSPResponse must not carry responseBytes")
    }
    raise InvalidChain("OCSP response status is not successful")
  }
  if top.length() != 2 || top[1].tag != b'\xa0' {
    raise InvalidChain("successful OCSPResponse missing responseBytes")
  }
  let wrap = der_read_children(top[1].value, 2) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if wrap.length() != 1 {
    raise InvalidChain("invalid OCSP responseBytes wrapper")
  }
  let resp_bytes = der_expect_sequence(wrap[0], 3, "ResponseBytes") catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if resp_bytes.length() != 2 {
    raise InvalidChain("ResponseBytes must have 2 elements")
  }
  let resp_type = der_read_oid(resp_bytes[0]) catch {
    err => raise InvalidChain(cms_error_message(err))
  }
  if resp_type != oid_ocsp_basic[:] {
    raise UnsupportedAlgorithm("unsupported OCSP responseType")
  }
  let inner = (der_read_octet_string(resp_bytes[1]) catch {
    err => raise InvalidChain(cms_error_message(err))
  }).to_owned()
  parse_basic_ocsp_response_inner(inner, ocsp_der, allow_only_p256)
}

///|
fn parse_basic_ocsp_response(
  basic_der : Bytes,
  allow_only_p256~ : Bool = false,
) -> ParsedOcspResponse raise CmsError {
  parse_basic_ocsp_response_inner(basic_der, basic_der, allow_only_p256)
}

///|
fn ocsp_responder_id_matches(
  resp_id : OcspResponderId,
  cert : ParsedX509,
) -> Bool {
  match resp_id {
    ByName(name) => name == cert.cert.subject_der
    ByKey(hash) => hash == @crypto.sha1_bytes(cert.spki_key_bytes)
  }
}

///|
fn verify_ocsp_signature(
  resp : ParsedOcspResponse,
  signer : ParsedX509,
  checks_remaining : Ref[Int32],
) -> CmsError? {
  if !key_matches_sig_alg(signer.cert.public_key, resp.sig_alg) {
    return Some(
      InvalidChain("OCSP signatureAlgorithm does not match responder key"),
    )
  }
  if checks_remaining.val <= 0 {
    return Some(InvalidChain("certificate chain check budget exceeded"))
  }
  checks_remaining.val -= 1
  let sig_bytes = resp.signature_value[1:].to_owned()
  if !verify_signature_for_key(
      signer.cert.public_key,
      resp.sig_alg,
      resp.tbs_raw,
      sig_bytes,
    ) {
    return Some(InvalidChain("OCSP response signature verification failed"))
  }
  None
}

///|
fn authorize_ocsp_responder(
  resp : ParsedOcspResponse,
  issuer : ParsedX509,
  anchors : Array[ParsedX509],
  untrusted_pool : Array[ParsedX509],
  crls : Array[ParsedCrl],
  now_unix_seconds : Int64?,
  require_crl_for_delegated : Bool,
  checks_remaining : Ref[Int32],
) -> CmsError? {
  let mut first_err : CmsError? = None
  let record = (err : CmsError) => if first_err is None { first_err = Some(err) }

  // Case A: Direct CA responder.
  if ocsp_responder_id_matches(resp.responder_id, issuer) {
    if resp.produced_at < issuer.not_before || resp.produced_at > issuer.not_after {
      record(InvalidChain("OCSP producedAt outside issuer validity"))
    } else {
      match verify_ocsp_signature(resp, issuer, checks_remaining) {
        None => return None
        Some(err) => record(err)
      }
    }
  }

  // Case B: Delegated OCSP responder directly issued by `issuer`.
  let candidates : Array[ParsedX509] = []
  let seen_ders : Array[Bytes] = [issuer.cert.der]
  let push_unique = (pool : Array[ParsedX509]) => for c in pool {
    if !seen_ders.contains(c.cert.der) {
      seen_ders.push(c.cert.der)
      candidates.push(c)
    }
  }
  push_unique(resp.certs)
  push_unique(untrusted_pool)
  push_unique(anchors)

  for cand in candidates {
    if cand.cert.issuer_der != issuer.cert.subject_der ||
      !ocsp_responder_id_matches(resp.responder_id, cand) {
      continue
    }
    if cand.has_unknown_critical_ext {
      record(
        InvalidChain("unknown critical extension in OCSP responder certificate"),
      )
      continue
    }
    if cand.is_ca {
      record(InvalidChain("delegated OCSP responder certificate cannot be a CA"))
      continue
    }
    if !cand.has_ext_key_usage ||
      !cand.ext_key_usage.contains(oid_eku_ocsp_signing) {
      record(
        InvalidChain(
          "delegated OCSP responder lacks id-kp-OCSPSigning extendedKeyUsage",
        ),
      )
      continue
    }
    if cand.has_key_usage &&
      (cand.key_usage & (KeyUsageDigitalSignature | KeyUsageContentCommitment)) ==
      0 {
      record(InvalidChain("delegated OCSP responder keyUsage forbids signing"))
      continue
    }
    if check_cert_time(cand, now_unix_seconds) is Some(err) {
      record(err)
      continue
    }
    if resp.produced_at < cand.not_before || resp.produced_at > cand.not_after {
      record(
        InvalidChain("OCSP producedAt outside responder certificate validity"),
      )
      continue
    }
    if checks_remaining.val <= 0 {
      return Some(InvalidChain("certificate chain check budget exceeded"))
    }
    checks_remaining.val -= 1
    match verify_cert_signature(cand, issuer) {
      Some(err) => {
        record(err)
        continue
      }
      None => ()
    }
    if !cand.has_ocsp_nocheck {
      let crl_res = evaluate_crl_for_link(
        cand, issuer, crls, now_unix_seconds, checks_remaining,
      )
      if crl_res.revoked {
        record(InvalidChain("delegated OCSP responder certificate is revoked"))
        continue
      }
      if crl_res.matched_issuer && !crl_res.valid_crl_found {
        record(
          match crl_res.first_err {
            Some(err) => err
            None => InvalidChain("delegated OCSP responder CRL check failed")
          },
        )
        continue
      }
      if require_crl_for_delegated && !crl_res.valid_crl_found {
        record(
          InvalidChain(
            "delegated OCSP responder lacks ocsp-nocheck and no valid CRL covers it",
          ),
        )
        continue
      }
    }
    match verify_ocsp_signature(resp, cand, checks_remaining) {
      None => return None
      Some(err) => record(err)
    }
  }

  match first_err {
    Some(err) => Some(err)
    None => Some(InvalidChain("untrusted OCSP responder"))
  }
}

///|
fn ocsp_exceeds_max_age(
  now : Int64,
  this_update : Int64,
  max_age : Int64,
) -> Bool {
  if this_update < 0L && now > 9223372036854775807L + this_update {
    true
  } else {
    now - this_update > max_age
  }
}

///|
fn evaluate_ocsp_for_link(
  child : ParsedX509,
  issuer : ParsedX509,
  ocsps : Array[ParsedOcspResponse],
  anchors : Array[ParsedX509],
  untrusted_pool : Array[ParsedX509],
  crls : Array[ParsedCrl],
  now_unix_seconds : Int64?,
  max_ocsp_age_seconds : Int64?,
  require_crl_for_delegated : Bool,
  checks_remaining : Ref[Int32],
) -> OcspCheckResult {
  let mut matched_cert = false
  let mut valid_good_found = false
  let mut first_err : CmsError? = None
  let record_err = (err : CmsError) => if first_err is None {
    first_err = Some(err)
  }
  let name_sha1 = @crypto.sha1_bytes(issuer.cert.subject_der)
  let key_sha1 = @crypto.sha1_bytes(issuer.spki_key_bytes)
  let name_sha256 = @crypto.sha256_bytes(issuer.cert.subject_der)
  let key_sha256 = @crypto.sha256_bytes(issuer.spki_key_bytes)

  for resp in ocsps {
    let matches : Array[OcspSingleResponse] = []
    for sr in resp.responses {
      if sr.serial_der != child.cert.serial_der {
        continue
      }
      let (expected_name, expected_key) = match sr.hash_alg {
        HashSha1 => (name_sha1, key_sha1)
        HashSha256 => (name_sha256, key_sha256)
      }
      if sr.issuer_name_hash == expected_name &&
        sr.issuer_key_hash == expected_key {
        matches.push(sr)
      }
    }
    if matches.is_empty() {
      continue
    }
    matched_cert = true
    match
      authorize_ocsp_responder(
        resp, issuer, anchors, untrusted_pool, crls, now_unix_seconds,
        require_crl_for_delegated, checks_remaining,
      ) {
      Some(err) => {
        record_err(err)
        continue
      }
      None => ()
    }
    let mut resp_has_good_match = false
    let mut resp_has_invalid_match = false
    for sr in matches {
      if now_unix_seconds is Some(now) {
        if now < sr.this_update {
          resp_has_invalid_match = true
          record_err(InvalidChain("OCSP response is not yet valid"))
          continue
        }
        if sr.next_update is Some(next) && now > next {
          resp_has_invalid_match = true
          record_err(InvalidChain("OCSP response expired"))
          continue
        }
        if max_ocsp_age_seconds is Some(max_age) &&
          ocsp_exceeds_max_age(now, sr.this_update, max_age) {
          resp_has_invalid_match = true
          record_err(InvalidChain("OCSP response exceeds max_ocsp_age_seconds"))
          continue
        }
      }
      match sr.status {
        OcspRevoked =>
          return {
            matched_cert: true,
            valid_good_found: false,
            revoked: true,
            first_err: Some(CertificateRevoked),
          }
        OcspUnknown => {
          resp_has_invalid_match = true
          record_err(InvalidChain("OCSP certificate status is unknown"))
        }
        OcspGood =>
          if now_unix_seconds is Some(_) &&
            sr.next_update is None &&
            max_ocsp_age_seconds is None {
            resp_has_invalid_match = true
            record_err(
              InvalidChain(
                "OCSP good response without nextUpdate requires max_ocsp_age_seconds",
              ),
            )
          } else {
            resp_has_good_match = true
          }
      }
    }
    if resp_has_good_match && !resp_has_invalid_match {
      valid_good_found = true
    }
  }
  { matched_cert, valid_good_found, revoked: false, first_err }
}
