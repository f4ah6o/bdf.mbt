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
