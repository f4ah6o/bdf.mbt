///|
fn row_test_hash(bytes : Bytes) -> UInt32 {
  let mut hash = 2166136261U
  for value in bytes {
    hash = (hash ^ value.to_uint()) * 16777619U
  }
  hash
}

///|
test "streamed TIFF matches pinned upstream for RGBA gray and bilevel" {
  for
    (kind, input, expected_length, expected_hash) in [
      (
        RGBA,
        b"\x00\x00\x00\x00\x10\x20\x40\x80\xff\x64\x0a\xff\x07\x06\x05\x0a\x02\x01\x00\x03\x08\x08\x08\x09",
        230,
        2186737262U,
      ),
      (Gray, b"\x00\x7f\x80\xff\x80\x01", 192, 2008171810U),
      (Bilevel, b"\x00\x7f\x80\xff\x80\x01", 188, 1102059048U),
      (BilevelIndexed, b"\x00\x00\x01\x01\x01\x00", 188, 1102059048U),
    ] {
    let output = @buffer.Buffer()
    let chunks : Array[Int32] = []
    let sink : (Bytes) -> Unit raise = bytes => {
      chunks.push(bytes.length())
      output.write_bytes(bytes)
    }
    let writer = new_tiff(3, 2, kind, sink, dpi=96.0)
    let stride = if kind == RGBA { 12 } else { 3 }
    writer.write_rows(input[:stride].to_owned(), 1)
    writer.write_rows(input[stride:].to_owned(), 1)
    writer.close()
    let bytes = output.to_bytes()
    assert_eq(bytes.length(), expected_length)
    assert_eq(row_test_hash(bytes), expected_hash)
    assert_eq(chunks.length(), 3)
    assert_eq(
      chunks[1],
      if kind == RGBA {
        12
      } else if kind == Gray {
        3
      } else {
        1
      },
    )
    assert_eq(chunks[2], chunks[1])
  }
}

///|
test "TIFF validates dimensions, input length, row count and lifecycle" {
  let sink : (Bytes) -> Unit raise = _ => ()
  for
    (width, height, dpi) in [
      (0, 1, 72.0),
      (1, 0, 72.0),
      (1073741824, 2, 72.0),
      (1, 1, 5000000.0),
    ] {
    let rejected = try {
      ignore(new_tiff(width, height, RGBA, sink, dpi~))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
  let writer = new_tiff(2, 2, Gray, sink)
  writer.write_rows(b"", 0)
  writer.write_rows(b"\x01\x02", 1)
  let incomplete = try {
    writer.close()
    false
  } catch {
    _ => true
  }
  assert_true(incomplete)
  let closed = try {
    writer.write_rows(b"\x03\x04", 1)
    false
  } catch {
    _ => true
  }
  assert_true(closed)
  let wrong = new_tiff(2, 1, Gray, sink)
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
  let over = new_tiff(2, 1, Gray, sink)
  let overflow = try {
    over.write_rows(b"\x00\x00\x00\x00", 2)
    false
  } catch {
    _ => true
  }
  assert_true(overflow)
}

///|
test "TIFF stops after a sink failure" {
  let mut calls = 0
  let sink : (Bytes) -> Unit raise = _ => {
    calls += 1
    if calls == 2 {
      raise RowError("synthetic sink failure")
    }
  }
  let writer = new_tiff(1, 2, Gray, sink)
  let rejected = try {
    writer.write_rows(b"\x00", 1)
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
  let again = try {
    writer.write_rows(b"\x00", 1)
    false
  } catch {
    _ => true
  }
  assert_true(again)
  let failed = try {
    writer.close()
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_eq(calls, 2)
}
