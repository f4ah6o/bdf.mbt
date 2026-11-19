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
