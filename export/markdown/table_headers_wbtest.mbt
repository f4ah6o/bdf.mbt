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

///|
test "page table ignores empty structures and keeps nested text" {
  for
    (kind, expected) in [
      ("figure", "| Actual | Second |\n|---|---|\n"),
      ("painted figure", "| Actual | Second |\n|---|---|\n"),
      ("paragraph", "| Actual | Second |\n|---|---|\n"),
      ("nested text", "| Nested |  |\n|---|---|\n| Actual | Second |\n"),
      ("nested empty run", "|  |  |\n|---|---|\n| Actual | Second |\n"),
      ("figure alt", "|  |  |\n|---|---|\n| Actual | Second |\n"),
    ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_TABLE, "")
    body.mark(@core.MARK_CELL, "A1 col")
    match kind {
      "figure" => {
        body.mark(@core.MARK_FIGURE, "")
        body.mark(@core.MARK_END, "")
      }
      "painted figure" => {
        body.mark(@core.MARK_FIGURE, "")
        body.fill_rect(10, 10, 20, 20)
        body.mark(@core.MARK_END, "")
      }
      "nested text" => {
        body.mark(@core.MARK_FIGURE, "")
        body.mark(@core.MARK_PARAGRAPH, "")
        body.fill_text("Nested", 20, 20, 30)
        body.mark(@core.MARK_END, "")
      }
      "figure alt" => {
        body.mark(@core.MARK_FIGURE, "Illustration")
        body.mark(@core.MARK_END, "")
      }
      _ => {
        body.mark(@core.MARK_PARAGRAPH, "")
        if kind == "nested empty run" {
          body.fill_text("", 20, 20, 0)
        }
      }
    }
    body.mark(@core.MARK_CELL, "A2 col")
    body.fill_text("Actual", 20, 45, 30)
    body.mark(@core.MARK_CELL, "B2 col")
    body.fill_text("Second", 60, 45, 30)
    body.mark(@core.MARK_END, "")
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [object]), {
      ..MarkdownOptions::new(),
      images: "none",
    })
    assert_eq(result.markdown, expected, msg=kind)
    assert_true(result.warnings.is_empty())
  }
}

///|
test "page table keeps cells with images when image output is disabled" {
  for kind in ["direct", "zero-area figure", "child subimage", "masked"] {
    let writer = @core.DocumentWriter::new()
    let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
    let body = markdown_code_object()
    body.mark(@core.MARK_TABLE, "")
    body.mark(@core.MARK_CELL, "A1 col")
    if kind == "child subimage" {
      let child = @core.ObjectBuilder::new()
      let image = child.add_image(hash)
      child.image_sub(image, 0, 0, 1, 1, 0, 0, 1, 1)
      let index = body.add_object(
        writer.add_part("obj", child.encode()),
        (0, 0, 1, 1),
      )
      body.use_object(index)
    } else {
      let image = body.add_image(hash)
      match kind {
        "zero-area figure" => {
          body.mark(@core.MARK_FIGURE, "")
          body.image(image, 10, 10, 0, 0)
          body.mark(@core.MARK_END, "")
        }
        "masked" => {
          body.mask_begin(0, 0, b"")
          body.image(image, 10, 10, 1, 1)
          body.mask_end()
        }
        _ => body.image(image, 10, 10, 1, 1)
      }
    }
    body.mark(@core.MARK_CELL, "A2 col")
    body.fill_text("Actual", 20, 45, 30)
    body.mark(@core.MARK_END, "")
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [object]), {
      ..MarkdownOptions::new(),
      images: "none",
    })
    let expected = if kind == "masked" {
      "| Actual |\n|---|\n"
    } else {
      "|  |\n|---|\n| Actual |\n"
    }
    assert_eq(result.markdown, expected, msg=kind)
    assert_true(result.warnings.is_empty())
  }
}

