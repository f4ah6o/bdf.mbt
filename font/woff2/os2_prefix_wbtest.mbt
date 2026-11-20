///|
fn os2_container(directory : Bytes, count : Int32, compressed : Bytes) -> Bytes {
  let bytes = Bytes::make(48, 0).to_array()
  put32(bytes, 0, 0x774f4632U)
  put32(bytes, 4, 0x00010000U)
  put32(bytes, 8, (48 + directory.length() + compressed.length()).to_uint())
  put16(bytes, 12, count)
  // The final reconstructed SFNT size does not bound the Brotli stream.
  put32(bytes, 16, 880U)
  put32(bytes, 20, compressed.length().to_uint())
  Bytes::from_array(bytes) + directory + compressed
}

///|
test "WOFF2 validated plan checks compressed and declared output bounds" {
  let os2 = Bytes::make(64, 0)
  let compressed = @brotli.compress(os2[:])
  let bdf = os2_container(b"\x06\x40", 1, compressed)
  guard plan_os2_prefix(bdf, max_member=compressed.length(), max_output=64)
    is Some(plan) else {
    fail()
  }
  assert_eq(plan.output_length(), 64)
  assert_eq(plan.read(max_window_bits=21), Some(os2))
  assert_true(
    plan_os2_prefix(bdf, max_member=compressed.length() - 1, max_output=64)
    is None,
  )
  assert_true(plan_os2_prefix(bdf, max_member=100, max_output=63) is None)
  let duplicate = os2_container(b"\x06\x40\x06\x40", 2, compressed)
  assert_true(
    plan_os2_prefix(duplicate, max_member=100, max_output=128) is None,
  )
  let transformed = os2_container(b"\x46\x40\x40", 1, compressed)
  assert_true(
    plan_os2_prefix(transformed, max_member=100, max_output=128) is None,
  )
}

///|
test "WOFF2 prefix rejects surplus, missing, truncated and trailing stream bytes" {
  let full = @brotli.compress(Bytes::make(64, 0)[:])
  for
    (directory, stream) in [
      (b"\x06\x41", full),
      (b"\x06\x40", @brotli.compress(Bytes::make(65, 0)[:])),
      (b"\x06\x40", full + b"\x00"),
      (b"\x06\x40", full[:full.length() - 1].to_owned()),
    ] {
    let data = os2_container(directory, 1, stream)
    guard plan_os2_prefix(data, max_member=128, max_output=96) is Some(plan) else {
      fail()
    }
    assert_true(plan.read(max_window_bits=21) is None)
  }
}

///|
test "WOFF2 prefix verifies Brotli window bits independently of output length" {
  // Standard Brotli streams for 64 zero bytes, windows 21 and 22.
  for
    (stream, accepted) in [
      (b"\x19\x3f\x00\xf8\x27\x00\xe2\x8c\x00\xc0\x00", true),
      (b"\x1b\x3f\x00\xf8\x27\x00\xe2\x8c\x00\xc0\x00", false),
    ] {
    let input = os2_container(b"\x06\x40", 1, stream)
    guard plan_os2_prefix(input, max_member=16, max_output=64) is Some(plan) else {
      fail()
    }
    assert_eq(plan.read(max_window_bits=21) is Some(_), accepted)
    assert_eq(plan.read(max_window_bits=22), Some(Bytes::make(64, 0)))
  }
}

///|
test "legacy WOFF2 reconstruction keeps its previous length clipping contract" {
  let valid = os2_container(
    b"\x06\x40",
    1,
    @brotli.compress(Bytes::make(64, 0)[:]),
  )
  let surplus = os2_container(
    b"\x06\x40",
    1,
    @brotli.compress(Bytes::make(65, 0)[:]),
  )
  assert_eq(decode(valid), decode(surplus))
  guard plan_os2_prefix(surplus, max_member=128, max_output=64) is Some(plan) else {
    fail()
  }
  assert_true(plan.read(max_window_bits=21) is None)
}

