///|
test "CSV output limit counts encoded UTF-8 bytes" {
  let table : Table = {
    columns: [{ name: "値", kind: StringColumn, }],
    rows: [[StringValue("値")]],
  }
  let parquet = encode(table)
  let (csv, _) = decode_csv(parquet, max_bytes=8)
  assert_eq(csv, @utf8.encode("値\n値\n"))
  let failure = try {
    ignore(decode_csv(parquet, max_bytes=7))
    ""
  } catch {
    InvalidTable(message) => message
    _ => ""
  }
  assert_eq(failure, "CSV output exceeds the byte limit")
}

///|
test "CSV quotes every quotation mark and preserves line endings" {
  let table : Table = {
    columns: [{ name: "a\"b\"c", kind: StringColumn, }],
    rows: [[StringValue("one \"two\"\r\nthree")]],
  }
  let (csv, _) = decode_csv(encode(table), max_bytes=256)
  assert_eq(
    csv,
    @utf8.encode("\"a\"\"b\"\"c\"\n\"one \"\"two\"\"\r\nthree\"\n"),
  )
}

///|
test "CSV page budget counts actual uncompressed bytes" {
  let budget = Ref(3)
  assert_eq(parquet_page_payload(b"ab", 0, 2, Some(budget)), b"ab")
  assert_eq(budget.val, 1)
  for
    (data, expected, error) in [
      (b"ab", 0, "parquet: CSV page size does not match its header"),
      (b"", 1, "parquet: CSV page size does not match its header"),
      (b"ab", 2, "parquet: CSV table exceeds page decode limits"),
    ] {
    let actual = try {
      ignore(parquet_page_payload(data, 0, expected, Some(budget)))
      ""
    } catch {
      Failure(message) => message
      _ => ""
    }
    assert_eq(actual, error)
    assert_eq(budget.val, 1)
  }
  assert_eq(parquet_page_payload(b"c", 0, 1, Some(budget)), b"c")
  assert_eq(budget.val, 0)
}

///|
test "CSV decoder rejects a stored page with an incorrect declared size" {
  let table : Table = {
    columns: [{ name: "Text", kind: StringColumn, }],
    rows: [[StringValue("abc")]],
  }
  let parquet = encode(table)
  let (_, columns, _, _, _, _) = parquet_footer(parquet)
  let offset = columns[0].data_offset.to_int()
  let reader : ParquetCompact = { data: parquet, pos: offset, last: 0, }
  let (first, _) = reader.field()
  assert_eq(first, 1)
  ignore(reader.zigzag())
  let (second, _) = reader.field()
  assert_eq(second, 2)
  let size_offset = reader.pos
  let size = reader.zigzag()
  assert_true(size > 1L && size < 64L)
  let bytes = parquet.to_array()
  bytes[size_offset] = ((size - 1L) * 2L).to_byte()
  let failure = try {
    ignore(decode_csv(Bytes::from_array(bytes), max_bytes=256))
    ""
  } catch {
    InvalidTable(message) => message
    _ => ""
  }
  assert_eq(failure, "parquet: CSV page size does not match its header")
}

///|
test "Parquet prefix keeps the first page and skips a malformed later page" {
  let table : Table = {
    columns: [{ name: "Value", kind: IntegerColumn, }],
    rows: [
      for index in 0..<65537 => [IntegerValue(index.to_int64())]
    ],
  }
  let parquet = encode(table)
  let (_, columns, _, _, _, _) = parquet_footer(parquet)
  let (first, next) = parquet_page_header(
    parquet,
    columns[0].data_offset.to_int(),
  )
  let reader : ParquetCompact = {
    data: parquet,
    pos: next + first.compressed,
    last: 0,
  }
  let (type_field, _) = reader.field()
  assert_eq(type_field, 1)
  ignore(reader.zigzag())
  let (size_field, _) = reader.field()
  assert_eq(size_field, 2)
  let size_offset = reader.pos
  let size = reader.zigzag()
  assert_true(size > 1L && size < 64L)
  let bytes = parquet.to_array()
  bytes[size_offset] = ((size - 1L) * 2L).to_byte()
  let damaged = Bytes::from_array(bytes)
  let (preview, warnings) = decode_table_prefix(damaged, 101)
  assert_eq(preview.rows.length(), 101)
  assert_eq(preview.rows[100], [IntegerValue(100L)])
  assert_true(warnings.is_empty())
  let failure = try {
    ignore(decode_csv(damaged, max_bytes=67108864))
    ""
  } catch {
    InvalidTable(message) => message
    _ => ""
  }
  assert_eq(failure, "parquet: CSV page size does not match its header")
}

///|
test "CSV rejects a nonempty page declaration without a compressed payload" {
  let table : Table = {
    columns: [{ name: "Value", kind: IntegerColumn, }],
    rows: [[IntegerValue(7L)]],
  }
  let parquet = encode(table)
  let (_, columns, _, _, _, _) = parquet_footer(parquet)
  let meta = { ..columns[0], codec: 1, }
  let reader : ParquetCompact = {
    data: parquet,
    pos: meta.data_offset.to_int(),
    last: 0,
  }
  for field in [1, 2] {
    let (actual, _) = reader.field()
    assert_eq(actual, field)
    ignore(reader.zigzag())
  }
  let (field, _) = reader.field()
  assert_eq(field, 3)
  let offset = reader.pos
  let size = reader.zigzag()
  assert_true(size > 0L && size < 64L)
  let bytes = parquet.to_array()
  bytes[offset] = b'\x00'
  let damaged = Bytes::from_array(bytes)
  let failure = try {
    ignore(parquet_decode_column(damaged, meta, csv_budget=Some(Ref(128))))
    ""
  } catch {
    Failure(message) => message
    _ => ""
  }
  assert_eq(failure, "parquet: CSV page size does not match its header")
  assert_true(parquet_decode_column(damaged, meta).values.is_empty())
}
