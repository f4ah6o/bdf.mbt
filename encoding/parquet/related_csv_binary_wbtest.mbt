///|
fn related_binary_table(
  values : Array[Bytes?],
  fixed~ : Int32 = 0,
  optional~ : Bool = true,
  annotation~ : (Compact) -> Unit = _ => (),
  geo~ : String? = None,
  geo_fields~ : Array[(Int32, String)] = [],
) -> Bytes {
  let physical = if fixed == 0 { 6 } else { 7 }
  let payload = @buffer.Buffer()
  if optional {
    let levels = @buffer.Buffer()
    for value in values {
      uvarint(levels, 2UL)
      levels.write_byte(if value is Some(_) { b'\x01' } else { b'\x00' })
    }
    payload.write_uint_le(levels.length().reinterpret_as_uint())
    payload.write_bytes(levels.to_bytes())
  }
  for value in values {
    if value is Some(bytes) {
      if fixed == 0 {
        payload.write_uint_le(bytes.length().reinterpret_as_uint())
      }
      payload.write_bytes(bytes)
    }
  }
  let page = Compact::new()
  page.i32(1, 0)
  page.i32(2, payload.length())
  page.i32(3, payload.length())
  page.begin(5)
  page.i32(1, values.length())
  page.i32(2, 0)
  page.i32(3, 3)
  page.i32(4, 3)
  page.end()
  let header = page.bytes()
  let size = header.length() + payload.length()
  let footer = Compact::new()
  footer.i32(1, 1)
  footer.list(2, 12, 2)
  footer.elem()
  footer.binary(4, "schema")
  footer.i32(5, 1)
  footer.end()
  footer.elem()
  footer.i32(1, physical)
  if fixed != 0 {
    footer.i32(2, fixed)
  }
  footer.i32(3, if optional { 1 } else { 0 })
  footer.binary(4, "bin")
  annotation(footer)
  footer.end()
  footer.i64(3, values.length().to_int64())
  footer.list(4, 12, 1)
  footer.elem()
  footer.list(1, 12, 1)
  footer.elem()
  footer.i64(2, 4L)
  footer.begin(3)
  footer.i32(1, physical)
  footer.list(2, 5, 2)
  svarint(footer.out, 0L)
  svarint(footer.out, 3L)
  footer.list(3, 8, 1)
  uvarint(footer.out, 3UL)
  footer.out.write_bytes(b"bin")
  footer.i32(4, 0)
  footer.i64(5, values.length().to_int64())
  footer.i64(6, size.to_int64())
  footer.i64(7, size.to_int64())
  footer.i64(9, 4L)
  footer.end()
  footer.end()
  footer.i64(2, size.to_int64())
  footer.i64(3, values.length().to_int64())
  footer.end()
  let fields = if geo is Some(text) {
    [(1, "geo"), (2, text)]
  } else {
    geo_fields
  }
  if !fields.is_empty() {
    footer.list(5, 12, 1)
    footer.elem()
    for (id, value) in fields {
      footer.binary(id, value)
    }
    footer.end()
  }
  let metadata = footer.bytes()
  let file = @buffer.Buffer()
  file.write_bytes(b"PAR1")
  file.write_bytes(header)
  file.write_bytes(payload.to_bytes())
  file.write_bytes(metadata)
  file.write_uint_le(metadata.length().reinterpret_as_uint())
  file.write_bytes(b"PAR1")
  file.to_bytes()
}

///|
let related_binary_40 : Bytes = b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f !\"#$%&'"

///|
test "related CSV retains source bytes of plain and fixed-length values only in attachments" {
  let expected = b"bin\n0x000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f2021222324252627\n"
  for
    data in [
      related_binary_table([Some(related_binary_40)]),
      related_binary_table([Some(related_binary_40)], fixed=40, optional=false),
    ] {
    let (csv, warnings) = decode_related_markdown_csv(data, max_bytes=87)
    assert_eq(csv, expected)
    assert_eq(warnings, [])
    let (standard, _) = decode_csv(data, max_bytes=100)
    let (preview, _) = TablePresentation::MarkdownUtc.decode_table_prefix(
      data, 1,
    )
    assert_true((try! @utf8.decode(standard)).has_suffix("… (40 bytes)\n"))
    assert_true(preview.rows[0][0].table_text().has_suffix("… (40 bytes)"))
    let message = try {
      ignore(decode_related_markdown_csv(data, max_bytes=86))
      ""
    } catch {
      InvalidTable(message) => message
      _ => ""
    }
    assert_eq(message, "CSV output exceeds the byte limit")
  }
}

