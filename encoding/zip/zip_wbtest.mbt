///|
fn zip_crc32_reference(data : Bytes) -> UInt32 {
  let mut crc = 0xffffffffU
  for b in data {
    crc = crc ^ b.to_int().reinterpret_as_uint()
    for _ in 0..<8 {
      let mask = 0U - (crc & 1U)
      crc = (crc >> 1) ^ (0xedb88320U & mask)
    }
  }
  crc ^ 0xffffffffU
}

///|
test "zip_crc32 matches IEEE 802.3 bit-by-bit reference across lengths and alignments" {
  assert_eq(zip_crc32(b""), 0U)
  assert_eq(zip_crc32(b"123456789"), 0xcbf43926U)
  let mut state = 0x12345678U
  for len in [1, 2, 3, 4, 5, 7, 8, 15, 16, 31, 32, 63, 64, 255, 1025, 4099] {
    let arr : Array[Byte] = Array::make(len, b'\x00')
    for i in 0..<len {
      state = state * 1664525U + 1013904223U
      arr[i] = ((state >> 24) & 0xffU).to_byte()
    }
    let data = Bytes::from_array(arr)
    assert_eq(zip_crc32(data), zip_crc32_reference(data))
  }
}
