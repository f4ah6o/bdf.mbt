///|
const RsaMinModulusBits : Int32 = 2048

///|
const RsaMaxModulusBits : Int32 = 4096

///|
const RsaMaxExponentBytes : Int32 = 8

///|
// RFC 8017 Section 9.2 SHA-256 DigestInfo DER prefix (ASN.1 DigestInfo header).
let rsa_sha256_digest_info_prefix : Bytes = b"\x30\x31\x30\x0d\x06\x09\x60\x86\x48\x01\x65\x03\x04\x02\x01\x05\x00\x04\x20"

///|
fn strip_leading_zeros(bytes : Bytes) -> Bytes {
  let mut start = 0
  while start < bytes.length() && bytes[start] == b'\x00' {
    start += 1
  }
  if start >= bytes.length() {
    b""
  } else {
    bytes[start:].to_owned()
  }
}

///|
fn rsa_modulus_info(n_bytes : Bytes) -> (@bigint.BigInt, Int32)? {
  let stripped = strip_leading_zeros(n_bytes)
  if stripped.is_empty() {
    return None
  }
  let top = stripped[0].to_int()
  let mut top_bits = 0
  let mut v = top
  while v > 0 {
    top_bits += 1
    v = v >> 1
  }
  let bit_len = (stripped.length() - 1) * 8 + top_bits
  if bit_len < RsaMinModulusBits || bit_len > RsaMaxModulusBits {
    return None
  }
  if (stripped[stripped.length() - 1].to_int() & 1) == 0 {
    return None
  }
  let n = @bigint.BigInt::from_octets(stripped[:])
  let k = (bit_len + 7) / 8
  Some((n, k))
}

///|
fn rsa_validate_exponent(
  e_bytes : Bytes,
  n : @bigint.BigInt,
) -> @bigint.BigInt? {
  let stripped = strip_leading_zeros(e_bytes)
  if stripped.is_empty() || stripped.length() > RsaMaxExponentBytes {
    return None
  }
  if (stripped[stripped.length() - 1].to_int() & 1) == 0 {
    return None
  }
  let e = @bigint.BigInt::from_octets(stripped[:])
  if e.compare_int(3) < 0 || e.compare(n) >= 0 {
    return None
  }
  Some(e)
}

///|
fn rsa_emsa_pkcs1v15_sha256(k : Int32, message : Bytes) -> Bytes {
  let digest = sha256_bytes(message)
  let t_len = rsa_sha256_digest_info_prefix.length() + digest.length()
  let ps_len = k - t_len - 3
  let block : Array[Byte] = [b'\x00', b'\x01']
  for _ in 0..<ps_len {
    block.push(b'\xff')
  }
  block.push(b'\x00')
  for b in rsa_sha256_digest_info_prefix {
    block.push(b)
  }
  for b in digest {
    block.push(b)
  }
  Bytes::from_array(block)
}

///|
/// Return true if RSA modulus `n` (2048..4096-bit odd) and public exponent `e`
/// (odd, >= 3, <= 64-bit, < n) form a valid RSASSA-PKCS1-v1_5 public key.
pub fn rsa_validate_public_key(n : Bytes, e : Bytes) -> Bool {
  match rsa_modulus_info(n) {
    Some((mod_n, _)) => rsa_validate_exponent(e, mod_n) is Some(_)
    None => false
  }
}

///|
/// Verify an RSASSA-PKCS1-v1_5 SHA-256 signature against RSA public key `(n, e)`.
pub fn rsa_pkcs1v15_sha256_verify(
  n : Bytes,
  e : Bytes,
  message : Bytes,
  signature : Bytes,
) -> Bool {
  guard rsa_modulus_info(n) is Some((mod_n, k)) else { return false }
  guard rsa_validate_exponent(e, mod_n) is Some(exp_e) else { return false }
  if signature.length() != k {
    return false
  }
  let s = @bigint.BigInt::from_octets(signature[:])
  if s.compare(mod_n) >= 0 {
    return false
  }
  let em = s.pow(exp_e, modulus=mod_n).to_octets(length=k)
  em == rsa_emsa_pkcs1v15_sha256(k, message)
}