///|
fn os2_header_patch(data : Bytes, fields : Array[(Int32, Int32)]) -> Bytes {
  let raw = data.to_array()
  put32(raw, 8, data.length().reinterpret_as_uint())
  for (offset, value) in fields {
    put32(raw, offset, value.reinterpret_as_uint())
  }
  Bytes::from_array(raw)
}

///|
test "WOFF2 OS/2 reader validates optional header triples and the physical tail" {
  let compressed = @brotli.compress(Bytes::make(64, 0)[:])
  let valid = os2_container(b"\x06\x40", 1, compressed)
  for
    malformed in [
      os2_header_patch(valid + b"unreferenced", []),
      os2_header_patch(valid, [(36, 64)]),
      os2_header_patch(valid, [(32, 1), (36, 1)]),
      os2_header_patch(valid, [(44, 1)]),
    ] {
    assert_eq(decode(malformed), decode(valid))
    assert_true(
      plan_os2_prefix(malformed, max_member=128, max_output=64) is None,
    )
  }
}

///|
test "WOFF2 optional metadata and private blocks are aligned and contiguous" {
  let prefix = Bytes::make(64, 0)
  let compressed = @brotli.compress(prefix[:])
  let font = os2_container(b"\x06\x40", 1, compressed)
  let pad = Bytes::make((4 - font.length() % 4) % 4, 0)
  let prefix_aligned = font + pad
  let metadata_start = prefix_aligned.length()
  let xml = b"<metadata version=\"1.0\"><vendor name=\"Fixture\"/></metadata>"
  let metadata = @brotli.compress(xml[:])
  let metadata_block = prefix_aligned + metadata
  let pad_after_meta = Bytes::make((4 - metadata_block.length() % 4) % 4, 0)
  let private_only = b"private data"
  let private_start = metadata_block.length() + pad_after_meta.length()
  let private_bytes = metadata_block + pad_after_meta + private_only
  let metadata_fields = [
    (28, metadata_start),
    (32, metadata.length()),
    (36, xml.length()),
  ]
  let private_fields = metadata_fields +
    [(40, private_start), (44, private_only.length())]
  for
    bytes in [
      font,
      os2_header_patch(prefix_aligned, []),
      os2_header_patch(metadata_block, metadata_fields),
      os2_header_patch(metadata_block + pad_after_meta, metadata_fields),
      os2_header_patch(prefix_aligned + private_only, [
        (40, metadata_start),
        (44, private_only.length()),
      ]),
      os2_header_patch(private_bytes, private_fields),
    ] {
    guard plan_os2_prefix(bytes, max_member=128, max_output=64) is Some(plan) else {
      fail()
    }
    assert_eq(plan.read(max_window_bits=21), Some(prefix))
  }
  let nonzero_gap = Bytes::make(
    if pad.is_empty() {
      4
    } else {
      pad.length()
    },
    1,
  )
  for
    bytes in [
      os2_header_patch(font + nonzero_gap + metadata, [
        (28, font.length() + nonzero_gap.length()),
        (32, metadata.length()),
        (36, xml.length()),
      ]),
      os2_header_patch(prefix_aligned + b"\x00\x00\x00\x00" + metadata, [
        (28, metadata_start + 4),
        (32, metadata.length()),
        (36, xml.length()),
      ]),
      os2_header_patch(metadata_block, [
        (28, metadata_start + 1),
        (32, metadata.length() - 1),
        (36, xml.length()),
      ]),
      os2_header_patch(metadata_block, [
        (28, metadata_start),
        (32, metadata.length()),
      ]),
      os2_header_patch(metadata_block, [
        (28, metadata_start),
        (36, xml.length()),
      ]),
      os2_header_patch(
        metadata_block,
        metadata_fields + [(40, metadata_start), (44, metadata.length())],
      ),
      os2_header_patch(
        private_bytes[:private_bytes.length() - 1].to_owned(),
        private_fields,
      ),
      os2_header_patch(private_bytes + b"\x00", private_fields),
      os2_header_patch(prefix_aligned + b"\x00\x00\x00\x00", []),
    ] {
    assert_true(plan_os2_prefix(bytes, max_member=128, max_output=64) is None)
    assert_eq(decode(bytes), decode(font))
  }
}
