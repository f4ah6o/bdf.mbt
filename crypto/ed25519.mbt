///|
let ed_p : @bigint.BigInt = @bigint.BigInt::from_octets(
  b"\x7f\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xed",
)

///|
let ed_l : @bigint.BigInt = @bigint.BigInt::from_octets(
  b"\x10\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x14\xde\xf9\xde\xa2\xf7\x9c\xd6\x58\x12\x63\x1a\x5c\xf5\xd3\xed",
)

///|
let ed_d : @bigint.BigInt = @bigint.BigInt::from_octets(
  b"\x52\x03\x6c\xee\x2b\x6f\xfe\x73\x8c\xc7\x40\x79\x77\x79\xe8\x98\x00\x70\x0a\x4d\x41\x41\xd8\xab\x75\xeb\x4d\xca\x13\x59\x78\xa3",
)

///|
let ed_2d : @bigint.BigInt = @bigint.BigInt::from_octets(
  b"\x24\x06\xd9\xdc\x56\xdf\xfc\xe7\x19\x8e\x80\xf2\xee\xf3\xd1\x30\x00\xe0\x14\x9a\x82\x83\xb1\x56\xeb\xd6\x9b\x94\x26\xb2\xf1\x59",
)

///|
let ed_i : @bigint.BigInt = @bigint.BigInt::from_octets(
  b"\x2b\x83\x24\x80\x4f\xc1\xdf\x0b\x2b\x4d\x00\x99\x3d\xfb\xd7\xa7\x2f\x43\x18\x06\xad\x2f\xe4\x78\xc4\xee\x1b\x27\x4a\x0e\xa0\xb0",
)

///|
let ed_bx : @bigint.BigInt = @bigint.BigInt::from_octets(
  b"\x21\x69\x36\xd3\xcd\x6e\x53\xfe\xc0\xa4\xe2\x31\xfd\xd6\xdc\x5c\x69\x2c\xc7\x60\x95\x25\xa7\xb2\xc9\x56\x2d\x60\x8f\x25\xd5\x1a",
)

///|
let ed_by : @bigint.BigInt = @bigint.BigInt::from_octets(
  b"\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x66\x58",
)

///|
let ed_p_minus_5_div_8 : @bigint.BigInt = @bigint.BigInt::from_octets(
  b"\x0f\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xfd",
)

