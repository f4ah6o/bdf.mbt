///|
test "DOCX image byte store deduplicates by content hash and enforces max byte cap" {
  let store = docx_new_image_byte_store(max_bytes=16)
  let payload_a = b"0123456789" // 10 bytes
  let hash_a = @core.hash_of(payload_a)
  store.put(hash_a, payload_a)
  assert_eq(store.total_bytes, 10)
  // Same content hash stored again does not double-count or duplicate bytes.
  store.put(hash_a, payload_a)
  assert_eq(store.total_bytes, 10)
  assert_eq(store.bytes.length(), 1)
  // A distinct payload that would exceed max_bytes is not retained.
  let payload_b = b"abcdefghij" // 10 bytes (10 + 10 > 16)
  let hash_b = @core.hash_of(payload_b)
  store.put(hash_b, payload_b)
  assert_eq(store.total_bytes, 10)
  assert_true(!store.bytes.contains(hash_b))
  // A smaller distinct payload that fits within max_bytes is retained.
  let payload_c = b"123456" // 6 bytes (10 + 6 == 16)
  let hash_c = @core.hash_of(payload_c)
  store.put(hash_c, payload_c)
  assert_eq(store.total_bytes, 16)
  assert_true(store.bytes.contains(hash_c))
  // Evicting frees capacity back to the budget.
  store.evict(hash_a)
  assert_eq(store.total_bytes, 6)
  assert_true(!store.bytes.contains(hash_a))
  store.put(hash_b, payload_b)
  assert_eq(store.total_bytes, 16)
  assert_true(store.bytes.contains(hash_b))
}
