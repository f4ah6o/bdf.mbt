///|
// Synthetic fixture shared with the pinned Go exporter comparison.
const TABLE_MODE_BDF : String = "YmRmAAEAAAAgAAAAAAAAADQBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1ldGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJwYWdlcyIsImtpbmQiOiJmaXhlZCIsInBhZ2VzIjpbeyJ3IjoyMDAsImgiOjI0MCwibGF5ZXJzIjpbeyJyb2xlIjoiYm9keSIsIm9iaiI6Ijk1Yjk1YTQ3YmFlN2Q2Y2U4Y2UyM2YyOTg0MjlkNDViIn1dfV19XSwicGFydHMiOlt7ImgiOiI5NWI5NWE0N2JhZTdkNmNlOGNlMjNmMjk4NDI5ZDQ1YiIsInQiOiJvYmoiLCJlbmMiOiJpZGVudGl0eSIsImxlbiI6MTkxLCJzaXplIjoxOTEsIm9mZiI6MH1dfUJPQkoBAAAAAACgQQAAoEIAAIxCAACMQgcABmJlZm9yZQRjb2RlByAgeCBgeWAHd3JhcHBlZAYgICBgYGAFYWZ0ZXIAAAEBCnNhbnMtc2VyaWaQAQAAAGcaAAAAIEFxAAAwAQAAoEEAAKBCAACMQnELAHEAAjADAACgQQAAyEIAAIxCcQEAMAQAAKBBAADcQgAAjEJxCwBxAAIwBQAAoEEAAPBCAACMQnELAHEAADAGAACgQQAAFkMAAIxCcQsA"

///|
test "markdown accepts the four upstream table mode values" {
  let input = @base64.decode(TABLE_MODE_BDF)
  for mode in ["", "inline", "files", "none"] {
    let result = write_bytes(input, { ..MarkdownOptions::new(), tables: mode, })
    assert_eq(
      result.markdown,
      "before\n\n````\n  x `y` wrapped\n   ```\n````\n\nafter\n",
    )
    assert_true(result.files.is_empty())
    assert_true(result.warnings.is_empty())
    assert_eq(result.views, 1)
    assert_eq(result.images, 0)
    assert_eq(result.tables, 0)
  }
}

///|
test "markdown rejects an invalid table mode" {
  let input = @base64.decode(TABLE_MODE_BDF)
  let error = try {
    ignore(write_bytes(input, { ..MarkdownOptions::new(), tables: "invalid", }))
    "accepted"
  } catch {
    MarkdownError(message) => message
    _ => "unexpected"
  }
  assert_eq(
    error, "markdownbdf: Tables must be inline, files or none, not \"invalid\"",
  )
}

///|
test "markdown reports an unknown view before rejecting its table mode" {
  let input = @base64.decode(TABLE_MODE_BDF)
  let error = try {
    ignore(
      write_bytes(input, {
        ..MarkdownOptions::new(),
        views: ["no-such-view"],
        tables: "invalid",
      }),
    )
    "accepted"
  } catch {
    MarkdownError(message) => message
    _ => "unexpected"
  }
  assert_eq(error, "markdownbdf: no view \"no-such-view\"")
}
