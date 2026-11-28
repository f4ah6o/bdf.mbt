///|
fn fma_float_parts(value : Double) -> (@bigint.BigInt, Int32) {
  let bits = value.reinterpret_as_uint64()
  let raw = ((bits >> 52) & 0x7ffUL).to_int()
  let mantissa = (bits & 0xfffffffffffffUL) |
    (if raw == 0 { 0UL } else { 0x10000000000000UL })
  let n = @bigint.BigInt::from_uint64(mantissa)
  (
    if bits >> 63 != 0UL {
      -n
    } else {
      n
    },
    if raw == 0 {
      -1074
    } else {
      raw - 1075
    },
  )
}

///|
fn fma_round_binary(value : @bigint.BigInt, shift : Int32) -> @bigint.BigInt {
  if shift <= 0 {
    return value << -shift
  }
  let q = value >> shift
  let rem = value - (q << shift)
  let half = @bigint.BigInt::from_int(1) << (shift - 1)
  if rem > half || (rem == half && !(q % @bigint.BigInt::from_int(2)).is_zero()) {
    q + @bigint.BigInt::from_int(1)
  } else {
    q
  }
}

///|
/// Multiply and add with one rounding step for finite values; exact zero is positive.
pub fn fused_multiply_add(a : Double, b : Double, c : Double) -> Double {
  if a.is_nan() ||
    b.is_nan() ||
    c.is_nan() ||
    a.is_inf() ||
    b.is_inf() ||
    c.is_inf() {
    return a * b + c
  }
  if a == 0.0 || b == 0.0 {
    return if c == 0.0 { 0.0 } else { c }
  }
  if c == 0.0 {
    // Both a and b are non-zero, so underflow of a negative product keeps -0.0.
    return a * b
  }
  let ea = ((a.reinterpret_as_uint64() >> 52) & 0x7ffUL).to_int()
  let eb = ((b.reinterpret_as_uint64() >> 52) & 0x7ffUL).to_int()
  let ec = ((c.reinterpret_as_uint64() >> 52) & 0x7ffUL).to_int()
  if ea >= 575 && ea <= 1470 && eb >= 575 && eb <= 1470 && ec >= 575 && ec <= 1900 {
    // Dekker exact two-product: a * b == p + e with zero overflow/underflow.
    let split = 134217729.0
    let ca = split * a
    let a_hi = ca - (ca - a)
    let a_lo = a - a_hi
    let cb = split * b
    let b_hi = cb - (cb - b)
    let b_lo = b - b_hi
    let p = a * b
    let e = ((a_hi * b_hi - p) + a_hi * b_lo + a_lo * b_hi) + a_lo * b_lo
    if e == 0.0 {
      let r = p + c
      return if r == 0.0 { 0.0 } else { r }
    }
    // Knuth exact two-sum: p + c == s + t.
    let s = p + c
    let bp = s - p
    let t = (p - (s - bp)) + (c - bp)
    if t == 0.0 {
      let r = s + e
      return if r == 0.0 { 0.0 } else { r }
    }
    // Knuth exact two-sum: t + e == u + v, so a * b + c == s + u + v.
    let u = t + e
    let bu = u - t
    let v = (t - (u - bu)) + (e - bu)
    let r = s + u
    if r != 0.0 && r.is_finite() {
      let er = ((r.reinterpret_as_uint64() >> 52) & 0x7ffUL).to_int()
      if er >= 55 && er <= 2046 {
        let br = r - s
        let rem = (s - (r - br)) + (u - br)
        let bound = if (rem > 0.0) == (r > 0.0) {
          ((er - 53).to_uint64() << 52).reinterpret_as_double()
        } else {
          ((er - 54).to_uint64() << 52).reinterpret_as_double()
        }
        if rem.abs() + v.abs() < bound {
          return r
        }
      }
    }
  }
  let (am, ae) = fma_float_parts(a)
  let (bm, be) = fma_float_parts(b)
  let (cm, ce) = fma_float_parts(c)
  let common = Int32::min(ae + be, ce)
  let sum = ((am * bm) << (ae + be - common)) + (cm << (ce - common))
  if sum.is_zero() {
    return 0.0
  }
  let negative = sum.compare_int(0) < 0
  let magnitude = if negative { -sum } else { sum }
  let mut exponent = common + magnitude.bit_length() - 1
  if exponent > 1023 {
    return (if negative { 0xfff0000000000000UL } else { 0x7ff0000000000000UL }).reinterpret_as_double()
  }
  let mut significand = if exponent < -1022 {
    fma_round_binary(magnitude, -1074 - common)
  } else {
    fma_round_binary(magnitude, magnitude.bit_length() - 53)
  }
  if exponent >= -1022 && significand.bit_length() > 53 {
    significand = significand >> 1
    exponent += 1
  }
  let sign = if negative { 0x8000000000000000UL } else { 0UL }
  if exponent > 1023 {
    return (sign | 0x7ff0000000000000UL).reinterpret_as_double()
  }
  if exponent < -1022 {
    return (sign | significand.to_uint64()).reinterpret_as_double()
  }
  (sign |
  ((exponent + 1023).to_uint64() << 52) |
  (significand.to_uint64() & 0xfffffffffffffUL)).reinterpret_as_double()
}