///|
fn table_structure_fixture(view : String, first : String) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  if view == "hybrid" {
    body.mark(@core.MARK_CELL, "A9")
    body.fill_text("Outer grid", 10, 12, 30)
    body.mark(@core.MARK_END, "")
  }
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "A1 col")
  match first {
    "empty figure" => {
      body.mark(@core.MARK_FIGURE, "")
      body.mark(@core.MARK_END, "")
    }
    "child text" => {
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("Nested header", 10, 22, 25)
    }
    "empty run" => body.fill_text("", 10, 22, 0)
    "complete" => body.cell_value("Complete header")
    "image" => {
      let hash = writer.add_part("img", b"\x89PNG\r\n\x1a\n")
      let image = body.add_image(hash)
      body.image(image, 10, 22, 0, 0)
    }
    _ => ()
  }
  body.mark(@core.MARK_CELL, "A2 col")
  body.fill_text("Actual", 10, 32, 25)
  body.mark(@core.MARK_CELL, "B2 col")
  body.fill_text("Second", 55, 32, 25)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "A1 col")
  body.mark(@core.MARK_FIGURE, "")
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_CELL, "A2 col")
  body.fill_text("Second table", 10, 50, 30)
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  if view == "page" {
    return figure_alt_document(writer, [object])
  }
  writer.add_view(Json::object({
    "id": Json::string("sheet"),
    "kind": Json::string("sheet"),
    "tile": Json::number(100),
    "tiles": Json::object({ "0,0": Json::string(object), }),
  }))
  writer.write_single()
}

///|
test "explicit tables have the same header rules on pages and sheets" {
  for view in ["page", "sheet", "hybrid"] {
    for first in ["empty mark", "empty figure", "child text", "empty run", "complete", "image"] {
      let result = write_bytes(
        table_structure_fixture(view, first),
        { ..MarkdownOptions::new(), images: "none", },
      )
      let grid = if view == "hybrid" { "| |\n|---|\n| Outer grid |\n\n" } else { "" }
      let first_table = match first {
        "child text" => "| Nested header |  |\n|---|---|\n| Actual | Second |"
        "empty run" | "image" => "|  |  |\n|---|---|\n| Actual | Second |"
        "complete" => "| Complete header |  |\n|---|---|\n| Actual | Second |"
        _ => "| Actual | Second |\n|---|---|"
      }
      assert_eq(
        result.markdown,
        grid + first_table + "\n\n| Second table |\n|---|\n",
        msg=view + " / " + first,
      )
      assert_true(result.warnings.is_empty())
    }
  }
}

///|
test "sheet renders complete explicit TABLE values without a sheet grid or runs" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "A1 col")
  body.mark(@core.MARK_CELL, "A2 col")
  body.cell_value("Header")
  body.mark(@core.MARK_CELL, "A3")
  body.cell_value("")
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  writer.add_view(Json::object({
    "id": Json::string("sheet"),
    "kind": Json::string("sheet"),
    "tile": Json::number(100),
    "tiles": Json::object({ "0,0": Json::string(object), }),
  }))
  let result = write_bytes(writer.write_single(), MarkdownOptions::new())
  assert_eq(result.markdown, "| Header |\n|---|\n|  |\n")
}

///|
test "positioned Markdown table preserves occupied sparse rows and original cell values" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "B6")
  body.fill_text("Last [row]", 20, 130, 45)
  body.link(20, 120, 45, 20, "https://example.com/last")
  body.mark(@core.MARK_CELL, "B6")
  body.fill_text("tail", 90, 130, 20)
  body.mark(@core.MARK_CELL, "B2:D4 col")
  body.fill_text("Merged | head", 20, 30, 60)
  body.mark(@core.MARK_CELL, "C3")
  body.fill_text("Inside", 65, 70, 30)
  body.mark(@core.MARK_CELL, "D4")
  body.cell_value("")
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("After the table", 20, 160, 60)
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "| Merged \\| head |  |  |\n|---|---|---|\n" +
    "|  | Inside |  |\n|  |  |  |\n" +
    "| [Last \\[row\\]](https://example.com/last) tail |  |  |\n\nAfter the table\n",
  )
  assert_true(result.files.is_empty())
  assert_true(result.warnings.is_empty())
  assert_eq(result.tables, 0)
}

///|
test "positioned Markdown table preserves sparse large row and column anchors" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "ZZZZ2147483647")
  body.fill_text("Last", 20, 50, 40)
  body.mark(@core.MARK_CELL, "ZZZZ2147483640 col")
  body.fill_text("Head", 20, 30, 40)
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "| Head |\n|---|\n| Last |\n")
}

///|
test "positioned Markdown table retains values when the column extent exceeds grid limits" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "XFE4:XFF5")
  body.fill_text("Far", 100, 55, 20)
  body.link(100, 45, 30, 20, "https://example.com/far")
  body.mark(@core.MARK_CELL, "A1 col")
  body.fill_text("Head", 20, 35, 40)
  body.mark(@core.MARK_CELL, "XFF4")
  body.cell_value("")
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "| Cell | Value |\n|---|---|\n| R1C1 | Head |\n" +
    "| R4C16385:R5C16386 | [Far](https://example.com/far) |\n" +
    "| R4C16386 |  |\n",
  )
  assert_true(result.files.is_empty())
  assert_true(result.warnings.is_empty())
}

