///|
/// Errors from the bounded BDF framing, authenticated payload comparison,
/// or the supplied host provider. No provider exception text is forwarded.
#derive(Eq, Debug)
pub(all) suberror SignatureError {
  InvalidDocument
  InvalidTrailer
  UnsignedDocument
  InvalidClaim
  InvalidPayload(Int32)
  DocumentMismatch(Int32)
  LimitExceeded(String)
  SigningProviderRejected
  VerificationProviderRejected(Int32)
}

///|
/// Claims and DER fingerprint of one authenticated CMS payload, in trailer order.
/// Neither this value nor the claims establish identity, date, or authority.
#derive(Eq, Debug)
pub(all) struct VerifiedSignature {
  index : Int32
  der_sha256 : String
  claims : Json?
}

///|
/// Verify every present signature of a single-file BDF (unencrypted or encrypted,
/// evaluated over stored manifest and stored part bytes without requiring
/// decryption keys). The required host function must validate an attached CMS
/// SignedData containing one signer and id-data, then return exactly its
/// authenticated embedded content; it must raise on all failures. The host
/// alone enforces signer, key, algorithm, certificate validation, and acceptance
/// policy. Without signatures or on any failure, this function does not return
/// success. It cannot detect removal of a valid final suffix of the signature
/// chain.
pub fn verify_signatures(
  input : Bytes,
  verify_cms~ : (Bytes) -> Bytes raise,
) -> Array[VerifiedSignature] raise SignatureError {
  let parsed = parse_signature_trailer(input)
  if parsed.signatures.is_empty() {
    raise UnsignedDocument
  }
  let fingerprints = document_fingerprints(parsed.body)
  let (verified, _) = verify_existing(
    parsed.signatures,
    fingerprints,
    verify_cms,
  )
  verified
}

///|
fn verify_appended_der(
  der : Bytes,
  payload : Bytes,
  index : Int32,
  verify_cms : (Bytes) -> Bytes raise,
) -> Unit raise SignatureError {
  let actual = verify_cms(der) catch {
    _ => raise VerificationProviderRejected(index)
  }
  if actual.length() == 0 || actual.length() > PayloadLimit {
    raise LimitExceeded("CMS authenticated payload bytes")
  }
  if actual != payload {
    raise DocumentMismatch(index)
  }
}

///|
fn verify_existing(
  entries : Array[Bytes],
  fingerprints : Fingerprints,
  verify_cms : (Bytes) -> Bytes raise,
) -> (Array[VerifiedSignature], Array[String]) raise SignatureError {
  let previous : Array[String] = []
  let verified : Array[VerifiedSignature] = []
  for index, der in entries {
    let payload = verify_cms(der) catch {
      _ => raise VerificationProviderRejected(index)
    }
    let claims = verify_payload(payload, index, fingerprints, previous)
    let der_sha256 = @core.sha256_hex(der)
    verified.push({ index, der_sha256, claims, })
    previous.push(der_sha256)
  }
  (verified, previous)
}

///|
/// Append an attached CMS signature to a single-file BDF (unencrypted or
/// encrypted) using a required caller-controlled signer. Keeps every original
/// BDF and preceding DER byte, and verifies both all preceding signatures and
/// the returned DER before packaging.
pub fn append_signature(
  input : Bytes,
  sign_cms~ : (Bytes) -> Bytes raise,
  verify_cms~ : (Bytes) -> Bytes raise,
  claims~ : Json? = None,
) -> Bytes raise SignatureError {
  let parsed = parse_signature_trailer(input)
  check_append_room(parsed, 1)
  let fingerprints = document_fingerprints(parsed.body)
  let claims = normalize_claims(claims)
  let (_, previous) = verify_existing(
    parsed.signatures,
    fingerprints,
    verify_cms,
  )
  let payload = make_payload(fingerprints, previous, claims)
  let der = sign_cms(payload) catch { _ => raise SigningProviderRejected }
  check_append_room(parsed, der.length())
  verify_appended_der(der, payload, parsed.signatures.length(), verify_cms)
  encode_appended(parsed, der)
}

///|
/// Verify every signature in a split-BDF `signatures.json` against
/// `manifest.json` and stored part bytes loaded via `load_part`. Works for
/// both unencrypted and encrypted split BDF documents without needing
/// decryption keys.
pub fn verify_split_signatures(
  manifest_json : Bytes,
  load_part~ : (String, Int32) -> Bytes raise,
  signatures_json : Bytes,
  verify_cms~ : (Bytes) -> Bytes raise,
) -> Array[VerifiedSignature] raise SignatureError {
  let signatures = decode_split_signatures(signatures_json)
  if signatures.is_empty() {
    raise UnsignedDocument
  }
  let fingerprints = split_fingerprints(manifest_json, load_part)
  let (verified, _) = verify_existing(signatures, fingerprints, verify_cms)
  verified
}

///|
/// Append a CMS signature onto a split-BDF `signatures.json` document (or
/// initialize one when `signatures_json` is `None`), verifying all prior
/// signatures and the newly created DER against `manifest_json` and stored part
/// bytes.
pub fn append_split_signature(
  manifest_json : Bytes,
  load_part~ : (String, Int32) -> Bytes raise,
  signatures_json~ : Bytes? = None,
  sign_cms~ : (Bytes) -> Bytes raise,
  verify_cms~ : (Bytes) -> Bytes raise,
  claims~ : Json? = None,
) -> Bytes raise SignatureError {
  let existing = match signatures_json {
    None => []
    Some(raw) => decode_split_signatures(raw)
  }
  if existing.length() >= SignatureLimit {
    raise LimitExceeded("signature count")
  }
  let mut existing_block = 0
  for s in existing {
    if 4 + s.length() > BlockLimit - existing_block {
      raise LimitExceeded("signature block bytes")
    }
    existing_block += 4 + s.length()
  }
  if existing_block > BlockLimit - 5 {
    raise LimitExceeded("signature block bytes")
  }
  let claims = normalize_claims(claims)
  let fingerprints = split_fingerprints(manifest_json, load_part)
  let (_, previous) = verify_existing(existing, fingerprints, verify_cms)
  let payload = make_payload(fingerprints, previous, claims)
  let der = sign_cms(payload) catch { _ => raise SigningProviderRejected }
  if der.length() < 1 || der.length() > DerLimit {
    raise LimitExceeded("one CMS DER output")
  }
  if 4 + der.length() > BlockLimit - existing_block {
    raise LimitExceeded("signature block bytes")
  }
  verify_appended_der(der, payload, existing.length(), verify_cms)
  existing.push(der)
  encode_split_signatures(existing)
}
