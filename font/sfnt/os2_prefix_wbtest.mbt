///|
test "SFNT OS/2 prefix needs a unique complete record" {
  let head = b"\x00\x01\x00\x00\x00\x01\x00\x00\x00\x00\x00\x00"
  let record = b"OS/2\x00\x00\x00\x00\x00\x00\x00\x1c\x00\x00\x00\x40"
  let bytes = head + record + Bytes::make(64, 0)
  assert_eq(os2_prefix(bytes), Some(Bytes::make(64, 0)))
  assert_eq(os2_prefix(bytes[:91].to_owned()), None)
  let overlapping = bytes.to_array()
  overlapping[23] = 0
  assert_eq(os2_prefix(Bytes::from_array(overlapping)), None)
  let duplicate = (head + record + record + Bytes::make(64, 0)).to_array()
  duplicate[5] = 2
  duplicate[23] = 44
  duplicate[39] = 44
  assert_eq(os2_prefix(Bytes::from_array(duplicate)), None)
  assert_eq(os2_prefix(b"ttcf" + bytes[4:].to_owned()), None)
  assert_eq(os2_prefix(b"wOFF" + bytes[4:].to_owned()), None)
}