///|
test "positioned Markdown tables leave empty scopes and invalid neighbor ranges inert" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "B2:C0")
  body.mark(@core.MARK_CELL, "B2 col")
  body.fill_text("Head", 20, 30, 40)
  body.mark(@core.MARK_CELL, "D9:B7")
  body.fill_text("Retained", 40, 55, 45)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("After the table", 20, 75, 60)
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [object]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "| Head |  |  |\n|---|---|---|\n|  |  | Retained |\n\nAfter the table\n",
  )
  assert_true(result.warnings.is_empty())
}

///|
test "sparse explicit TABLE and the sheet grid retain separate row and column extents" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_CELL, "A9")
  body.fill_text("Outer grid", 10, 12, 30)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "B6")
  body.fill_text("Last", 20, 70, 30)
  body.mark(@core.MARK_CELL, "B2:D4 col")
  body.fill_text("Head", 20, 30, 30)
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("sheet"),
      "kind": Json::string("sheet"),
      "tile": Json::number(100),
      "tiles": Json::object({ "0,0": Json::string(object) }),
    }),
  )
  let result = write_bytes(writer.write_single(), MarkdownOptions::new())
  assert_eq(
    result.markdown,
    "| |\n|---|\n| Outer grid |\n\n" +
    "| Head |  |  |\n|---|---|---|\n| Last |  |  |\n",
  )
}

///|
test "unpositioned explicit table retains cells with and without following prose" {
  for surrounding in [false, true] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    if surrounding {
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("Before", 20, 10, 30)
    }
    body.mark(@core.MARK_TABLE, "")
    body.mark(@core.MARK_CELL, "A1 col")
    body.mark(@core.MARK_CELL, "")
    body.fill_text("First | value", 20, 35, 50)
    body.link(20, 25, 55, 20, "https://example.com/a|b")
    body.mark(@core.MARK_CELL, "B0")
    body.fill_text("Second <tag>", 20, 55, 50)
    body.mark(@core.MARK_END, "")
    if surrounding {
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("After", 20, 80, 30)
      body.mark(@core.MARK_END, "")
    }
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [hash]),
      MarkdownOptions::new(),
    )
    let table = "| |\n|---|\n| [First \\| value](https://example.com/a%7Cb) |\n| Second \\<tag\\> |\n"
    let expected = if surrounding {
      "Before\n\n" + table + "\nAfter\n"
    } else {
      table
    }
    assert_eq(result.markdown, expected)
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
    assert_eq(result.tables, 0)
  }
}

///|
test "unpositioned explicit table retains blank and duplicate cells and honors complete values" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "")
  body.mark(@core.MARK_CELL, "")
  body.fill_text("", 20, 20, 0)
  body.mark(@core.MARK_CELL, "")
  body.cell_value("")
  body.fill_text("Clipped", 20, 35, 25)
  body.link(20, 25, 35, 15, "https://example.com/hidden")
  body.mark(@core.MARK_CELL, "")
  body.cell_value("Whole | <literal>\r\nSecond\rThird")
  body.fill_text("Clipped", 20, 50, 25)
  body.link(20, 40, 35, 15, "https://example.com/hidden")
  body.mark(@core.MARK_CELL, "")
  body.cell_value("First\r\nSecond")
  body.fill_text("First\r", 20, 65, 25)
  body.link(20, 58, 35, 14, "https://example.com/first")
  body.mark(@core.MARK_WRAP, "")
  body.fill_text("\nSecond", 65, 65, 30)
  body.link(65, 58, 35, 14, "https://example.com/second")
  body.mark(@core.MARK_CELL, "")
  body.fill_text("Same", 20, 80, 25)
  body.mark(@core.MARK_CELL, "")
  body.fill_text("Same", 20, 95, 25)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "| |\n|---|\n|  |\n|  |\n| Whole \\| \\<literal\\><br>Second<br>Third |\n" +
    "| [First](https://example.com/first)<br>[Second](https://example.com/second) |\n" +
    "| Same |\n| Same |\n",
  )
}

///|
test "unpositioned explicit table keeps nested cell content within its owning row" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "")
  body.fill_text("Outer", 20, 15, 30)
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "A1")
  body.fill_text("Nested", 20, 40, 35)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_CELL, "")
  body.fill_text("Final", 20, 65, 35)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "| |\n|---|\n| Outer<br>Nested |\n| Final |\n")
}

