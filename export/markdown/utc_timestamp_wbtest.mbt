///|
test "related Parquet UTC timestamps share precise text between Markdown and CSV" {
  // Uncompressed fixture with UTC and local micro/nanosecond fields, plus
  // literal text resembling a timestamp. The flags were checked in the footer.
  let input = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAAFQBAAAAAAAAAQAAAAAAAACMUc3OmzAQfJc5+2ttRH7wuW9RfaoWe524BRsZp2ka8e7VQtN+t0Qc" +
    "2NUsM8zMHb0PsEYhTzPXdbqkWGExVSiMXAn2jhMnLlRzgZUv3k75s/5ksCj8jHydYb/eET0sRooJCj9iki3EX+yhMNGJt6Mr" +
    "bKO1whnWyHugG5cNKnlgoc/+BoXcf4eF8c6E1h2bpt/1znlD5sihc9SS6feksbzLo1CpH/5KrP/hqRIUaqwr6ZdtnaiINfaH" +
    "tnMU9jvddM4YNq7rnCfHh2N3MBoKJYurnYLLw2VMG3OiUcguszDfJpk9Va5xZCzqH56e4Jf525AdDc9YXrkaYuXy8WiuJaYT" +
    "JBOp5n8l0gGsEUBi2BydX0tDQlsThgInJ744DFT5rdAVCgMn2FbvFeb4m2E7fVDIIcBq8X1+pclNRWp/aETPqcZ6ewgY3TwE" +
    "1jGHANvq/fK+/BkAxFHBatRAAH0Zt9shdA9bnHEiK8TDhgjNknSNNCWXlR49hJ7FkiYRQ8csJJuifsOe/AEvRQ9epScv3gQv" +
    "fkDxB/TkyZuSkLRpVYS9+C6Bl/fevHkTzPYdBhawYIupDKzP+kAPAFUIfjb4+Op7/UWDm29+WF8HffzT+J58+NQ1Knj38u2j" +
    "1zf+y4mnCjtVOtbbAGbrrfAvuAXA8e55lrNtTR19e7rreruuN/Fq2LY9ADDP4zQL8+f6Inm2qGyMaNKFGMRldBQfHhTRk+Rp" +
    "yFSw3pgIUhbj6w+Ww9FWJW24rJDL4ci/YGhZHMh5FMpKu9nV0qz5I5ebrWNjTMS6TBdJHsoxwFVtpD00MGI9jUGrjmTgKs95" +
    "blBf0HZOQduhOTH/wA6HADox2UXMC1/QdlxB29mrmN/ZKzHnVzsP+6asXopmV9O+kFW6bdTd2hHramcKP1OMz9d8Mbj0xEbP" +
    "vEwI1FfkJ2tcNSg/WYNp7pXR0d59/TjJi3Se6cfO5O5kqpuHZSpjPXbiaGfnsefad2ARIJjtO78GAEJPQkoBAAAAAAAgQQAA" +
    "SEIAAMhCAAAAAAQLUmF3IFBhcnF1ZXQEZGF0YQAFQWZ0ZXIAAAEBCnNhbnMtc2VyaWaQAQAAACAaAAAAIEFxCgBxDgFxCwJx" +
    "AAIwAwAAIEEAAEhCAADIQg==",
  )
  let rows = [
    [
      "1969-12-31T23:59:59.999999Z", "1969-12-31T23:59:59.999999999Z", "1969-12-31 23:59:59.999999",
      "1969-12-31 23:59:59.999999999", "1969-12-31 23:59:59.999999000",
    ],
    [
      "1969-12-31T23:59:59.1234Z", "1969-12-31T23:59:59.1234567Z", "1969-12-31 23:59:59.123400",
      "1969-12-31 23:59:59.123456700", "ordinary text",
    ],
    [
      "1970-01-01T00:00:00Z", "1970-01-01T00:00:00Z", "1970-01-01 00:00:00.000000",
      "1970-01-01 00:00:00.000000000", "",
    ],
    [
      "2024-01-02T00:00:00.01001Z", "2024-01-02T00:00:00.000000001Z", "2024-01-02 00:00:00.010010",
      "2024-01-02 00:00:00.000000001", "",
    ],
    ["", "", "", "", ""],
  ]
  let inline = write_bytes(input, MarkdownOptions::new())
  let markdown = rows.map(row => "| " + row.join(" | ") + " |").join("\n")
  assert_eq(
    inline.markdown,
    "*Raw Parquet*\n\n| us | ns | us\\_local | ns\\_local | literal |\n|---|---|---|---|---|\n" +
    markdown +
    "\n\nAfter\n",
  )
  assert_eq(inline.tables, 1)
  assert_true(inline.files.is_empty())
  assert_true(inline.warnings.is_empty())
  let files = write_bytes(input, { ..MarkdownOptions::new(), tables: "files", })
  assert_eq(
    files.markdown,
    "*Raw Parquet*\n\n[Data: 5 rows × 5 columns](data.csv)\n\nAfter\n",
  )
  assert_eq(files.tables, 1)
  assert_eq(files.files.map(file => file.name), ["data.csv"])
  assert_eq(
    files.files[0].bytes,
    @utf8.encode(
      "us,ns,us_local,ns_local,literal\n" +
      rows.map(row => row.join(",")).join("\n") +
      "\n",
    ),
  )
  assert_true(files.warnings.is_empty())
}

