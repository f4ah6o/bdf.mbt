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
/// Verify every present signature of an unencrypted single-file BDF.
/// The required host function must validate an attached CMS SignedData
/// containing one signer and id-data, then return exactly its authenticated
/// embedded content; it must raise on all failures. The host alone enforces
/// signer, key, algorithm, certificate validation, and acceptance policy.
/// Without signatures or on any failure, this function does not return success.
/// It cannot detect removal of a valid final suffix of the signature chain.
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
/// Append an attached CMS signature using a required caller-controlled signer.
/// Keep every original BDF and preceding DER byte, and verify both all preceding
/// signatures and the returned DER before packaging. Use a provider whose
/// returned payload authenticates the signatures under the caller's policy.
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
  let index = parsed.signatures.length()
  let actual = verify_cms(der) catch {
    _ => raise VerificationProviderRejected(index)
  }
  if actual.length() == 0 || actual.length() > PayloadLimit {
    raise LimitExceeded("CMS authenticated payload bytes")
  }
  if actual != payload {
    raise DocumentMismatch(index)
  }
  encode_appended(parsed, der)
}
