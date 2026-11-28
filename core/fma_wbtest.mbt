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
