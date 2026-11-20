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
  guard os2_tail_is_valid(source, end) else { return None }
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

///|
// Only exact zero padding up to the next four-byte boundary is allowed
// between declared regions or after a last non-private region.
fn os2_aligned_padding(source : BytesView, end : Int32, next : Int32) -> Bool {
  guard next >= end &&
    next <= source.length() &&
    next - end == (4 - end % 4) % 4 else {
    return false
  }
  for i in end..<next {
    if source[i] != 0 {
      return false
    }
  }
  true
}

///|
fn os2_optional_block_end(
  source : BytesView,
  end : Int32,
  start : UInt32,
  length : UInt32,
) -> Int32? {
  guard start <= source.length().reinterpret_as_uint() &&
    length > 0U &&
    length <= source.length().reinterpret_as_uint() - start else {
    return None
  }
  let start = start.reinterpret_as_int()
  guard os2_aligned_padding(source, end, start) else { return None }
  Some(start + length.reinterpret_as_int())
}

///|
fn os2_tail_is_valid(source : BytesView, compressed_end : Int32) -> Bool {
  let metadata = get32(source, 28)
  let metadata_length = get32(source, 32)
  let metadata_original = get32(source, 36)
  let mut end = compressed_end
  if metadata == 0U {
    guard metadata_length == 0U && metadata_original == 0U else { return false }
  } else {
    guard metadata_original > 0U &&
      os2_optional_block_end(source, end, metadata, metadata_length)
      is Some(next) else {
      return false
    }
    end = next
  }
  let private_start = get32(source, 40)
  let private_length = get32(source, 44)
  if private_start == 0U {
    private_length == 0U &&
    (
      end == source.length() ||
      os2_aligned_padding(source, end, source.length())
    )
  } else {
    os2_optional_block_end(source, end, private_start, private_length) ==
    Some(source.length())
  }
}