///|
test "mixed and empty explicit tables retain existing output" {
  for placed in ["missing", "text", "empty run", "complete empty"] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_TABLE, "")
    body.mark(@core.MARK_CELL, "")
    if placed != "missing" {
      body.fill_text("Unpositioned", 20, 20, 40)
      body.mark(@core.MARK_CELL, "B0")
      body.fill_text("Invalid", 20, 35, 40)
      body.mark(@core.MARK_CELL, "B1 col")
      match placed {
        "text" => body.fill_text("Positioned", 20, 50, 40)
        "empty run" => body.fill_text("", 20, 50, 0)
        _ => body.cell_value("")
      }
    }
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("After", 20, 75, 30)
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [hash]),
      MarkdownOptions::new(),
    )
    let expected = match placed {
      "missing" => "After\n"
      "text" => "| Positioned |\n|---|\n\nAfter\n"
      _ => "|  |\n|---|\n\nAfter\n"
    }
    assert_eq(result.markdown, expected)
  }
}

///|
test "unpositioned table links preserve Markdown destinations exactly" {
  for
    (destination, syntax) in [
      ("https://example.com/a)b%7Cc", "<https://example.com/a)b%7Cc>"),
      ("https://example.com/a(b|c", "<https://example.com/a(b%7Cc>"),
      ("https://example.com/a(b)", "<https://example.com/a(b)>"),
      ("https://example.com/a b", "https://example.com/a%20b"),
      ("https://example.com/a\\b%29", "https://example.com/a%5Cb%29"),
      (
        "https://example.com/a[1]<x>?q=%2529&x=&copy;", "https://example.com/a[1]%3Cx%3E?q=%2529&amp;x=&amp;copy;",
      ),
    ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_TABLE, "")
    body.mark(@core.MARK_CELL, "")
    body.fill_text("Destination | value", 20, 25, 58)
    body.link(20, 15, 60, 20, destination)
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [hash]),
      MarkdownOptions::new(),
    )
    assert_eq(
      result.markdown,
      "| |\n|---|\n| [Destination \\| value](" + syntax + ") |\n",
      msg=destination,
    )
  }
}

///|
test "unpositioned table keeps the complete values of nested cells" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "")
  body.fill_text("Outer", 20, 15, 30)
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "A1")
  body.cell_value("Inner authoritative")
  body.fill_text("Inner clipped", 20, 35, 35)
  body.link(20, 25, 38, 18, "https://example.com/clipped")
  body.mark(@core.MARK_CELL, "A2")
  body.cell_value("")
  body.fill_text("Hidden", 20, 55, 30)
  body.link(20, 46, 35, 18, "https://example.com/hidden")
  body.mark(@core.MARK_CELL, "A3")
  body.cell_value("Exact\r\nBroken lines")
  body.fill_text("Exact\r", 20, 75, 30)
  body.link(20, 66, 33, 17, "https://example.com/a)b")
  body.mark(@core.MARK_WRAP, "")
  body.fill_text("\nBroken lines", 70, 75, 50)
  body.link(70, 66, 55, 17, "https://example.com/second")
  body.mark(@core.MARK_CELL, "A4")
  body.cell_value("Without drawing")
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Outer tail", 20, 95, 35)
  body.mark(@core.MARK_CELL, "")
  body.fill_text("Next", 20, 115, 30)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "| |\n|---|\n| Outer<br>Inner authoritative<br><br>" +
    "[Exact](<https://example.com/a)b>)<br>[Broken lines](https://example.com/second)" +
    "<br>Without drawing<br>Outer tail |\n| Next |\n",
  )
}

///|
test "unpositioned table keeps an outer row owned by a blank nested complete cell" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "")
  body.mark(@core.MARK_TABLE, "")
  body.mark(@core.MARK_CELL, "A1")
  body.cell_value("")
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_CELL, "")
  body.fill_text("Next", 20, 65, 30)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(result.markdown, "| |\n|---|\n|  |\n| Next |\n")
}

///|
test "explicit table captions retain their order and links before the grid" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("Before", 20, 15, 35)
  body.mark(@core.MARK_TABLE, "")
  body.fill_text("# Quarterly", 20, 35, 55)
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("", 20, 55, 0)
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("notes | link", 20, 75, 65)
  body.link(20, 65, 75, 19, "https://example.com/a)b")
  body.mark(@core.MARK_CELL, "B2 col")
  body.cell_value("Complete | header")
  body.fill_text("Clipped", 20, 95, 35)
  body.link(20, 85, 55, 17, "https://example.com/clipped")
  body.mark(@core.MARK_CELL, "B3")
  body.cell_value("")
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("After", 20, 125, 35)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "Before\n\n\\# Quarterly [notes \\| link](<https://example.com/a)b>)\n\n" +
    "| Complete \\| header |\n|---|\n|  |\n\nAfter\n",
  )
  assert_true(result.files.is_empty())
  assert_true(result.warnings.is_empty())
}

