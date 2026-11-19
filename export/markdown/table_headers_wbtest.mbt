///|
// Synthetic BDF and expected output verified with the pinned Go exporter.
test "page table without a column-header row keeps its first data row" {
  let data = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADMBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJtYWluIiwia2luZCI6ImZpeGVkIiwicGFnZXMiOlt7InciOjQwMCwiaCI6NTAwLCJsYXllcnMiOlt7InJvbGUiOiJib2R5Iiwib2JqIjoiODQ3ODE5NDZiNzBjMjc0OGIxMzRlZWEwZDg0ZDUzZWYifV19XX1dLCJwYXJ0cyI6W3siaCI6Ijg0NzgxOTQ2YjcwYzI3NDhiMTM0ZWVhMGQ4NGQ1M2VmIiwidCI6Im9iaiIsImVuYyI6ImlkZW50aXR5IiwibGVuIjoyMDksInNpemUiOjIwOSwib2ZmIjowfV19Qk9CSgEAAAAAAKBBAAA0QwAADEMAALRCCgAGQTIgcm93BUZpcnN0AkIyBlNlY29uZAZBMyBjb2wFVGhpcmQCQjMGRm91cnRoD0FmdGVyIHRoZSB0YWJsZQAAAQEKc2Fucy1zZXJpZpABAAAAZBoAAAAgQXEJAHECATACAACgQQAANEMAAPBBcQIDMAQAAPBCAAA0QwAAIEJxAgUwBgAAoEEAAFJDAADwQXECBzAIAADwQgAAUkMAACBCcQsAcQAAMAkAAKBBAACHQwAAvkJxCwA=",
  )
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(
    result.markdown,
    "| | |\n|---|---|\n| First | Second |\n| Third | Fourth |\n\nAfter the table\n",
  )
  assert_true(result.warnings.is_empty())
}

///|
// Synthetic BDF and expected output verified with the pinned Go exporter.
test "page table recognizes column scope in the first populated row" {
  let data = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADMBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJtYWluIiwia2luZCI6ImZpeGVkIiwicGFnZXMiOlt7InciOjQwMCwiaCI6NTAwLCJsYXllcnMiOlt7InJvbGUiOiJib2R5Iiwib2JqIjoiMWY4YWU5ZGQ3ZTIxNDM1YmZiOWI2MGMwMzJiN2ExNGQifV19XX1dLCJwYXJ0cyI6W3siaCI6IjFmOGFlOWRkN2UyMTQzNWJmYjliNjBjMDMyYjdhMTRkIiwidCI6Im9iaiIsImVuYyI6ImlkZW50aXR5IiwibGVuIjoyMDksInNpemUiOjIwOSwib2ZmIjowfV19Qk9CSgEAAAAAAKBBAAA0QwAADEMAALRCCgAGQTIgY29sBUZpcnN0AkIyBlNlY29uZAZBMyBjb2wFVGhpcmQCQjMGRm91cnRoD0FmdGVyIHRoZSB0YWJsZQAAAQEKc2Fucy1zZXJpZpABAAAAZBoAAAAgQXEJAHECATACAACgQQAANEMAAPBBcQIDMAQAAPBCAAA0QwAAIEJxAgUwBgAAoEEAAFJDAADwQXECBzAIAADwQgAAUkMAACBCcQsAcQAAMAkAAKBBAACHQwAAvkJxCwA=",
  )
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(
    result.markdown,
    "| First | Second |\n|---|---|\n| Third | Fourth |\n\nAfter the table\n",
  )
  assert_true(result.warnings.is_empty())
}

///|
test "page table ignores a leading CELL mark without content" {
  let data = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADMBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJtYWluIiwia2luZCI6ImZpeGVkIiwicGFnZXMiOlt7InciOjQwMCwiaCI6NTAwLCJsYXllcnMiOlt7InJvbGUiOiJib2R5Iiwib2JqIjoiZjk0MWE5YmY2NTNjYmMyZDc3ZDdjYThhMDFkODc2ZWIifV19XX1dLCJwYXJ0cyI6W3siaCI6ImY5NDFhOWJmNjUzY2JjMmQ3N2Q3Y2E4YTAxZDg3NmViIiwidCI6Im9iaiIsImVuYyI6ImlkZW50aXR5IiwibGVuIjoyMjgsInNpemUiOjIyOCwib2ZmIjowfV19Qk9CSgEAAAAAAKBBAAA0QwAAEUMAALRCCwAGQTEgY29sBkEyIGNvbA9BY3R1YWwgfCBoZWFkZXIGQjIgY29sBlNlY29uZAJBMwVEYXR1bQJCMwVPdGhlcg9BZnRlciB0aGUgdGFibGUAAAEBCnNhbnMtc2VyaWaQAQAAAGcaAAAAIEFxCQBxAgFxAgIwAwAAoEEAADRDAABwQnECBDAFAADwQgAANEMAADRCcQIGMAcAAKBBAABSQwAAIEJxAggwCQAA8EIAAFJDAAAgQnELAHEAADAKAACgQQAAh0MAAL5CcQsA",
  )
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(
    result.markdown,
    "| Actual \\| header | Second |\n|---|---|\n| Datum | Other |\n\nAfter the table\n",
  )
  assert_true(result.warnings.is_empty())
}

///|
test "page table keeps a header cell containing an explicit empty run" {
  let data = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADMBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJtYWluIiwia2luZCI6ImZpeGVkIiwicGFnZXMiOlt7InciOjQwMCwiaCI6NTAwLCJsYXllcnMiOlt7InJvbGUiOiJib2R5Iiwib2JqIjoiNzE5MTdhNDA0NzFkNDEwNmJkODljZWU1ZmNkZWMxYTcifV19XX1dLCJwYXJ0cyI6W3siaCI6IjcxOTE3YTQwNDcxZDQxMDZiZDg5Y2VlNWZjZGVjMWE3IiwidCI6Im9iaiIsImVuYyI6ImlkZW50aXR5IiwibGVuIjoyNDIsInNpemUiOjI0Miwib2ZmIjowfV19Qk9CSgEAAAAAAKBBAAAWQwAAEUMAAPBCCwAGQTEgY29sBkEyIGNvbA9BY3R1YWwgfCBoZWFkZXIGQjIgY29sBlNlY29uZAJBMwVEYXR1bQJCMwVPdGhlcg9BZnRlciB0aGUgdGFibGUAAAEBCnNhbnMtc2VyaWaQAQAAAHUaAAAAIEFxCQBxAgEwAAAAoEEAABZDAAAAAHECAjADAACgQQAANEMAAHBCcQIEMAUAAPBCAAA0QwAANEJxAgYwBwAAoEEAAFJDAAAgQnECCDAJAADwQgAAUkMAACBCcQsAcQAAMAoAAKBBAACHQwAAvkJxCwA=",
  )
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(
    result.markdown,
    "|  |  |\n|---|---|\n| Actual \\| header | Second |\n| Datum | Other |\n\nAfter the table\n",
  )
  assert_true(result.warnings.is_empty())
}

///|
test "page table keeps complete header values without text runs" {
  for
    (value, expected) in [("", ""), ("Complete | value", "Complete \\| value")] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_TABLE, "")
    body.mark(@core.MARK_CELL, "A1 col")
    body.cell_value(value)
    body.mark(@core.MARK_CELL, "A2")
    body.fill_text("Datum", 20, 45, 30)
    body.mark(@core.MARK_END, "")
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [object]),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, "| " + expected + " |\n|---|\n| Datum |\n")
  }
}