///|
/// Sign `message` using RSASSA-PKCS1-v1_5 SHA-256 with modulus `n` and private
/// exponent `d`.
pub fn rsa_pkcs1v15_sha256_sign(
  n : Bytes,
  d : Bytes,
  message : Bytes,
) -> Bytes raise {
  guard rsa_modulus_info(n) is Some((mod_n, k)) else { raise InvalidKeyWrap }
  let d_stripped = strip_leading_zeros(d)
  if d_stripped.is_empty() {
    raise InvalidKeyWrap
  }
  let exp_d = @bigint.BigInt::from_octets(d_stripped[:])
  if exp_d.compare_int(1) <= 0 || exp_d.compare(mod_n) >= 0 {
    raise InvalidKeyWrap
  }
  let em = rsa_emsa_pkcs1v15_sha256(k, message)
  let m = @bigint.BigInt::from_octets(em[:])
  m.pow(exp_d, modulus=mod_n).to_octets(length=k)
}

///|
/// Sign `message` using RSASSA-PKCS1-v1_5 SHA-256 via Garner's CRT algorithm,
/// self-verifying the signature against `(n, e)` before returning.
pub fn rsa_pkcs1v15_sha256_sign_crt(
  n : Bytes,
  e : Bytes,
  p : Bytes,
  q : Bytes,
  dp : Bytes,
  dq : Bytes,
  qinv : Bytes,
  message : Bytes,
) -> Bytes raise {
  guard rsa_modulus_info(n) is Some((mod_n, k)) else { raise InvalidKeyWrap }
  guard rsa_validate_exponent(e, mod_n) is Some(exp_e) else {
    raise InvalidKeyWrap
  }
  let p_s = strip_leading_zeros(p)
  let q_s = strip_leading_zeros(q)
  let dp_s = strip_leading_zeros(dp)
  let dq_s = strip_leading_zeros(dq)
  let qinv_s = strip_leading_zeros(qinv)
  if p_s.is_empty() ||
    q_s.is_empty() ||
    dp_s.is_empty() ||
    dq_s.is_empty() ||
    qinv_s.is_empty() {
    raise InvalidKeyWrap
  }
  let p_int = @bigint.BigInt::from_octets(p_s[:])
  let q_int = @bigint.BigInt::from_octets(q_s[:])
  let dp_int = @bigint.BigInt::from_octets(dp_s[:])
  let dq_int = @bigint.BigInt::from_octets(dq_s[:])
  let qinv_int = @bigint.BigInt::from_octets(qinv_s[:])
  if p_int.compare_int(1) <= 0 ||
    q_int.compare_int(1) <= 0 ||
    p_int * q_int != mod_n ||
    dp_int.compare_int(0) <= 0 ||
    dp_int.compare(p_int) >= 0 ||
    dq_int.compare_int(0) <= 0 ||
    dq_int.compare(q_int) >= 0 ||
    qinv_int.compare_int(0) <= 0 ||
    qinv_int.compare(p_int) >= 0 {
    raise InvalidKeyWrap
  }
  let em = rsa_emsa_pkcs1v15_sha256(k, message)
  let m = @bigint.BigInt::from_octets(em[:])
  let s1 = (m % p_int).pow(dp_int, modulus=p_int)
  let s2 = (m % q_int).pow(dq_int, modulus=q_int)
  let mut diff = (s1 - s2) % p_int
  if diff.compare_int(0) < 0 {
    diff = diff + p_int
  }
  let h = (qinv_int * diff) % p_int
  let s = s2 + q_int * h
  if s.compare(mod_n) >= 0 || s.pow(exp_e, modulus=mod_n) != m {
    raise InvalidKeyWrap
  }
  s.to_octets(length=k)
}