///|
test "related CSV distinguishes short plain binary, printable text, empty and null" {
  let first = related_binary_40[:32].to_owned()
  let next = related_binary_40[:33].to_owned()
  let text = "日本語abcdef🧪".repeat(4)
  let data = related_binary_table([
    Some(first),
    Some(next),
    Some(@utf8.encode(text)),
    Some(b""),
    None,
  ])
  let (csv, _) = decode_related_markdown_csv(data, max_bytes=500)
  assert_eq(
    try! @utf8.decode(csv),
    "bin\n0x000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f\n" +
    "0x000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20\n" +
    text +
    "\n0x\n\n",
  )
}

///|
test "related CSV excludes wire-present annotations even when formatting falls back" {
  let values = [Some(related_binary_40)]
  for
    data in [
      // No LogicalType union member, an unknown member, and an invalid UUID pairing.
      related_binary_table(values, annotation=footer => {
        footer.begin(10)
        footer.end()
      }),
      related_binary_table(values, annotation=footer => {
        footer.begin(10)
        footer.begin(30)
        footer.end()
        footer.end()
      }),
      related_binary_table(values, annotation=footer => {
        footer.begin(10)
        footer.begin(14)
        footer.end()
        footer.end()
      }),
      // An explicit sentinel and an unknown legacy converted type.
      related_binary_table(values, annotation=footer => footer.i32(6, -1)),
      related_binary_table(values, annotation=footer => footer.i32(6, 99)),
      related_binary_table(values, annotation=footer => footer.i32(6, 20)),
      related_binary_table(
        values,
        geo=Some("{\"columns\":{\"bin\":{\"encoding\":\"unknown\"}}}"),
      ),
      related_binary_table(values, geo=Some("{")),
      related_binary_table(values, geo=Some("{\"columns\":{},\"columns\":{}}")),
    ] {
    let (before, before_warnings) = TablePresentation::MarkdownUtc.decode_csv(
      data,
      max_bytes=200,
    )
    let (after, after_warnings) = decode_related_markdown_csv(
      data,
      max_bytes=200,
    )
    assert_eq(after, before)
    assert_eq(after_warnings, before_warnings)
    assert_true((try! @utf8.decode(after)).has_suffix("… (40 bytes)\n"))
  }
  let other = related_binary_table(
    values,
    geo=Some(
      "{\"version\":\"1.1.0\",\"primary_column\":\"other\",\"columns\":{\"other\":{\"encoding\":\"WKB\"}}}",
    ),
  )
  let contradictory = related_binary_table(
    values,
    geo=Some(
      "{\"version\":\"1.1.0\",\"primary_column\":\"bin\",\"columns\":{\"other\":{\"encoding\":\"WKB\"}}}",
    ),
  )
  let (ambiguous, _) = decode_related_markdown_csv(contradictory, max_bytes=100)
  assert_true((try! @utf8.decode(ambiguous)).has_suffix("… (40 bytes)\n"))
  let (csv, _) = decode_related_markdown_csv(other, max_bytes=100)
  assert_true((try! @utf8.decode(csv)).has_suffix("… (40 bytes)\n"))
  let (schema, _, _, _, _, _) = parquet_footer(other)
  let leaves = [schema.children[0], { ..schema.children[0], name: "other", }]
  let checked = { ..schema, children: leaves, }
  let json = "{\"version\":\"1.1.0\",\"primary_column\":\"other\",\"columns\":{\"other\":{\"encoding\":\"WKB\"}}}"
  guard parquet_csv_geo_names(json, false, checked) is Some(names) else {
    fail("expected a designation for the existing other column")
  }
  assert_true(names.contains("other"))
  assert_false(names.contains("bin"))
}

