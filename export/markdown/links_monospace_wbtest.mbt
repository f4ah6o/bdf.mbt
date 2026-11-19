///|
test "Markdown inline monospace matches Go span boundaries and retains explicit fences" {
  // Synthetic BDF written with the pinned Go fixture generator.
  let input = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADgBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1l" +
    "dGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJtYWluIiwia2luZCI6InNjcm9s" +
    "bCIsInBhZ2VzIjpbeyJ3IjoxODAsImgiOjEwMCwibGF5ZXJzIjpbeyJyb2xlIjoiYm9keSIsIm9iaiI6IjFiYWIy" +
    "NjA3MWE0OWEyMDc1MDViOWVmMWRmYWFiNmZjIn1dfV19XSwicGFydHMiOlt7ImgiOiIxYmFiMjYwNzFhNDlhMjA3" +
    "NTA1YjllZjFkZmFhYjZmYyIsInQiOiJvYmoiLCJlbmMiOiJkZWZsYXRlLXJhdyIsImxlbiI6NTM3LCJzaXplIjox" +
    "NTExLCJvZmYiOjB9XX2kks1u004QwMeJncZJ+++/fJZwGYlbRV2fOeFYRRTRpiIgcfTinaamyW7idZqUExfufgQe" +
    "osceoj4Fxx54AB4B+SMYiwBC9m1+M/vbGc92e90XGiQfOgDYBdBdgNh5CPobRVg/Z8PalAwUcmYZr4hxNPH6M/Pe" +
    "XX9CvU+EumAjMpAJjnUWDgzkUtD2aRSN1ZO9PZqz0XhIli9He77kZDzipCJjnw8IGx7xAXkNVOyELNPh75lPIkJt" +
    "rl3U8YOlvw4vULN0X3LaCtkMdyKaRzvoRYF/5jUU+VJwfV9wC2BDaykm1K6iMDiJNdBaigm1qygMTq5qoDVdKZQc" +
    "MpXkNlP8GF15pHovWf+qpmnmYe+o1z923P2kou3KaRhQiEc0S+L1A6no/IzhoRQyASWfcUhimOLNvpyGPqErOeFx" +
    "mDLzWRCylCTRhsuUz3hQEONARBTGyRK+NCcAnXQXtlZsZOF0aklk1wCa3YzFjl0HOM6jp05+Sgf4mLMbZ9KGwmeU" +
    "fPUkshuF79vfDWuZ4fTnjpqZIWE3S4MJMC9YdlML4DJnC6eTzma3Ab7+qBtnoudpAYDnrI+zIwmJU7JR6ua/Ff9n" +
    "c8U8//92nq0VhluFAZe93wawC5bNeAfgbc7isvVuyaqvsGZ19wor/MlgVDY0KhvWKhualQ1mZUOrsqFd2bD+D4b7" +
    "+ZvcLgyX3VLmwS+Z5a2dIrNwJm34PgA=",
  )
  for internal_links in [false, true] {
    let internal = if internal_links { "[`arg`](#dest)" } else { "`arg`" }
    let expected = "Use `value` now.\n\n" +
      "Read  `a``b`  now.\n\n" +
      "See [`name`](https://example.com/code) and " +
      internal +
      " **done**\n\n" +
      "Edge ```edge``` safe.\n\n" +
      "Adjacent `x``y` z.\n\n" +
      "Try `x`.\n\n".repeat(8) +
      "Try x.\n\n" +
      "```\nraw *text* `tick`\nsecond\n```\n\nEnd.\n"
    let result = write_bytes(input, {
      ..MarkdownOptions::new(),
      internal_links,
    })
    assert_eq(result.markdown, expected)
    assert_eq(result.views, 1)
    assert_eq(result.images, 0)
    assert_eq(result.tables, 0)
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
  }
}
