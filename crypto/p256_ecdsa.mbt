///|
fn hmac_sha256_bytes(key : Bytes, data : Bytes) -> Bytes {
  let mac = @xcrypto.hmac(@xcrypto.SHA256::new(), key, data)
  let out : Array[Byte] = []
  for b in mac {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
fn concat_bytes(parts : Array[Bytes]) -> Bytes {
  let out : Array[Byte] = []
  for part in parts {
    for b in part {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
fn p256_mod_n(value : @bigint.BigInt) -> @bigint.BigInt {
  let reduced = value % p256_n
  if reduced.compare_int(0) < 0 {
    reduced + p256_n
  } else {
    reduced
  }
}

///|
/// Return true if `public_key` is an uncompressed NIST P-256 curve point.
pub fn p256_validate_public_key(public_key : Bytes) -> Bool {
  ignore(p256_public_point(public_key) catch { _ => return false })
  true
}

///|
/// Deterministic ECDSA (RFC 6979) signature over SHA-256(message) on NIST P-256.
/// Returns big-endian 32-byte `(r, s)` scalars.
pub fn p256_ecdsa_sign(
  private_key : Bytes,
  message : Bytes,
) -> (Bytes, Bytes) raise {
  if private_key.length() != 32 {
    raise InvalidKeyWrap
  }
  let d = @bigint.BigInt::from_octets(private_key[:])
  if d.is_zero() || d.compare(p256_n) >= 0 {
    raise InvalidKeyWrap
  }
  let h1 = sha256_bytes(message)
  let z = p256_mod_n(@bigint.BigInt::from_octets(h1[:]))
  let h1_octets = z.to_octets(length=32)

  let mut v = Bytes::make(32, b'\x01')
  let mut k = Bytes::make(32, b'\x00')
  k = hmac_sha256_bytes(
    k,
    concat_bytes([v, b"\x00", private_key, h1_octets]),
  )
  v = hmac_sha256_bytes(k, v)
  k = hmac_sha256_bytes(
    k,
    concat_bytes([v, b"\x01", private_key, h1_octets]),
  )
  v = hmac_sha256_bytes(k, v)

  let generator : P256Point = {
    x: p256_gx,
    y: p256_gy,
    z: @bigint.BigInt::from_int(1),
  }
  let n_minus_2 = p256_n - @bigint.BigInt::from_int(2)
  for _ in 0..<1024 {
    v = hmac_sha256_bytes(k, v)
    let nonce = @bigint.BigInt::from_octets(v[:])
    if !nonce.is_zero() && nonce.compare(p256_n) < 0 {
      if p256_affine(p256_multiply(nonce, generator)) is Some((rx, _)) {
        let r = p256_mod_n(rx)
        if !r.is_zero() {
          let k_inv = nonce.pow(n_minus_2, modulus=p256_n)
          let s = p256_mod_n(k_inv * p256_mod_n(z + r * d))
          if !s.is_zero() {
            return (r.to_octets(length=32), s.to_octets(length=32))
          }
        }
      }
    }
    k = hmac_sha256_bytes(k, concat_bytes([v, b"\x00"]))
    v = hmac_sha256_bytes(k, v)
  }
  raise InvalidKeyWrap
}

///|
/// Verify an ECDSA P-256 / SHA-256 signature `(r, s)` against an uncompressed public key.
pub fn p256_ecdsa_verify(
  public_key : Bytes,
  message : Bytes,
  r_bytes : Bytes,
  s_bytes : Bytes,
) -> Bool {
  if r_bytes.length() == 0 ||
    r_bytes.length() > 32 ||
    s_bytes.length() == 0 ||
    s_bytes.length() > 32 {
    return false
  }
  let r = @bigint.BigInt::from_octets(r_bytes[:])
  let s = @bigint.BigInt::from_octets(s_bytes[:])
  if r.is_zero() ||
    r.compare(p256_n) >= 0 ||
    s.is_zero() ||
    s.compare(p256_n) >= 0 {
    return false
  }
  let point_q = p256_public_point(public_key) catch { _ => return false }
  let z = p256_mod_n(@bigint.BigInt::from_octets(sha256_bytes(message)[:]))
  let w = s.pow(p256_n - @bigint.BigInt::from_int(2), modulus=p256_n)
  let u1 = p256_mod_n(z * w)
  let u2 = p256_mod_n(r * w)
  let generator : P256Point = {
    x: p256_gx,
    y: p256_gy,
    z: @bigint.BigInt::from_int(1),
  }
  let combined = p256_add(p256_multiply(u1, generator), p256_multiply(u2, point_q))
  match p256_affine(combined) {
    Some((x, _)) => p256_mod_n(x) == r
    None => false
  }
}
