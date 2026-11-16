///|
// FNV-1a over upstream path verbs and little-endian float32 coordinates.
fn digit_path_hash(path : @core.Path) -> UInt32 {
  let mut hash = 2166136261U
  for verb in path.verbs {
    hash = (hash ^ verb.to_uint()) * 16777619U
  }
  for coord in path.coordinates {
    let bits = Float::from_double(coord)
      .reinterpret_as_int()
      .reinterpret_as_uint()
    for shift in [0, 8, 16, 24] {
      hash = (hash ^ ((bits >> shift) & 255U)) * 16777619U
    }
  }
  hash
}

///|
test "EAN and UPC outlined digits match pinned upstream paths" {
  for
    (name, text, quiet, no_text, count, coordinates, hash) in [
      ("ean13", "012345678901", 0, false, 276, 846, 1329373814U),
      ("ean8", "9638507", -1, false, 196, 614, 3123585097U),
      ("upca", "03600029145", 3, false, 257, 804, 977198593U),
      ("ean13", "012345678901", 0, true, 30, 120, 463414257U),
    ] {
    let symbol = encode(name, text, quiet~, no_text~)
    let path = symbol.path(1.5F, 2.0F, 113.0F, 30.0F)
    assert_eq(path.verbs.length(), count)
    assert_eq(path.coordinates.length(), coordinates)
    assert_eq(digit_path_hash(path), hash, msg=name)
    let restored = parse_mark(symbol.mark(1.5F, 2.0F, 113.0F, 30.0F)).symbol()
    assert_eq(digit_path_hash(restored.path(1.5F, 2.0F, 113.0F, 30.0F)), hash)
  }
}

///|
test "readable digits reject scale underflow but bars-only drawing remains usable" {
  let tiny = Float::reinterpret_from_int(1)
  let symbol = encode("ean13", "490123456789")
  let rejected = try {
    ignore(symbol.path(0.0F, 0.0F, 113.0F, tiny))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
  let bars = encode("ean13", "490123456789", no_text=true)
  assert_eq(
    bars.path(0.0F, 0.0F, 113.0F, tiny).verbs.length(),
    bars.rects().length(),
  )
}
