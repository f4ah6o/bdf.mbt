///|
test "PDF image cache deduplicates by content hash and enforces max byte cap" {
  let cache = pdf_new_image_cache(max_bytes=16)
  let payload_a = b"0123456789" // 10 bytes
  let hash_a = @core.hash_of(payload_a)
  cache.put(1L, hash_a, payload_a)
  cache.put(2L, hash_a, payload_a)
  assert_eq(cache.total_bytes, 10)
  assert_eq(cache.bytes_by_hash.length(), 1)
  assert_true(cache.get(1L) is Some(_))
  assert_true(cache.get(2L) is Some(_))
  // Distinct image exceeding remaining budget is skipped.
  let payload_b = b"abcdefghij" // 10 bytes
  let hash_b = @core.hash_of(payload_b)
  cache.put(3L, hash_b, payload_b)
  assert_eq(cache.total_bytes, 10)
  assert_true(cache.get(3L) is None)
  // Distinct image fitting in budget is retained.
  let payload_c = b"123456" // 6 bytes
  let hash_c = @core.hash_of(payload_c)
  cache.put(4L, hash_c, payload_c)
  assert_eq(cache.total_bytes, 16)
  assert_true(cache.get(4L) is Some(_))
}
