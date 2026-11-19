///|
test "Markdown inline monospace keeps literal text and retains explicit fences" {
  // Synthetic BDF written with the pinned Go fixture generator.
  let input = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADgBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1l" +
    "dGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJtYWluIiwia2luZCI6InNjcm9s" +
    "bCIsInBhZ2VzIjpbeyJ3IjoxODAsImgiOjEwMCwibGF5ZXJzIjpbeyJyb2xlIjoiYm9keSIsIm9iaiI6IjI0NWNj" +
    "OWMzNjNkMzBhYWQxMWZhYWZiNzM4OGQyZGFhIn1dfV19XSwicGFydHMiOlt7ImgiOiIyNDVjYzljMzYzZDMwYWFk" +
    "MTFmYWFmYjczODhkMmRhYSIsInQiOiJvYmoiLCJlbmMiOiJkZWZsYXRlLXJhdyIsImxlbiI6Njc0LCJzaXplIjoy" +
    "MzM2LCJvZmYiOjB9XX2k0k1PE10UB/Az7UzpC30KDw8Ptb4dRY022nZNCHE6wYgRSqwmJsZkLnMP7ch0pswdoLhy" +
    "474fwQ/BkgVh5cdg4dKFH8HMSx2qRTTT3fmfc389d3KbreYzCfwfqgDYBJjXAIbqPZBfCcL0PrNSe6Sg7RzUlBfE" +
    "OObw9BPTt04/otwmQtlmPVKQ2RzTzO0oyB2byl3P64ulep0GrNe3qGY4vbrhcFIWOQlPWeUdwoxOvEN6BgXbplpO" +
    "5e+YQbaH0kA6TOP7mvzSPUSpJhsOp1mXHWDVo4FXRd0zjR09I8hwbC6v2ryW0RxOS5hm+paCZPNaWtf1PGKfcU4c" +
    "ccaiba+Yd81O18tbTHhl/Y1leuQyCy22Rdbb+4t9i5n2g/IFuT6vL1NvZXTIY53lOvVW5vTqKKJev8uEKaoLFxAA" +
    "RSkvmC0eCXLN7aEE58vjFEhZzbGFYzHh90rB1EPUnA3Res7axylJyq23NlrtTVVb9ScKmrPnmuTiBh349fSaI2h/" +
    "h+G6YztD6SdPWSfbCuJS29lzDUL/o+GmG2S5J6bLgsSvihoTBuNmnChrtkfu0H8pX4u7AJXgwTSk+NmcqJWUXzVS" +
    "ANlmmA3VRhpgM6oeq9EpGeBDlJ2puwWIPWXMS/tVIxN73y4XpkKhe36jbCj42dlIyAEM4iz8pzzAUZSdqJXgbo0C" +
    "wJcfc/0QehoMAOjqdD884ifDICmObfPPhO9TmnCfmQvvMztB+DcWcLT7HEAjzsI7/gfwOsqG4+r8mCpPUMO5/2MV" +
    "ficoiYVMYmEqsZBNLOQSC/nEQiGxMP0XwkL0JsuxcNQc61z5pTP610rcORnf5+r5TuRci/f53IzmrgNktCi7XCgl" +
    "Fm4kFm4mFjCxcCuxcDuxsJhYuJNYuPsHwvcBAA==",
  )
  for internal_links in [false, true] {
    let internal = if internal_links { "[`arg`](#dest)" } else { "`arg`" }
    let expected = "Use `value` now.\n\n" +
      "Read  \u{00A0}``a`b``  now.\n\n" +
      "See [`name`](https://example.com/code) and " +
      internal +
      " **done**\n\n" +
      "Edge `` `edge` `` safe.\n\n" +
      "Adjacent `xy` z.\n\n" +
      "Try `x`.\n\n".repeat(8) +
      "Try x.\n\n" +
      "```\nraw *text* `tick`\nsecond\n```\n\nEnd.\n\n" +
      "Code: ``a`b`` end.\n\n" +
      "Code: `` `edge` `` end.\n\n" +
      "Code: ```` ``` ```` end.\n\n" +
      "Code:   `padded`   end.\n\n" +
      "Code: `left right last` end.\n\n" +
      "Code: `` `[literal label](#plain) `` end.\n\n" +
      "Code: `` [literal label](#plain)` `` end.\n\n" +
      "Code: `` `<em>literal tag</em> `` end.\n\n" +
      "Code: `` `*literal emphasis* `` end.\n\n" +
      "Code: `[literal label](#plain)` end.\n"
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

///|
test "adjacent Markdown code spans respect empty style boundaries and spaces" {
  let font : @core.Font = {
    hash: None,
    family: "Consolas",
    weight: 400,
    style: 0,
  }
  let first = { ..indexed_text_run(-1, "x"), font: Some(font), }
  let last = {
    ..indexed_text_run(-1, "y"),
    font: Some({ ..font, weight: 700, }),
  }
  let empty = indexed_text_run(-1, "")
  let content : @render.TextContent = { runs: [], links: [], nodes: [], }
  let options = MarkdownOptions::new()
  assert_eq(markdown_inline(content, [first, last], options), "`xy`")
  assert_eq(
    markdown_inline(content, [{ ..first, text: "x ", }, last], options),
    "`x` `y`",
  )
  assert_eq(
    markdown_inline(
      content,
      [first, empty, { ..last, text: "`[y](#plain)", }],
      options,
    ),
    "`x`\\`\\[y\\](#plain)",
  )
}
