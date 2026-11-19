///|
// Synthetic input and expected output verified with the pinned Go exporter.
test "Markdown writes explicit font emphasis with the same link boundaries" {
  let data = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADMBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJwYWdlIiwia2luZCI6ImZpeGVkIiwicGFnZXMiOlt7InciOjQwMCwiaCI6NTAwLCJsYXllcnMiOlt7InJvbGUiOiJib2R5Iiwib2JqIjoiM2MyZjc5YTFjZmEzMmI2MzQwMmJkYmI0M2JlZmM2MDEifV19XX1dLCJwYXJ0cyI6W3siaCI6IjNjMmY3OWExY2ZhMzJiNjM0MDJiZGJiNDNiZWZjNjAxIiwidCI6Im9iaiIsImVuYyI6ImlkZW50aXR5IiwibGVuIjo0OTcsInNpemUiOjQ5Nywib2ZmIjowfV19Qk9CSgEAAAAAAKBBAADIQgAAf0MAAKBCEAAGUGxhaW4gBWZpcnN0BiBuZXh0IBRodHRwczovL2V4YW1wbGUuY29tLwRhbmQgBWJvdGgqBiB0aGVuIAZzdHJvbmcHI3BhZ2U9MgEyBlRpdGxlIAhlbXBoYXNpcwdub3JtYWwgBml0YWxpYxRodHRwczovL2V4YW1wbGUub3JnLwAABQEFc2VyaWaQAQABBXNlcmlmkAEBAQVzZXJpZlgCAAEFc2VyaWa8AgEBBXNlcmlmVwIAAACeAnEAABoAAAAgQTABAACgQQAAyEIAAAxCGgEAACBBMAIAAFxCAADIQgAA8EEwAwAAqkIAAMhCAAA0QnAAAFxCAAC0QgAAlkIAAKBBBBoAAAAgQTAFAAACQwAAyEIAAPBBGgMAACBBMAYAACBDAADIQgAAIEIaAAAAIEEwBwAASEMAAMhCAAAMQhoCAAAgQTAIAABrQwAAyEIAACBCcAAAa0MAALRCAAAgQgAAoEEJcQsAcQYKGgIAACBBMAsAAKBBAAAMQwAADEIaAwAAIEEwDAAAXEIAAAxDAABcQnELAHEAABoEAAAgQTANAACgQQAANEMAACBCGgEAACBBMA4AAHBCAAA0QwAADEJwAACgQQAAKkMAAJZCAACgQQ9xCwA=",
  )
  let defaults = MarkdownOptions::new()
  for internal_links in [false, true] {
    let result = write_bytes(data, { ..defaults, internal_links, })
    let strong = if internal_links {
      "[**strong**](#page=2)"
    } else {
      "**strong**"
    }
    assert_eq(
      result.markdown,
      "Plain [*first next*](https://example.com/) and ***both\\**** then " +
      strong +
      "\n\n## Title *emphasis*\n\n" +
      "[normal](https://example.org/) [*italic*](https://example.org/)\n",
    )
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
}

///|
test "Markdown emphasis keeps no-break spaces outside its markers and preserves heading and code boundaries" {
  let data = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADMBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJwYWdlIiwia2luZCI6ImZpeGVkIiwicGFnZXMiOlt7InciOjQwMCwiaCI6NTAwLCJsYXllcnMiOlt7InJvbGUiOiJib2R5Iiwib2JqIjoiZDViN2Q4MjA1ZGZmYmVmNjI5YmQyMmVmOGU4ZWE2YTAifV19XX1dLCJwYXJ0cyI6W3siaCI6ImQ1YjdkODIwNWRmZmJlZjYyOWJkMjJlZjhlOGVhNmEwIiwidCI6Im9iaiIsImVuYyI6ImlkZW50aXR5IiwibGVuIjo0NTYsInNpemUiOjQ1Niwib2ZmIjowfV19Qk9CSgEAAAAAAKBBAAC0QgAAyEIAACBDDgAGUHJlZml4CsKgYWNjZW50wqAGU3VmZml4BUZpcnN0BnNlY29uZAVTdGFydAEgA0VuZAEzBlNlY29uZBRodHRwczovL2V4YW1wbGUub3JnLwRjb2RlCSAgKipyYXcqKgAABAEFc2VyaWaQAQABBXNlcmlmkAEBAQVzZXJpZlgCAAEFc2VyaWa8AgEAAKACcQAAGgAAACBBMAEAAKBBAAC0QgAA8EEaAQAAIEEwAgAASEIAALRCAAAgQhoAAAAgQTADAAC0QgAAtEIAAPBBcQsAcQAAGgIAACBBMAQAAKBBAAACQwAA8EEaAQAAIEEwAAAASEIAAAJDAAAAABoCAAAgQTAFAABIQgAAAkMAAPBBcQsAcQAAGgAAACBBMAYAAKBBAAAqQwAA8EEaAgAAIEEwBwAASEIAACpDAACgQBoBAAAgQTAIAABcQgAAKkMAAMhBcQsAcQYJGgAAACBBMAQAAKBBAABSQwAA8EEaAgAAIEEwCgAASEIAAFJDAADwQXAAAKBBAABIQwAAcEIAAKBBC3ELAHEADBoDAAAgQTANAACgQQAAekMAACBCcQsA",
  )
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(
    result.markdown,
    "Prefix\u{00A0}*accent*\u{00A0}Suffix\n\n**First** **second**\n\nStart  *End*\n\n### [First](https://example.org/)[Second](https://example.org/)\n\n```\n  **raw**\n```\n",
  )
}

