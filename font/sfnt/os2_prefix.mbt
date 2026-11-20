///|
/// Read only the first 64 bytes of a unique in-bounds OS/2 table in a
/// standalone SFNT face. Collections and malformed directories return None.
pub fn os2_prefix(data : Bytes) -> Bytes? {
  guard data.length() >= 12 else { return None }
  let source = data[:]
  guard u32(source, 0) is (0x00010000U | 0x74727565U | 0x4f54544fU) else {
    return None
  }
  let count = u16(source, 4)
  guard count <= (source.length() - 12) / 16 else { return None }
  let directory_end = 12 + count * 16
  let mut prefix = None
  for i in 0..<count {
    let record = 12 + i * 16
    let start = u32(source, record + 8).to_uint64()
    let size = u32(source, record + 12).to_uint64()
    guard start <= source.length().to_uint64() &&
      size <= source.length().to_uint64() - start else {
      return None
    }
    if u32(source, record) == 0x4f532f32U {
      guard prefix is None && size >= 64UL && start >= directory_end.to_uint64() else {
        return None
      }
      prefix = Some(start.to_int())
    }
  }
  prefix.map(start => source[start:start + 64].to_owned())
}
