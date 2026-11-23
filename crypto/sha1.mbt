///|
/// Return the 20-byte SHA-1 digest of `data` (used for RFC 6960 OCSP CertID and
/// ResponderID KeyHash).
pub fn sha1_bytes(data : Bytes) -> Bytes {
  let digest = @xcrypto.sha1(data)
  let out : Array[Byte] = []
  for b in digest {
    out.push(b)
  }
  Bytes::from_array(out)
}