///|
test "a caption with no populated table rows is an ordinary standalone block" {
  for caption in ["", "Solo caption"] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("Before", 20, 15, 30)
    body.mark(@core.MARK_TABLE, "")
    body.fill_text(caption, 20, 35, 35)
    body.mark(@core.MARK_CELL, "A1")
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("After", 20, 75, 35)
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [hash]),
      MarkdownOptions::new(),
    )
    let middle = if caption == "" { "" } else { caption + "\n\n" }
    assert_eq(result.markdown, "Before\n\n" + middle + "After\n")
  }
}

///|
test "nested table captions stay in their owning cell" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_TABLE, "")
  body.fill_text("Outer caption", 20, 20, 50)
  body.mark(@core.MARK_CELL, "")
  body.fill_text("Outer cell", 20, 40, 50)
  body.mark(@core.MARK_TABLE, "")
  body.fill_text("Inner caption", 20, 60, 50)
  body.mark(@core.MARK_CELL, "A1")
  body.cell_value("Inner | complete")
  body.fill_text("Inner clipped", 20, 80, 50)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_CELL, "")
  body.fill_text("Next row", 20, 100, 40)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "Outer caption\n\n| |\n|---|\n" +
    "| Outer cell<br>Inner caption<br>Inner \\| complete |\n| Next row |\n",
  )
}

///|
test "an explicit table caption in a sheet preserves the separate sheet grid" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  body.mark(@core.MARK_CELL, "A9")
  body.fill_text("Sheet value", 10, 12, 45)
  body.mark(@core.MARK_END, "")
  body.mark(@core.MARK_TABLE, "")
  body.fill_text("Table caption", 10, 25, 50)
  body.mark(@core.MARK_CELL, "B2 col")
  body.fill_text("Direct table value", 10, 42, 65)
  body.mark(@core.MARK_END, "")
  let object = writer.add_part("obj", body.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("sheet"),
      "kind": Json::string("sheet"),
      "tile": Json::number(100),
      "tiles": Json::object({ "0,0": Json::string(object) }),
    }),
  )
  let result = write_bytes(writer.write_single(), MarkdownOptions::new())
  assert_eq(
    result.markdown,
    "| |\n|---|\n| Sheet value |\n\nTable caption\n\n| Direct table value |\n|---|\n",
  )
}

///|
test "a literal caption exclamation mark does not convert the next link into an image" {
  let writer = @core.DocumentWriter::new()
  let body = markdown_code_object()
  let mono = body.add_font({
    hash: None,
    family: "Consolas",
    weight: 400,
    style: 0,
  })
  body.mark(@core.MARK_TABLE, "")
  body.fill_text("!", 20, 30, 5)
  body.mark(@core.MARK_WRAP, "")
  body.fill_text("Details", 50, 30, 38)
  body.link(50, 20, 45, 18, "https://example.com/details")
  body.mark(@core.MARK_PARAGRAPH, "")
  body.fill_text("&copy;", 20, 50, 35)
  body.mark(@core.MARK_PARAGRAPH, "")
  body.font(mono, 10)
  body.fill_text("a&copy;!", 20, 70, 40)
  body.mark(@core.MARK_CELL, "A1 col")
  body.font(0, 10)
  body.fill_text("Value", 20, 90, 30)
  body.mark(@core.MARK_END, "")
  let hash = writer.add_part("obj", body.encode())
  let result = write_bytes(
    figure_alt_document(writer, [hash]),
    MarkdownOptions::new(),
  )
  assert_eq(
    result.markdown,
    "&#33;[Details](https://example.com/details) &amp;copy; `a&copy;!`\n\n| Value |\n|---|\n",
  )
}

