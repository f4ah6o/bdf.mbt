///|
/// No integer placeholders does not discard a nonzero integer part.
/// Pinned upstream numfmt.go formatNumeric inserts it before the decimal
/// text piece, preserving a preceding gap and avoiding a second integer
/// when the format already has an integer placeholder.
test "decimal-only formats retain integer digits at the decimal point" {
  // A finite input survives overflow in the decimal rounding intermediate.
  assert_eq(xlsx_round_away(1.0e308, 1), 1.0e308)
  let cases : Array[(String, Double, Array[(Int32, String)])] = [
    (".00", 12.5, [(0, "12"), (0, ".50")]),
    (".00", -12.5, [(0, "-12"), (0, ".50")]),
    (".00", 0.5, [(0, ".50")]),
    ("_..00", 12.5, [(1, "."), (0, "12"), (0, ".50")]),
    ("0.00", 12.5, [(0, "12.50")]),
  ]
  for (code, value, expected) in cases {
    let sections = xlsx_parse_number_format(code, xlsx_default_palette())
    let (pieces, general) = xlsx_format_numeric(sections[0], value)
    assert_false(general)
    assert_eq(pieces.length(), expected.length())
    for i in 0..<expected.length() {
      assert_eq(pieces[i].kind, expected[i].0)
      assert_eq(pieces[i].text, expected[i].1)
    }
  }
}
