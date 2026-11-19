///|
test "Markdown scripts retain meanings of ordinary runs and explicit fences" {
  // Go supplies the synthetic baseline. The backtick in the last span
  // follows the literal-preserving code span rules from the exporter.
  let input = @base64.decode(
    "YmRmAAEAAAAgAAAAAAAAADgBAAAAAAAAAAAAAAAAAAB7ImJkZiI6MSwib3BzZXQiOjEsInVuaXQiOiJwdCIsIm1l" +
    "dGEiOnsiZ2VuZXJhdG9yIjoiYmRmLWdvLzAuMSJ9LCJ2aWV3cyI6W3siaWQiOiJtYWluIiwia2luZCI6InNjcm9s" +
    "bCIsInBhZ2VzIjpbeyJ3IjoyMDAsImgiOjE0MCwibGF5ZXJzIjpbeyJyb2xlIjoiYm9keSIsIm9iaiI6ImE5MTVl" +
    "OTQ5NjVhMTk5YjY1NzE0MTc4ODRkODMxNGMxIn1dfV19XSwicGFydHMiOlt7ImgiOiJhOTE1ZTk0OTY1YTE5OWI2" +
    "NTcxNDE3ODg0ZDgzMTRjMSIsInQiOiJvYmoiLCJlbmMiOiJkZWZsYXRlLXJhdyIsImxlbiI6NDYzLCJzaXplIjox" +
    "MDIyLCJvZmYiOjB9XX2UkTFv00Acxd+lLbRNaEmBSnTh/wV6iRATiip8CCli6cLAyJFcmpOcO9t3UUyniImRATFn" +
    "rhgZK8RHqJj7IZiZkHOGOFVagSXbuv89//zeO3EsXjIUF0XAEwH8EsB7sQ+Ws8cN0o5cOpaZ6nPWrR8X64n0KuNN" +
    "sob8UNFb6VSsjeL7NNF+SCody5gG1nhy+lTxvTCWNNF9ldGJTDg73enoo1h7lcm409JHDXJevnPkVe75wdD7xD1t" +
    "tVQuR0mseM+OWq6X6cQ/zGnslJv/d2Dj2E60OaFsbPh6z/bV+gvT52y0Ve45/mgVamSNPQw8ZnbfLDtpUqZGUhtH" +
    "5ZADa2zbSeMOncr04CNDdXleY2zzuTXOxtKd1xhwtpECBwCmUZuFWruieBczito1YFZW/f1ZqVsDLkodRFrHgrB+" +
    "PeF1lbBxLeEGD92qh1v/TpiuTnH7fz10xBXCJvBKrCRsBcKHkGKeqb0desgFcCZKXR34IYLuZ5QEQV8As6LaqLFg" +
    "BgcUXXFwp3gGB1/DSezcnGHRwpLf3Yp6OcndsPMlJKlVObO/7GnUbhYJSp0ok3yapyjuvSXmvcC8rDLvh08uBPD5" +
    "TzsPgG8CuBQAibSO3wMA",
  )
  let expected = "x<sup>2</sup> is squared.\n" +
    "\n" +
    "H<sub>2</sub>O is water.\n" +
    "\n" +
    "x2 on the baseline.\n" +
    "\n" +
    "x2 with equal font size.\n" +
    "\n" +
    "x <sup>2</sup> with a wider gap.\n" +
    "\n" +
    "z[<sup>***\\<i\\>literal\\</i\\>***</sup>](https://example.com/script) stays text.\n" +
    "\n" +
    "<sup>2</sup>x uses the following run.\n" +
    "\n" +
    "```\n" +
    "x2\n" +
    "```\n" +
    "\n" +
    "End.\n" +
    "\n" +
    "m[<sup>`2`</sup>](https://example.com/mono-script) follows.\n" +
    "\n" +
    "n<sup>`` `<i>literal</i> ``</sup> remains literal.\n"
  let actual = write_bytes(input, MarkdownOptions::new())
  assert_eq(actual.markdown, expected)
  assert_eq(actual.views, 1)
  assert_eq(actual.images, 0)
  assert_eq(actual.tables, 0)
  assert_true(actual.files.is_empty())
  assert_true(actual.warnings.is_empty())
}

///|
test "Markdown scripts use Go strict thresholds and nearest eligible baseline" {
  let base = { ..indexed_text_run(0, "base"), size: 20.0, y: 50.0, }
  let small = { ..indexed_text_run(0, "small"), size: 10.0, y: 45.0, }
  for
    (y, expected) in [
      (47.0, Baseline),
      (46.9, Superscript),
      (26.0, Baseline),
      (26.1, Superscript),
      (51.0, Baseline),
      (51.1, Subscript),
      (66.0, Baseline),
      (65.9, Subscript),
    ] {
    assert_true(markdown_run_shift([base, { ..small, y, }], 1) == expected)
  }
  let same_ratio = { ..base, size: 23.0, }
  assert_true(
    markdown_run_shift([same_ratio, { ..small, size: 20.0, }], 1) == Baseline,
  )
  assert_true(
    markdown_run_shift(
      [{ ..same_ratio, size: 24.0, }, { ..small, size: 20.0, }],
      1,
    ) ==
    Superscript,
  )
  let next = { ..base, y: 43.0, }
  assert_true(markdown_run_shift([base, small, next], 1) == Superscript)
  assert_true(
    markdown_run_shift([{ ..base, alt_text: true, }, small, next], 1) ==
    Subscript,
  )
  assert_true(
    markdown_run_shift([base, { ..small, alt_text: true, }], 1) == Baseline,
  )
  assert_true(
    markdown_run_shift([base, { ..small, size: 0.0, }], 1) == Baseline,
  )
}

///|
test "Markdown script adjacency requires a positive advance and a strict gap" {
  let first = {
    ..indexed_text_run(0, "base"),
    x: 10.0,
    size: 20.0,
    advance: 10.0,
  }
  let second = { ..indexed_text_run(0, "script"), x: 25.9, }
  assert_true(markdown_runs_adjacent(first, second))
  assert_false(markdown_runs_adjacent(first, { ..second, x: 26.0, }))
  assert_false(markdown_runs_adjacent({ ..first, advance: 0.0, }, second))
  assert_false(markdown_runs_adjacent(first, { ..second, x: 0.0, }))
}