///|
test "table captions keep line break and tab syntax literal" {
  for sample in [
    ("Quarterly report\r---", "Quarterly report ---"),
    ("Quarterly report\r\n---", "Quarterly report ---"),
    ("Quarterly report\n---", "Quarterly report ---"),
    ("One\rTwo\r\nThree\nFour", "One Two Three Four"),
    ("1.\tQuarterly report", "1\\.\tQuarterly report"),
    ("23)\tQuarterly report", "23\\)\tQuarterly report"),
    ("+\tQuarterly report", "\\+\tQuarterly report"),
    ("-\tQuarterly report", "\\-\tQuarterly report"),
    ("1.", "1\\."),
    ("+", "\\+"),
    ("-", "\\-"),
    ("2.5\tQuarterly report", "2.5\tQuarterly report"),
  ] {
    let (caption, expected) = sample
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("Before", 20, 15, 35)
    body.mark(@core.MARK_TABLE, "")
    body.fill_text(caption, 20, 35, 100)
    body.mark(@core.MARK_CELL, "A1 col")
    body.fill_text("Cell value", 20, 70, 55)
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("After", 20, 100, 35)
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [hash]),
      MarkdownOptions::new(),
    )
    assert_eq(
      result.markdown,
      "Before\n\n" + expected + "\n\n| Cell value |\n|---|\n\nAfter\n",
    )
  }
}

///|
test "a CRLF split across caption runs is one literal space" {
  for (first_text, second_text, first_code, second_code, link_mode, expected) in [
    ("Left\r", "\nRight", true, true, 0, "`Left Right`"),
    ("Left\r\nRight", "", true, true, 0, "`Left Right`"),
    ("Left\r", "\nRight", true, true, 1, "[`Left Right`](<https://example.com/a)b>)"),
    ("Left\r", "\nRight", false, false, 0, "Left Right"),
    ("Left\r", "\nRight", true, false, 2, "[`Left`](<https://example.com/a)b>) Right"),
    ("Left\r", "\nRight", false, true, 2, "[Left](<https://example.com/a)b>) `Right`"),
    ("Left\r", "\nRight", false, true, 3, "Left [`Right`](<https://example.com/a)b>)"),
    ("Left\r", "\n\nRight", true, true, 0, "`Left  Right`"),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    let font = body.add_font({
      hash: None,
      family: "Courier New",
      weight: 400,
      style: 0,
    })
    body.mark(@core.MARK_TABLE, "")
    body.font(if first_code { font } else { 0 }, 10)
    body.fill_text(first_text, 20, 34, 26)
    if link_mode == 1 {
      body.link(19, 24, 120, 16, "https://example.com/a)b")
    } else if link_mode == 2 {
      body.link(19, 24, 25, 16, "https://example.com/a)b")
    }
    if second_text != "" {
      body.mark(@core.MARK_WRAP, "")
      body.font(if second_code { font } else { 0 }, 10)
      body.fill_text(second_text, 46, 34, 30)
      if link_mode == 3 {
        body.link(45, 24, 40, 16, "https://example.com/a)b")
      }
    }
    body.font(0, 10)
    body.mark(@core.MARK_CELL, "A1 col")
    body.fill_text("Cell value", 20, 70, 55)
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let result = write_bytes(
      figure_alt_document(writer, [hash]),
      MarkdownOptions::new(),
    )
    assert_eq(result.markdown, expected + "\n\n| Cell value |\n|---|\n")
  }
}

///|
test "gridless sheet keeps rendered unpositioned table values and links" {
  for reference in [false, true] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_TABLE, "")
    body.fill_text("Table caption", 15, 22, 65)
    body.mark(@core.MARK_CELL, "")
    body.fill_text("Read | more", 20, 45, 60)
    body.link(20, 35, 60, 20, "https://example.com/table")
    body.mark(@core.MARK_CELL, "")
    body.cell_value("Complete | value")
    body.fill_text("Clipped", 125, 60, 35)
    body.mark(@core.MARK_CELL, "")
    body.cell_value("")
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("After", 20, 85, 30)
    let object = writer.add_part("obj", body.encode())
    let view : Map[String, Json] = {
      "id": Json::string("test"),
      "kind": Json::string("sheet"),
      "tile": Json::number(100),
    }
    if reference {
      let entry = Array::make(8, b'\x00')
      for i in 0..<16 {
        entry.push(@string.parse_int(object[i * 2:i * 2 + 2].to_owned(), radix=16).to_byte())
      }
      view["tilesRef"] = Json::string(writer.add_part("tile", Bytes::from_array(entry)))
    } else {
      view["tiles"] = Json::object({ "0,0": Json::string(object) })
    }
    writer.add_view(Json::object(view))
    let result = write_bytes(writer.write_single(), MarkdownOptions::new())
    assert_eq(
      result.markdown,
      "Table caption\n\n| |\n|---|\n" +
      "| [Read \\| more](https://example.com/table) |\n" +
      "| Complete \\| value |\n|  |\n\nAfter\n",
    )
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
    assert_eq(result.tables, 0)
  }
}

