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
