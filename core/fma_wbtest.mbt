///|
test "fused multiply add preserves cancellation" {
  let step = 1.0 / 134217728.0
  assert_eq(
    fused_multiply_add(1.0 + step, 1.0 - step, -1.0),
    -1.0 / 18014398509481984.0,
  )
}

///|
test "fused multiply add matches exact arithmetic across cases" {
  assert_eq(fused_multiply_add(0.0, 123.456, 7.5), 7.5)
  assert_eq(fused_multiply_add(123.456, 0.0, -0.0).reinterpret_as_uint64(), 0UL)
  assert_eq(fused_multiply_add(-1.0, 42.25, 792.0), 749.75)
  assert_eq(fused_multiply_add(1.5, -2.5, 0.0), -3.75)
  assert_eq(fused_multiply_add(-1.0, 0.0, 0.0).reinterpret_as_uint64(), 0UL)
  // Near-cancellation with non-zero Dekker product error
  let a = 1.0 + 1.0 / 67108864.0
  let b = 1.0 - 1.0 / 67108864.0
  assert_eq(fused_multiply_add(a, b, -1.0), -1.0 / 4503599627370496.0)
  // Large and subnormal fallback
  assert_eq(fused_multiply_add(1.0e200, 1.0e200, -1.0e308).is_inf(), true)
  // Negative non-zero product underflow preserves -0.0 when c == 0.0
  assert_eq(
    fused_multiply_add(-1.0e-200, 1.0e-200, 0.0).reinterpret_as_uint64(),
    0x8000000000000000UL,
  )
  assert_eq(
    fused_multiply_add(-1.0e-200, 1.0e-200, -0.0).reinterpret_as_uint64(),
    0x8000000000000000UL,
  )
  assert_eq(
    fused_multiply_add(1.0e-200, 1.0e-200, 0.0).reinterpret_as_uint64(),
    0UL,
  )
}

///|
fn fma_reference_bigint(a : Double, b : Double, c : Double) -> Double {
  if a.is_nan() ||
    b.is_nan() ||
    c.is_nan() ||
    a.is_inf() ||
    b.is_inf() ||
    c.is_inf() {
    return a * b + c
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

///|
fn fma_assert_matches_oracle(a : Double, b : Double, c : Double) -> Unit raise {
  let got = fused_multiply_add(a, b, c)
  let want = fma_reference_bigint(a, b, c)
  if want.is_nan() {
    assert_true(got.is_nan())
  } else {
    assert_eq(got.reinterpret_as_uint64(), want.reinterpret_as_uint64())
  }
}

///|
test "fused multiply add matches BigInt oracle bit-for-bit across boundaries and random cases" {
  let specials : Array[Double] = [
    0.0,
    -0.0,
    1.0,
    -1.0,
    0.5,
    -0.5,
    1.0 + 1.0 / 4503599627370496.0,
    1.0 - 1.0 / 9007199254740992.0,
    1.0 + 1.0 / 67108864.0,
    1.0 - 1.0 / 67108864.0,
    (1UL).reinterpret_as_double(), // min subnormal
    (0x000fffffffffffffUL).reinterpret_as_double(), // max subnormal
    (0x0010000000000000UL).reinterpret_as_double(), // min normal
    (0x7fefffffffffffffUL).reinterpret_as_double(), // max normal
    ((574UL << 52) | 0xfffffffffffffUL).reinterpret_as_double(),
    (575UL << 52).reinterpret_as_double(),
    ((1470UL << 52) | 0xfffffffffffffUL).reinterpret_as_double(),
    (1471UL << 52).reinterpret_as_double(),
    ((1900UL << 52) | 0xfffffffffffffUL).reinterpret_as_double(),
    (1901UL << 52).reinterpret_as_double(),
    -1.0e-200,
    1.0e-200,
    1.0e200,
    -1.0e200,
    (0x7ff0000000000000UL).reinterpret_as_double(),
    (0xfff0000000000000UL).reinterpret_as_double(),
    (0x7ff8000000000000UL).reinterpret_as_double(),
  ]
  for a in specials {
    for b in specials {
      for c in [0.0, -0.0, 1.0, -1.0, -(a * b), (1UL).reinterpret_as_double(), 1.0e-16, -1.0e-16] {
        fma_assert_matches_oracle(a, b, c)
      }
    }
  }
  // Exact cancellation and tie-to-even midpoint stress cases inside fast-path exponents.
  let mut state = 0x9e3779b97f4a7c15UL
  fn next_u64() -> UInt64 {
    state = state ^ (state << 13)
    state = state ^ (state >> 7)
    state = state ^ (state << 17)
    state
  }
  fn make_double(sign_bit : UInt64, exp : UInt64, mant : UInt64) -> Double {
    (((sign_bit & 1UL) << 63) | ((exp & 0x7ffUL) << 52) | (mant & 0xfffffffffffffUL)).reinterpret_as_double()
  }
  // 4,000 triples well inside Dekker/Knuth fast-path range with cancellation & near-halfway rounding
  for i in 0..<4000 {
    let ea = 575UL + (next_u64() % 896UL)
    let eb = 575UL + (next_u64() % 896UL)
    let a = make_double(next_u64(), ea, next_u64())
    let b = make_double(next_u64(), eb, next_u64())
    let p = a * b
    let c = match i % 5 {
      0 => make_double(next_u64(), 575UL + (next_u64() % 1326UL), next_u64())
      1 => {
        // Near-exact cancellation of a * b
        let bits = p.reinterpret_as_uint64()
        let delta = (next_u64() % 7UL).to_int64() - 3L
        let shifted = (bits.reinterpret_as_int64() + delta).reinterpret_as_uint64()
        -(shifted.reinterpret_as_double())
      }
      2 => {
        // Midpoint / half-ULP perturbation relative to p
        let ep = (p.reinterpret_as_uint64() >> 52) & 0x7ffUL
        let ec = if ep > 53UL { ep - 53UL } else { 1UL }
        make_double(next_u64(), ec, 0UL)
      }
      3 => {
        // Perturbation right around 105 bits below p (near Dekker error magnitude)
        let ep = (p.reinterpret_as_uint64() >> 52) & 0x7ffUL
        let ec = if ep > 105UL { ep - 105UL } else { 1UL }
        make_double(next_u64(), ec, next_u64())
      }
      _ => {
        // Same exponent band as p with random mantissa
        let ep = (p.reinterpret_as_uint64() >> 52) & 0x7ffUL
        let ec = if ep >= 575UL && ep <= 1900UL { ep } else { 1023UL }
        make_double(next_u64(), ec, next_u64())
      }
    }
    fma_assert_matches_oracle(a, b, c)
  }
  // 2,000 triples across the full finite exponent range (including subnormals & extreme scales)
  for _ in 0..<2000 {
    let a = make_double(next_u64(), next_u64() % 2047UL, next_u64())
    let b = make_double(next_u64(), next_u64() % 2047UL, next_u64())
    let c = make_double(next_u64(), next_u64() % 2047UL, next_u64())
    fma_assert_matches_oracle(a, b, c)
  }
}