///|
test "Markdown emphasis keeps an empty style transition within a single text line" {
  let data = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADMBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJwYWdlIiwia2luZCI6ImZpeGVkIiwicGFnZXMiOlt7InciOjQwMCwiaCI6NTAwLCJsYXllcnMiOlt7InJvbGUiOiJib2R5Iiwib2JqIjoiZTdiZTUwMjAwMGUxNGFiYmIyMzMxYzc1ZDA5MzhhN2YifV19XX1dLCJwYXJ0cyI6W3siaCI6ImU3YmU1MDIwMDBlMTRhYmJiMjMzMWM3NWQwOTM4YTdmIiwidCI6Im9iaiIsImVuYyI6ImlkZW50aXR5IiwibGVuIjoxMzEsInNpemUiOjEzMSwib2ZmIjowfV19Qk9CSgEAAAAAAKBBAAACQwAAcEIAAAAAAwAFRmlyc3QGc2Vjb25kAAACAQVzZXJpZpABAQEFc2VyaWZYAgAAAEJxAAAaAQAAIEEwAQAAoEEAAAJDAADwQRoAAAAgQTAAAABIQgAAAkMAAAAAGgEAACBBMAIAAEhCAAACQwAA8EFxCwA=",
  )
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(result.markdown, "**First** **second**\n")
}

///|
test "Markdown prose trims exactly the Go Unicode whitespace boundaries" {
  let spaces = [
    "\u{0009}", "\u{000A}", "\u{000B}", "\u{000C}", "\u{000D}", "\u{0020}", "\u{0085}",
    "\u{00A0}", "\u{1680}", "\u{2000}", "\u{2001}", "\u{2002}", "\u{2003}", "\u{2004}",
    "\u{2005}", "\u{2006}", "\u{2007}", "\u{2008}", "\u{2009}", "\u{200A}", "\u{2028}",
    "\u{2029}", "\u{202F}", "\u{205F}", "\u{3000}",
  ]
  for space in spaces {
    assert_eq(markdown_trim_prose(space + "accent" + space), "accent")
  }
  for
    boundary in [
      "\u{0000}", "\u{001C}", "\u{180E}", "\u{200B}", "\u{202A}", "\u{FEFF}",
    ] {
    let text = boundary + "accent" + boundary
    assert_eq(markdown_trim_prose(text), text)
  }
}

///|
test "Markdown wrapping joins the same visible text across an off-line empty run" {
  let data = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADMBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJwYWdlIiwia2luZCI6ImZpeGVkIiwicGFnZXMiOlt7InciOjQwMCwiaCI6NTAwLCJsYXllcnMiOlt7InJvbGUiOiJib2R5Iiwib2JqIjoiMmMzNmJlOTM1ZDU4MzY0NzY3YmU2ZTgyOWY2M2E1ZjYifV19XX1dLCJwYXJ0cyI6W3siaCI6IjJjMzZiZTkzNWQ1ODM2NDc2N2JlNmU4MjlmNjNhNWY2IiwidCI6Im9iaiIsImVuYyI6ImlkZW50aXR5IiwibGVuIjoxMjcsInNpemUiOjEyNywib2ZmIjowfV19Qk9CSgEAAAAAAKBBAAACQwAAlkIAAABBAwAFRmlyc3QGc2Vjb25kAAABAQVzZXJpZpABAAAASHEAABoAAAAgQTABAACgQQAAAkMAAPBBcQUAGgAAACBBMAAAAEhCAAAIQwAAAABxBQAaAAAAoEEwAgAASEIAAApDAAA0QnELAA==",
  )
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(result.markdown, "Firstsecond\n")
  assert_true(result.warnings.is_empty())
}