///|
test "related CSV sizing matches writer for NBSP, U+001C, Unicode and quotation" {
  let table : Table = {
    columns: [
      { name: "\u{00a0}値, \"🧪\"", kind: StringColumn, },
      { name: "\u{001c}head", kind: StringColumn, },
    ],
    rows: [
      [StringValue(" \"a\"\r\nb"), StringValue("\\.")],
      [StringValue("\u{00a0}cell"), StringValue("\u{001c}cell")],
    ],
  }
  let data = encode(table)
  let (standard, _) = decode_csv(data, max_bytes=200)
  let (related, _) = decode_related_markdown_csv(
    data,
    max_bytes=standard.length(),
  )
  assert_eq(related, standard)
  assert_eq(
    try! @utf8.decode(related),
    "\"\u{00a0}値, \"\"🧪\"\"\",\u{001c}head\n\" \"\"a\"\"\r\nb\",\"\\.\"\n\"\u{00a0}cell\",\u{001c}cell\n",
  )
  let message = try {
    ignore(decode_related_markdown_csv(data, max_bytes=standard.length() - 1))
    ""
  } catch {
    InvalidTable(message) => message
    _ => ""
  }
  assert_eq(message, "CSV output exceeds the byte limit")
}

///|
test "related CSV lower bound charges each occurrence before retaining raw bytes" {
  let state : RelatedCsvBinary = { fields: Map([]), remaining: 163L, }
  state.record(0, 0, related_binary_40, true)
  let failure = try {
    state.record(1, 0, related_binary_40, true)
    ""
  } catch {
    InvalidTable(message) => message
    _ => ""
  }
  assert_eq(failure, "CSV output exceeds the byte limit")
  assert_eq(state.fields.length(), 1)
  assert_eq(state.remaining, 81L)
  assert_eq(related_csv_hex_size(2147483647), 4294967296L)
}

///|
test "raw printable decision agrees with standard formatter" {
  for
    value in [
      b"\x00",
      b"\x1c",
      b"\x7f",
      b"\r\n\t",
      b"\xc0\x80",
      b"\xe0\x9f\xbf",
      b"\xed\xa0\x80",
      b"\xf0\x80\x80\x80",
      b"\xf4\x90\x80\x80",
      b"\xe2\x82",
      @utf8.encode("\u{feff}NBSP\u{00a0}日本語🧪"),
    ] {
    let before = parquet_binary_text(value)
    assert_eq(parquet_binary_printable(value), !before.has_prefix("0x"))
  }
}

///|
test "related CSV preflight counts full hex with quoted Unicode fields and row framing" {
  let table : Table = {
    columns: [
      { name: "bin", kind: StringColumn, },
      { name: " 見出し,\"x\"", kind: StringColumn, },
    ],
    rows: [[Null, StringValue(" \"a\"\r\nb")], [Null, StringValue("\\.")]],
  }
  let first = related_binary_40
  let second = first[:39].to_owned() + b"("
  let binary : RelatedCsvBinary = { fields: Map([]), remaining: 206L, }
  binary.record(0, 0, first, true)
  binary.record(1, 0, second, true)
  let message = try {
    ignore(related_csv_pass(table, binary, 205L, None))
    ""
  } catch {
    InvalidTable(message) => message
    _ => ""
  }
  assert_eq(message, "CSV output exceeds the byte limit")
  let size = related_csv_pass(table, binary, 206L, None)
  assert_eq(size, 206L)
  let out = @buffer.Buffer(capacity=size.to_int())
  assert_eq(related_csv_pass(table, binary, size, Some(out)), size)
  let prefix = "0x000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20212223242526"
  assert_eq(
    try! @utf8.decode(out.to_bytes()),
    "bin,\" 見出し,\"\"x\"\"\"\n" +
    prefix +
    "27,\" \"\"a\"\"\r\nb\"\n" +
    prefix +
    "28,\"\\.\"\n",
  )
}

///|
test "related CSV keeps abbreviated bytes for conflicting key-value metadata" {
  let values = [Some(related_binary_40)]
  let declared = "{\"columns\":{\"bin\":{\"encoding\":\"unknown\"}}}"
  let unrelated = "{\"columns\":{\"other\":{\"encoding\":\"WKB\"}}}"
  for
    fields in [
      [(1, "geo"), (1, "other"), (2, declared)],
      [(1, "geo"), (2, declared), (2, unrelated)],
    ] {
    let data = related_binary_table(values, geo_fields=fields)
    let (standard, _) = TablePresentation::MarkdownUtc.decode_csv(
      data,
      max_bytes=200,
    )
    let (related, warnings) = decode_related_markdown_csv(data, max_bytes=200)
    assert_eq(related, standard)
    assert_true((try! @utf8.decode(related)).has_suffix("… (40 bytes)\n"))
    assert_eq(warnings, [])
  }
}