///|
test "gridless sheet keeps cached text when its drawing does not account for the index" {
  let expected_runs : Array[@core.IndexRun] = [
    { a: 0, b: 0, ordinal: 0, separator: 2, text: "Read | more" },
    { a: 1, b: 0, ordinal: 0, separator: 2, text: "Same note" },
    { a: 2, b: 0, ordinal: 0, separator: 2, text: "Same note" },
  ]
  for (kind, runs) in [
    ("match", expected_runs),
    ("extra", [..expected_runs, { a: 3, b: 0, ordinal: 0, separator: 2, text: "Index-only text" }]),
    ("repeat at another tile", [expected_runs[0], expected_runs[1], { ..expected_runs[2], a: 3 }]),
    ("repeat at another ordinal", [expected_runs[0], expected_runs[1], { ..expected_runs[2], ordinal: 4 }]),
    ("different line boundary", [expected_runs[0], expected_runs[1], { ..expected_runs[2], separator: 1 }]),
    ("significant whitespace", [expected_runs[0], expected_runs[1], { ..expected_runs[2], text: "Same  note" }]),
  ] {
    let writer = @core.DocumentWriter::new()
    let table = markdown_code_object()
    table.mark(@core.MARK_TABLE, "")
    table.mark(@core.MARK_CELL, "")
    table.fill_text("Read | more", 20, 45, 60)
    table.link(20, 35, 60, 20, "https://example.com/table")
    table.mark(@core.MARK_END, "")
    let table_hash = writer.add_part("obj", table.encode())
    let body = markdown_code_object()
    body.mark(@core.MARK_PARAGRAPH, "")
    body.fill_text("Same note", 10, 35, 40)
    let body_hash = writer.add_part("obj", body.encode())
    let text_index = writer.add_part("idx", @core.encode_text_index(runs))
    writer.add_view(Json::object({
      "id": Json::string("test"),
      "kind": Json::string("sheet"),
      "tile": Json::number(100),
      "tiles": Json::object({
        "0,0": Json::string(table_hash),
        "1,0": Json::string(body_hash),
        "2,0": Json::string(body_hash),
      }),
      "textIndex": Json::string(text_index),
    }))
    let result = write_bytes(writer.write_single(), MarkdownOptions::new())
    let expected = if kind == "match" {
      "| |\n|---|\n| [Read \\| more](https://example.com/table) |\n\nSame note\n\nSame note\n"
    } else {
      @core.index_plain_text(runs) + "\n"
    }
    assert_eq(result.markdown, expected, msg=kind)
    assert_true(result.warnings.is_empty())
  }
}

///|
test "gridless sheet retains text that the explicit table path cannot render" {
  for cached in [false, true] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_FIGURE, "")
    body.fill_text("Drawing before", 10, 20, 60)
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_TABLE, "")
    body.mark(@core.MARK_CELL, "")
    body.fill_text("Cell", 10, 45, 20)
    body.mark(@core.MARK_END, "")
    body.mark(@core.MARK_FIGURE, "")
    body.fill_text("Drawing after", 10, 70, 60)
    body.mark(@core.MARK_END, "")
    let hash = writer.add_part("obj", body.encode())
    let view : Map[String, Json] = {
      "id": Json::string("test"),
      "kind": Json::string("sheet"),
      "tile": Json::number(100),
      "tiles": Json::object({ "0,0": Json::string(hash) }),
    }
    if cached {
      let runs : Array[@core.IndexRun] = [
        for ordinal, text in ["Drawing before", "Cell", "Drawing after"] =>
          { a: 0, b: 0, ordinal, separator: 2, text }
      ]
      view["textIndex"] = Json::string(
        writer.add_part("idx", @core.encode_text_index(runs)),
      )
    }
    writer.add_view(Json::object(view))
    let result = write_bytes(writer.write_single(), MarkdownOptions::new())
    assert_eq(result.markdown, "Drawing before\nCell\nDrawing after\n")
    assert_true(result.warnings.is_empty())
  }
}

