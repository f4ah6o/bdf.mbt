///|
test "parquet input renders a table" {
  let table : @source_parquet.Table = {
    columns: [
      { name: "name", kind: @source_parquet.StringColumn },
      { name: "count", kind: @source_parquet.IntegerColumn },
    ],
    rows: [
      [@source_parquet.StringValue("Ada"), @source_parquet.IntegerValue(3L)],
      [@source_parquet.StringValue("Bob"), @source_parquet.IntegerValue(5L)],
    ],
  }
  let data = @source_parquet.encode(table) catch { _ => fail("parquet encode failed") }
  assert_true(detect(data))
  let result = convert(data) catch {
    ParquetInputInvalid(message) => fail("parquet input failed: " + message)
  }
  assert_eq(result.pages, 1)
  let document = @core.open_single(result.bdf) catch {
    _ => fail("parquet BDF did not open")
  }
  let view = document.manifest.views[0]
  assert_eq(view.kind, "sheet")
  assert_true(view.tiles.length() > 0)
}

///|
test "timestamp fraction digits follow the column" {
  assert_eq(parquet_datetime_text(1704067200000L, digits=0), "2024-01-01 00:00:00")
  assert_eq(
    parquet_datetime_text(1704067200123L, digits=3),
    "2024-01-01 00:00:00.123",
  )
}