///|
/// Return the 64-byte SHA-512 digest of `data`.
pub fn sha512_bytes(data : Bytes) -> Bytes {
  let digest = @xcrypto.sha512(data)
  let out : Array[Byte] = []
  for b in digest {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
fn ed_mod(value : @bigint.BigInt) -> @bigint.BigInt {
  let res = value % ed_p
  if res.compare_int(0) < 0 {
    res + ed_p
  } else {
    res
  }
}

///|
fn ed_add(a : @bigint.BigInt, b : @bigint.BigInt) -> @bigint.BigInt {
  ed_mod(a + b)
}

///|
fn ed_sub(a : @bigint.BigInt, b : @bigint.BigInt) -> @bigint.BigInt {
  ed_mod(a - b)
}

///|
fn ed_mul(a : @bigint.BigInt, b : @bigint.BigInt) -> @bigint.BigInt {
  ed_mod(a * b)
}

///|
fn ed_sq(a : @bigint.BigInt) -> @bigint.BigInt {
  ed_mod(a * a)
}

///|
fn ed_inv(a : @bigint.BigInt) -> @bigint.BigInt {
  a.pow(ed_p - @bigint.BigInt::from_int(2), modulus=ed_p)
}

///|
priv struct EdPoint {
  x : @bigint.BigInt
  y : @bigint.BigInt
  z : @bigint.BigInt
  t : @bigint.BigInt
}

///|
fn ed_identity() -> EdPoint {
  {
    x: @bigint.BigInt::from_int(0),
    y: @bigint.BigInt::from_int(1),
    z: @bigint.BigInt::from_int(1),
    t: @bigint.BigInt::from_int(0),
  }
}

///|
fn ed_base_point() -> EdPoint {
  {
    x: ed_bx,
    y: ed_by,
    z: @bigint.BigInt::from_int(1),
    t: ed_mul(ed_bx, ed_by),
  }
}

///|
// Unified extended twisted Edwards addition for a = -1 (RFC 8032 Section 5.1.4).
fn ed_point_add(p1 : EdPoint, p2 : EdPoint) -> EdPoint {
  let a = ed_mul(ed_sub(p1.y, p1.x), ed_sub(p2.y, p2.x))
  let b = ed_mul(ed_add(p1.y, p1.x), ed_add(p2.y, p2.x))
  let c = ed_mul(ed_mul(p1.t, ed_2d), p2.t)
  let d = ed_mul(ed_mul(p1.z, @bigint.BigInt::from_int(2)), p2.z)
  let e = ed_sub(b, a)
  let f = ed_sub(d, c)
  let g = ed_add(d, c)
  let h = ed_add(b, a)
  { x: ed_mul(e, f), y: ed_mul(g, h), z: ed_mul(f, g), t: ed_mul(e, h) }
}

///|
fn ed_scalarmult(scalar : @bigint.BigInt, pt : EdPoint) -> EdPoint {
  let mut res = ed_identity()
  let mut addend = pt
  let mut k = scalar
  let two = @bigint.BigInt::from_int(2)
  while !k.is_zero() {
    if (k % two).compare_int(1) == 0 {
      res = ed_point_add(res, addend)
    }
    addend = ed_point_add(addend, addend)
    k = k / two
  }
  res
}

///|
fn ed_le_to_bigint(bytes : BytesView) -> @bigint.BigInt {
  let be : Array[Byte] = Array::make(bytes.length(), b'\x00')
  let len = bytes.length()
  for i in 0..<len {
    be[len - 1 - i] = bytes[i]
  }
  @bigint.BigInt::from_octets(Bytes::from_array(be)[:])
}

///|
fn ed_bigint_to_le(value : @bigint.BigInt) -> Array[Byte] {
  let be = value.to_octets(length=32)
  let le : Array[Byte] = Array::make(32, b'\x00')
  for i in 0..<32 {
    le[i] = be[31 - i]
  }
  le
}

///|
fn ed_point_encode(pt : EdPoint) -> Bytes {
  let z_inv = ed_inv(pt.z)
  let x = ed_mul(pt.x, z_inv)
  let y = ed_mul(pt.y, z_inv)
  let out = ed_bigint_to_le(y)
  if (x % @bigint.BigInt::from_int(2)).compare_int(1) == 0 {
    out[31] = (out[31].to_int() | 0x80).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn ed_point_decode(encoded : BytesView) -> EdPoint? {
  if encoded.length() != 32 {
    return None
  }
  let x_sign = (encoded[31].to_int() >> 7) & 1
  let y_le : Array[Byte] = Array::make(32, b'\x00')
  for i in 0..<32 {
    y_le[i] = encoded[i]
  }
  y_le[31] = (y_le[31].to_int() & 0x7f).to_byte()
  let y = ed_le_to_bigint(Bytes::from_array(y_le)[:])
  if y.compare(ed_p) >= 0 {
    return None
  }
  let y2 = ed_sq(y)
  let one = @bigint.BigInt::from_int(1)
  let u = ed_sub(y2, one)
  let v = ed_add(ed_mul(ed_d, y2), one)
  let v2 = ed_sq(v)
  let v3 = ed_mul(v2, v)
  let v4 = ed_sq(v2)
  let uv3 = ed_mul(u, v3)
  let uv7 = ed_mul(uv3, v4)
  let mut x = ed_mul(uv3, uv7.pow(ed_p_minus_5_div_8, modulus=ed_p))
  let vx2 = ed_mul(v, ed_sq(x))
  if vx2 != u {
    if vx2 == ed_mod(-u) {
      x = ed_mul(x, ed_i)
    } else {
      return None
    }
  }
  if x.is_zero() && x_sign == 1 {
    return None
  }
  if (x % @bigint.BigInt::from_int(2)).compare_int(x_sign) != 0 {
    x = ed_mod(-x)
  }
  Some({ x, y, z: one, t: ed_mul(x, y) })
}

///|
fn ed_point_is_identity(pt : EdPoint) -> Bool {
  !ed_mod(pt.z).is_zero() &&
  ed_mod(pt.x).is_zero() &&
  ed_sub(pt.y, pt.z).is_zero()
}

///|
fn ed_point_is_small_order(pt : EdPoint) -> Bool {
  let p2 = ed_point_add(pt, pt)
  let p4 = ed_point_add(p2, p2)
  let p8 = ed_point_add(p4, p4)
  ed_point_is_identity(p8)
}

///|
fn ed_point_is_prime_order(pt : EdPoint) -> Bool {
  !ed_point_is_identity(pt) && ed_point_is_identity(ed_scalarmult(ed_l, pt))
}

///|
fn ed_point_decode_public_key(encoded : BytesView) -> EdPoint? {
  guard ed_point_decode(encoded) is Some(pt) else { return None }
  if ed_point_is_prime_order(pt) {
    Some(pt)
  } else {
    None
  }
}

///|
fn ed25519_clamp_scalar_prefix(
  seed : Bytes,
) -> (@bigint.BigInt, Bytes) raise {
  if seed.length() != 32 {
    raise InvalidKeyWrap
  }
  let h = sha512_bytes(seed)
  let scalar_bytes : Array[Byte] = Array::make(32, b'\x00')
  for i in 0..<32 {
    scalar_bytes[i] = h[i]
  }
  scalar_bytes[0] = (scalar_bytes[0].to_int() & 248).to_byte()
  scalar_bytes[31] = (scalar_bytes[31].to_int() & 127).to_byte()
  scalar_bytes[31] = (scalar_bytes[31].to_int() | 64).to_byte()
  let s = ed_le_to_bigint(Bytes::from_array(scalar_bytes)[:])
  (s, h[32:64].to_owned())
}

///|
/// Derive the 32-byte RFC 8032 Ed25519 public key from a 32-byte seed.
pub fn ed25519_public_key(seed : Bytes) -> Bytes raise {
  let (s, _) = ed25519_clamp_scalar_prefix(seed)
  ed_point_encode(ed_scalarmult(s, ed_base_point()))
}

///|
/// Return true if `public_key` is a canonically encoded Ed25519 curve point
/// in the prime-order-`L` subgroup (excluding identity and low/mixed-order
/// points).
pub fn ed25519_validate_public_key(public_key : Bytes) -> Bool {
  ed_point_decode_public_key(public_key[:]) is Some(_)
}

///|
/// Produce a 64-byte deterministic RFC 8032 Ed25519 signature over `message`.
pub fn ed25519_sign(seed : Bytes, message : Bytes) -> Bytes raise {
  let (s, prefix) = ed25519_clamp_scalar_prefix(seed)
  let a_bytes = ed_point_encode(ed_scalarmult(s, ed_base_point()))
  let r_hash = sha512_bytes(concat_bytes([prefix, message]))
  let r = ed_le_to_bigint(r_hash[:]) % ed_l
  let big_r = ed_point_encode(ed_scalarmult(r, ed_base_point()))
  let k_hash = sha512_bytes(concat_bytes([big_r, a_bytes, message]))
  let k = ed_le_to_bigint(k_hash[:]) % ed_l
  let s_sig = (r + k * s) % ed_l
  concat_bytes([big_r, Bytes::from_array(ed_bigint_to_le(s_sig))])
}

///|
/// Verify a 64-byte RFC 8032 Ed25519 signature strictly checking prime-order
/// canonical public key `A`, canonical non-small-order `R`, and `0 <= S < L`.
pub fn ed25519_verify(
  public_key : Bytes,
  message : Bytes,
  signature : Bytes,
) -> Bool {
  if public_key.length() != 32 || signature.length() != 64 {
    return false
  }
  guard ed_point_decode_public_key(public_key[:]) is Some(a_pt) else {
    return false
  }
  guard ed_point_decode(signature[:32]) is Some(r_pt) else { return false }
  if ed_point_is_small_order(r_pt) {
    return false
  }
  let s_sig = ed_le_to_bigint(signature[32:64])
  if s_sig.compare(ed_l) >= 0 {
    return false
  }
  let big_r = signature[:32].to_owned()
  let k_hash = sha512_bytes(concat_bytes([big_r, public_key, message]))
  let k = ed_le_to_bigint(k_hash[:]) % ed_l
  let lhs = ed_scalarmult(s_sig, ed_base_point())
  let rhs = ed_point_add(r_pt, ed_scalarmult(k, a_pt))
  let x_diff = ed_sub(ed_mul(lhs.x, rhs.z), ed_mul(rhs.x, lhs.z))
  let y_diff = ed_sub(ed_mul(lhs.y, rhs.z), ed_mul(rhs.y, lhs.z))
  x_diff.is_zero() && y_diff.is_zero()
}
