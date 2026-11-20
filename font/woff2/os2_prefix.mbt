///|
/// A checked, size-bounded OS/2 prefix read for a standalone WOFF2 face.
pub struct Os2PrefixPlan {
  priv compressed_member : BytesView
  priv size : Int32
  priv offset : Int32
}

///|
/// Check the WOFF2 table directory before allocating any decoder state.
pub fn plan_os2_prefix(
  data : Bytes,
  max_member~ : Int32,
  max_output~ : Int32,
) -> Os2PrefixPlan? {
  guard max_member >= 0 &&
    max_output >= 0 &&
    data.length() >= 48 &&
    data.has_prefix(b"wOF2") else {
    return None
  }
  let source = data[:]
  guard get32(source, 4) is (0x00010000U | 0x74727565U | 0x4f54544fU) &&
    get32(source, 8).to_uint64() == data.length().to_uint64() &&
    get16(source, 14) == 0 else {
    return None
  }
  let count = get16(source, 12)
  let compressed = get32(source, 20).to_uint64()
  guard compressed > 0UL && compressed <= max_member.to_uint64() else {
    return None
  }
  let mut pos = 48
  let mut size = 0
  let mut offset = None
  for _ in 0..<count {
    guard pos < source.length() else { return None }
    let transform = source[pos].to_int() >> 6
    let (entry, next) = read_woff_entry(source, pos) catch { _ => return None }
    pos = next
    let valid_transform = match entry.tag {
      "glyf" => transform == 0 || transform == 3
      "loca" => (transform == 0 && entry.length == 0) || transform == 3
      "hmtx" => transform == 0 || transform == 1
      _ => transform == 0
    }
    guard valid_transform else { return None }
    guard entry.length <= max_output - size else { return None }
    if entry.tag == "OS/2" {
      guard offset is None && !entry.transformed && entry.length >= 64 else {
        return None
      }
      offset = Some(size)
    }
    size += entry.length
  }
  guard offset is Some(offset) &&
    compressed <= (source.length() - pos).to_uint64() else {
    return None
  }
  let end = pos + compressed.to_int()
  for
    (start, length) in [
      (get32(source, 28), get32(source, 32)),
      (get32(source, 40), get32(source, 44)),
    ] {
    if start != 0U || length != 0U {
      let start = start.to_uint64()
      guard start >= end.to_uint64() &&
        start <= source.length().to_uint64() &&
        length.to_uint64() <= source.length().to_uint64() - start else {
        return None
      }
    }
  }
  Some({ compressed_member: source[pos:end], size, offset, })
}

///|
/// Output bytes to reserve before decoding this plan.
pub fn Os2PrefixPlan::output_length(self : Os2PrefixPlan) -> Int32 {
  self.size
}

///|
/// Use a small fixed buffer and keep the prefix only after exact stream end.
pub fn Os2PrefixPlan::read(
  self : Os2PrefixPlan,
  max_window_bits~ : Int32,
) -> Bytes? {
  guard max_window_bits >= 10 && max_window_bits <= 24 else { return None }
  let decoder = @brotli.Decoder(max_window_bits~)
  let chunk : FixedArray[Byte] = FixedArray::make(4096, 0)
  let prefix : FixedArray[Byte] = FixedArray::make(64, 0)
  let mut consumed = 0
  let mut produced = 0
  while true {
    let capacity = if self.size - produced >= 4096 {
      4096
    } else {
      self.size - produced + 1
    }
    let status = decoder.step(
      self.compressed_member[consumed:],
      chunk.mut_view(start=0, end=capacity),
      end=true,
    ) catch {
      _ => return None
    }
    let input = decoder.last_consumed()
    let count = decoder.last_produced()
    guard count <= self.size - produced else { return None }
    let first = Int32::max(produced, self.offset)
    let last = Int32::min(produced + count, self.offset + 64)
    for position in first..<last {
      prefix[position - self.offset] = chunk[position - produced]
    }
    consumed += input
    produced += count
    if status is Done {
      return if consumed == self.compressed_member.length() &&
        produced == self.size {
        Some(Bytes::from_array(prefix[:]))
      } else {
        None
      }
    }
    guard input > 0 || count > 0 else { return None }
  }
  None
}