///|
test "gridless sheet retains the index when guessing changes prose order or boundaries" {
  for (kind, x1, y1, x2, y2, preserves_prose) in [
    ("same line", 10.0F, 30.0F, 100.0F, 30.0F, true),
    ("reverse x", 100.0F, 30.0F, 10.0F, 30.0F, false),
    ("reverse y", 10.0F, 70.0F, 10.0F, 30.0F, false),
    ("new paragraph", 10.0F, 30.0F, 10.0F, 70.0F, false),
    ("continues paragraph", 10.0F, 30.0F, 10.0F, 42.0F, true),
  ] {
    for cached in [false, true] {
      let writer = @core.DocumentWriter::new()
      let table = markdown_code_object()
      table.mark(@core.MARK_TABLE, "")
      table.mark(@core.MARK_CELL, "")
      table.fill_text("Value", 10, 25, 30)
      table.mark(@core.MARK_END, "")
      let body = markdown_code_object()
      body.fill_text("Do not approve", x1, y1, 70)
      body.mark(@core.MARK_LINE, "")
      body.fill_text("until reviewed", x2, y2, 60)
      let view : Map[String, Json] = {
        "id": Json::string("test"),
        "kind": Json::string("sheet"),
        "tile": Json::number(160),
        "tiles": Json::object({
          "0,0": Json::string(writer.add_part("obj", table.encode())),
          "1,0": Json::string(writer.add_part("obj", body.encode())),
        }),
      }
      if cached {
        let runs : Array[@core.IndexRun] = [
          { a: 0, b: 0, ordinal: 0, separator: 2, text: "Value" },
          { a: 1, b: 0, ordinal: 0, separator: 2, text: "Do not approve" },
          { a: 1, b: 0, ordinal: 1, separator: 1, text: "until reviewed" },
        ]
        view["textIndex"] = Json::string(
          writer.add_part("idx", @core.encode_text_index(runs)),
        )
      }
      writer.add_view(Json::object(view))
      let result = write_bytes(writer.write_single(), MarkdownOptions::new())
      assert_eq(
        result.markdown,
        if preserves_prose {
          "| |\n|---|\n| Value |\n\nDo not approve until reviewed\n"
        } else {
          "Value\nDo not approve until reviewed\n"
        },
        msg=kind,
      )
    }
  }
}

///|
test "gridless sheet keeps embedded paragraph breaks and nonbreaking space in non-table text" {
  for (kind, raw, other) in [
    ("blank line", "Stop processing\n\nApproval required", None),
    ("CRLF", "Stop processing\r\n\r\nApproval required", None),
    ("space before link", "Same\u{00A0}", Some("note")),
  ] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_TABLE, "")
    body.mark(@core.MARK_CELL, "")
    body.fill_text("Cell", 10, 25, 30)
    body.mark(@core.MARK_END, "")
    body.fill_text(raw, 10, 60, 60)
    let tail = match other {
      Some(text) => {
        body.mark(@core.MARK_WRAP, "")
        body.fill_text(text, 75, 60, 22)
        body.link(74, 50, 25, 17, "https://example.com/note")
        text
      }
      None => ""
    }
    let hash = writer.add_part("obj", body.encode())
    writer.add_view(Json::object({
      "id": Json::string("test"),
      "kind": Json::string("sheet"),
      "tile": Json::number(160),
      "tiles": Json::object({ "0,0": Json::string(hash) }),
    }))
    let result = write_bytes(writer.write_single(), MarkdownOptions::new())
    assert_eq(result.markdown, "Cell\n" + raw + tail + "\n", msg=kind)
  }
}

///|
test "gridless sheet keeps the paragraph boundary carried by an empty text node" {
  for container in ["caption", "list", "prose"] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    body.mark(@core.MARK_TABLE, "")
    if container == "caption" {
      body.fill_text("Stop processing", 10, 15, 65)
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("", 10, 30, 0)
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("Authorization required", 10, 45, 90)
    }
    body.mark(@core.MARK_CELL, "")
    body.fill_text("Cell", 10, 60, 30)
    body.mark(@core.MARK_END, "")
    if container != "caption" {
      if container == "list" {
        body.mark(@core.MARK_LIST, "bullet")
        body.mark(@core.MARK_LIST_ITEM, "")
      }
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("Stop processing", 10, 90, 65)
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("", 10, 105, 0)
      body.mark(@core.MARK_PARAGRAPH, "")
      body.fill_text("Authorization required", 10, 120, 90)
      body.mark(@core.MARK_END, "")
    }
    let hash = writer.add_part("obj", body.encode())
    writer.add_view(Json::object({
      "id": Json::string("test"),
      "kind": Json::string("sheet"),
      "tile": Json::number(160),
      "tiles": Json::object({ "0,0": Json::string(hash) }),
    }))
    let result = write_bytes(writer.write_single(), MarkdownOptions::new())
    let expected = match container {
      "caption" => "Stop processing\n\nAuthorization required\nCell\n"
      "list" => "Cell\nStop processing\n\nAuthorization required\n"
      _ => "| |\n|---|\n| Cell |\n\nStop processing\n\nAuthorization required\n"
    }
    assert_eq(result.markdown, expected, msg=container)
  }
}