///|
test "Markdown wrapping joins visible text with no intervening empty run" {
  let data = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADMBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJwYWdlIiwia2luZCI6ImZpeGVkIiwicGFnZXMiOlt7InciOjQwMCwiaCI6NTAwLCJsYXllcnMiOlt7InJvbGUiOiJib2R5Iiwib2JqIjoiODUyZGQ5YWExZTZmYmVkYjRiOTU5YTkzOWU4YTcwNGIifV19XX1dLCJwYXJ0cyI6W3siaCI6Ijg1MmRkOWFhMWU2ZmJlZGI0Yjk1OWE5MzllOGE3MDRiIiwidCI6Im9iaiIsImVuYyI6ImlkZW50aXR5IiwibGVuIjoxMDQsInNpemUiOjEwNCwib2ZmIjowfV19Qk9CSgEAAAAAAKBBAAACQwAAlkIAAABBAwAFRmlyc3QGc2Vjb25kAAABAQVzZXJpZpABAAAAMXEAABoAAAAgQTABAACgQQAAAkMAAPBBcQUAGgAAAKBBMAIAAEhCAAAKQwAANEJxCwA=",
  )
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(result.markdown, "Firstsecond\n")
  assert_true(result.warnings.is_empty())
}

///|
test "Markdown guessed lines preserve adjacent empty styles and ignore empty paragraph edges" {
  let data = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADMBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJwYWdlIiwia2luZCI6ImZpeGVkIiwicGFnZXMiOlt7InciOjQwMCwiaCI6NTAwLCJsYXllcnMiOlt7InJvbGUiOiJib2R5Iiwib2JqIjoiM2RlNDZlMzFlNDA0N2NiNjAwMTg3YWVmZDEzMWEwZjAifV19XX1dLCJwYXJ0cyI6W3siaCI6IjNkZTQ2ZTMxZTQwNDdjYjYwMDE4N2FlZmQxMzFhMGYwIiwidCI6Im9iaiIsImVuYyI6ImlkZW50aXR5IiwibGVuIjoyNzcsInNpemUiOjI3Nywib2ZmIjowfV19Qk9CSgEAAAAAACBBAADIQgAAtEIAAAJDBAAFRmlyc3QGc2Vjb25kDk5leHQgcGFyYWdyYXBoAAADAQVzZXJpZpABAAEFc2VyaWaQAQEBBXNlcmlmWAIAAAC6AXEAABoBAADwQjAAAAAgQQAAyEIAAAAAGgIAACBBMAEAAKBBAADIQgAA8EEaAAAAIEEwAAAASEIAAMhCAAAAABoBAAAgQTAAAABIQgAAyEIAAAAAGgIAACBBMAIAAEhCAADIQgAADEIaAQAA8EIwAAAAqkIAAMhCAAAAABoBAAAgQTAAAAAgQQAAIEMAAAAAGgAAACBBMAMAAKBBAABmQwAAoEIaAQAA8EIwAAAAyEIAAGZDAAAAAHELAA==",
  )
  let result = write_bytes(data, MarkdownOptions::new())
  assert_eq(result.markdown, "**First**  **second**\n\nNext paragraph\n")
  assert_true(result.warnings.is_empty())
}

///|
test "Markdown prose preserves no-break spaces at emphasis and link boundaries" {
  for (mark, prefix) in [("", ""), ("quote", "> ")] {
    let writer = @core.DocumentWriter::new()
    let body = markdown_code_object()
    let italic = body.add_font({
      hash: None, family: "sans-serif", weight: 400, style: 1,
    })
    body.mark(@core.MARK_PARAGRAPH, mark)
    body.fill_text("No\u{00A0}", 20, 41, 22)
    body.mark(@core.MARK_WRAP, "")
    body.font(italic, 10)
    body.fill_text("charge\u{202F}", 50, 41, 30)
    body.mark(@core.MARK_WRAP, "")
    body.font(0, 10)
    body.fill_text("today", 88, 41, 26)
    body.link(87, 32, 30, 16, "https://example.com/terms")
    body.mark(@core.MARK_PARAGRAPH, mark)
    body.fill_text("First", 20, 75, 23)
    body.mark(@core.MARK_WRAP, "")
    body.font(italic, 10)
    body.fill_text(" \u{00A0}\u{202F} ", 49, 75, 11)
    body.mark(@core.MARK_WRAP, "")
    body.font(0, 10)
    body.fill_text("Second", 64, 75, 35)
    body.mark(@core.MARK_END, "")
    let object = writer.add_part("obj", body.encode())
    let result = write_bytes(figure_alt_document(writer, [object]), MarkdownOptions::new())
    assert_eq(
      result.markdown,
      prefix + "No\u{00A0}*charge*\u{202F}[today](https://example.com/terms)" +
      (if mark == "" { "\n\n" } else { "\n>\n" }) +
      prefix + "First \u{00A0}\u{202F} Second\n",
    )
    assert_true(result.warnings.is_empty())
  }
}
