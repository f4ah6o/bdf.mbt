///|
fn png_test_u32(data : Bytes, at : Int32) -> Int32 {
  (data[at].to_int() << 24) |
  (data[at + 1].to_int() << 16) |
  (data[at + 2].to_int() << 8) |
  data[at + 3].to_int()
}

///|
fn png_test_payload(data : Bytes) -> Bytes raise {
  assert_eq(data[:8].to_owned(), b"\x89PNG\r\n\x1a\n")
  let chunks = @buffer.Buffer()
  let mut at = 8
  let mut ended = false
  while at < data.length() {
    let length = png_test_u32(data, at)
    assert_true(length >= 0 && at + 12 + length <= data.length())
    let kind = data[at + 4:at + 8].to_owned()
    let body = data[at + 8:at + 8 + length].to_owned()
    let checksum = png_test_u32(data, at + 8 + length).reinterpret_as_uint()
    assert_eq(checksum, png_crc(kind, body))
    if kind == b"IDAT" {
      chunks.write_bytes(body)
    }
    if kind == b"IEND" {
      ended = true
    }
    at += 12 + length
  }
  assert_true(ended)
  assert_eq(at, data.length())
  @zlib.decompress(chunks.to_bytes())
}

///|
test "streamed PNG stores straight RGBA, gray and packed bilevel rows" {
  for
    (kind, input, expected) in [
      (
        RGBA,
        b"\x00\x00\x00\x00\x10\x20\x40\x80\xff\x64\x0a\xff\x07\x06\x05\x0a\x02\x01\x00\x03\x08\x08\x08\x09",
        b"\x00\x00\x00\x00\x00\x1f\x3f\x7f\x80\xff\x64\x0a\xff\x00\xb3\x99\x7f\x0a\xaa\x55\x00\x03\xe3\xe3\xe3\x09",
      ),
      (Gray, b"\x00\x7f\x80\xff\x80\x01", b"\x00\x00\x7f\x80\x00\xff\x80\x01"),
      (Bilevel, b"\x00\x7f\x80\xff\x80\x01", b"\x00\x20\x00\xc0"),
      (BilevelIndexed, b"\x00\x00\x01\x01\x01\x00", b"\x00\x20\x00\xc0"),
    ] {
    let output = @buffer.Buffer()
    let sink : (Bytes) -> Unit raise = data => output.write_bytes(data)
    let writer = new_png(3, 2, kind, sink, level=9, dpi=96.0)
    let stride = if kind == RGBA { 12 } else { 3 }
    writer.write_rows(input[:stride].to_owned(), 1)
    writer.write_rows(input[stride:].to_owned(), 1)
    writer.close()
    assert_eq(png_test_payload(output.to_bytes()), expected)
  }
}

///|
test "PNG handles multiple compression buffers and validates the writer lifecycle" {
  let output = @buffer.Buffer()
  let sink : (Bytes) -> Unit raise = data => output.write_bytes(data)
  let bytes : Array[Byte] = []
  let mut state = 0x12345678U
  for _ in 0..<80000 {
    state = state * 1664525U + 1013904223U
    bytes.push((state >> 24).to_byte())
  }
  let data = Bytes::from_array(bytes)
  let writer = new_png(40000, 2, Gray, sink, level=1)
  writer.write_rows(data, 2)
  writer.close()
  assert_true(output.length() > 80000)
  let decoded = png_test_payload(output.to_bytes())
  assert_eq(decoded.length(), 80002)
  assert_eq(decoded[0], b'\x00')
  assert_eq(decoded[40001], b'\x00')
  for i in 0..<40000 {
    assert_eq(decoded[1 + i], data[i])
    assert_eq(decoded[40002 + i], data[40000 + i])
  }
  let closed = try {
    writer.close()
    false
  } catch {
    _ => true
  }
  assert_true(closed)
  for level in [-1, 10] {
    let rejected = try {
      ignore(new_png(1, 1, Gray, sink, level~))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
  let incomplete = new_png(2, 2, Gray, sink)
  incomplete.write_rows(b"\x01\x02", 1)
  let rejected = try {
    incomplete.close()
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
  let wrong = new_png(2, 1, Gray, sink)
  let bad = try {
    wrong.write_rows(b"\x00", 1)
    false
  } catch {
    _ => true
  }
  assert_true(bad)
  let failed = try {
    wrong.write_rows(b"\x00\x00", 1)
    false
  } catch {
    _ => true
  }
  assert_true(failed)
}

///|
test "PNG propagates sink failures and refuses later writes" {
  let mut calls = 0
  let sink : (Bytes) -> Unit raise = _ => {
    calls += 1
    if calls == 3 {
      raise RowError("synthetic sink failure")
    }
  }
  let writer = new_png(1, 1, Gray, sink)
  let write_failed = try {
    writer.write_rows(b"\x80", 1)
    false
  } catch {
    _ => true
  }
  if write_failed {
    let rejected = try {
      writer.write_rows(b"\x80", 1)
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
    let close_failed = try {
      writer.close()
      false
    } catch {
      _ => true
    }
    assert_true(close_failed)
  } else {
    let close_failed = try {
      writer.close()
      false
    } catch {
      _ => true
    }
    assert_true(close_failed)
  }
  assert_eq(calls, 3)
}

///|
test "both row writers reject invalid palette indices before outputting rows" {
  let tiff_bytes = @buffer.Buffer()
  let tiff_sink : (Bytes) -> Unit raise = data => tiff_bytes.write_bytes(data)
  let tiff = new_tiff(2, 1, BilevelIndexed, tiff_sink)
  let tiff_before = tiff_bytes.length()
  let bad_tiff = try {
    tiff.write_rows(b"\x00\x02", 1)
    false
  } catch {
    _ => true
  }
  assert_true(bad_tiff)
  assert_eq(tiff_bytes.length(), tiff_before)
  let png_bytes = @buffer.Buffer()
  let png_sink : (Bytes) -> Unit raise = data => png_bytes.write_bytes(data)
  let png = new_png(2, 1, BilevelIndexed, png_sink)
  let png_before = png_bytes.length()
  let bad_png = try {
    png.write_rows(b"\x00\x02", 1)
    false
  } catch {
    _ => true
  }
  assert_true(bad_png)
  assert_eq(png_bytes.length(), png_before)
}

///|
test "bilevel PNG packs bits across a byte boundary" {
  let out = @buffer.Buffer()
  let sink : (Bytes) -> Unit raise = data => out.write_bytes(data)
  let png = new_png(9, 1, BilevelIndexed, sink)
  png.write_rows(b"\x01\x00\x01\x00\x01\x00\x01\x00\x01", 1)
  png.close()
  assert_eq(png_test_payload(out.to_bytes()), b"\x00\xaa\x80")
}

///|
test "all supported PNG compression levels round-trip" {
  for level in 0..<=9 {
    let out = @buffer.Buffer()
    let sink : (Bytes) -> Unit raise = data => out.write_bytes(data)
    let png = new_png(2, 1, Gray, sink, level~)
    png.write_rows(b"\x20\xe0", 1)
    png.close()
    assert_eq(png_test_payload(out.to_bytes()), b"\x00\x20\xe0")
  }
}