///|
test "related Parquet INT96 output retains pre-epoch nanoseconds" {
  // One optional INT96 column with four PLAIN physical values and a null.
  let table = @base64.decode(
    "UEFSMRUAFXAVcCwVChUAFQYVBgAABAAAAAgBAgD//06RlE4AAIs9JQAAAAAAAAAAAIw9JQC8zFsHAAAAAIw9JQAANrRVlE4A" +
    "AIw9JQAVAhksSAZzY2hlbWEVAgAVBiUCGAJ0cwAWChkcGRwmCBwVBhklAAYZGAJ0cxUAFgoWkgEWkgEmCAAAFpIBFgoAKAlz" +
    "eW50aGV0aWMATAAAAFBBUjE=",
  )
  let writer = @core.DocumentWriter::new()
  let part = writer.add_part("table", table)
  writer.add_table(csv_table_entry("data", part, "test", 1, rows=5))
  let body = markdown_code_object()
  csv_data_figure(body, "data", "INT96")
  let object = writer.add_part("obj", body.encode())
  let input = figure_alt_document(writer, [object])
  let values = [
    "1969-12-31T23:59:59.999999999Z", "1970-01-01T00:00:00Z", "1970-01-01T00:00:00.1234567Z",
    "1970-01-01T23:59:59Z", "",
  ]
  let inline = write_bytes(input, MarkdownOptions::new())
  assert_eq(
    inline.markdown,
    "*INT96*\n\n| ts |\n|---|\n" +
    values.map(value => "| " + value + " |").join("\n") +
    "\n",
  )
  let files = write_bytes(input, { ..MarkdownOptions::new(), tables: "files", })
  assert_eq(
    files.files[0].bytes,
    @utf8.encode("ts\n" + values.join("\n") + "\n"),
  )
}


///|
test "related Parquet INT96 uses a signed year in Markdown and CSV before year zero" {
  // Uncompressed PLAIN INT96 values for years -1, 0 and 1970, and a null.
  let table = @base64.decode(
    "UEFSMRUAFXAVcCwVChUAFQYVBgAABAAAAAgBAgAAAAAAAAAAAHdBGgAAAAAAAAAAAORCGgC8zFsHAAAAAIw9JQAANrRV" +
    "lE4AAIw9JQAVAhksSAZzY2hlbWEVAgAVBiUCGAJ0cwAWChkcGRwmCBwVBhklAAYZGAJ0cxUAFgoWkgEWkgEmCAAAFpIB" +
    "FgoAKAlzeW50aGV0aWMATAAAAFBBUjE=",
  )
  let writer = @core.DocumentWriter::new()
  let part = writer.add_part("table", table)
  writer.add_table(csv_table_entry("data", part, "test", 1, rows=5))
  let body = markdown_code_object()
  csv_data_figure(body, "data", "INT96")
  let object = writer.add_part("obj", body.encode())
  let input = figure_alt_document(writer, [object])
  let values = [
    "-0001-01-01T00:00:00Z", "0000-01-01T00:00:00Z", "1970-01-01T00:00:00.1234567Z",
    "1970-01-01T23:59:59Z", "",
  ]
  let inline = write_bytes(input, MarkdownOptions::new())
  assert_eq(
    inline.markdown,
    "*INT96*\n\n| ts |\n|---|\n" +
    values.map(value => "| " + value + " |").join("\n") +
    "\n",
  )
  assert_true(inline.files.is_empty())
  assert_true(inline.warnings.is_empty())
  let files = write_bytes(input, { ..MarkdownOptions::new(), tables: "files", })
  assert_eq(files.files.map(file => file.name), ["data.csv"])
  assert_eq(
    files.files[0].bytes,
    @utf8.encode("ts\n" + values.join("\n") + "\n"),
  )
  assert_true(files.warnings.is_empty())
}
