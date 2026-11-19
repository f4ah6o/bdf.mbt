///|
/// The "?" placeholder reserves a digit-width gap, not a visible zero.
/// Upstream converter/xlsx/numfmt.go splitGaps/appendDigits maps each internal
/// NUL marker to a separate gap whose measurement text is "0".
test "numeric placeholder markers preserve gap and text pieces" {
  let cases : Array[(String, Array[(Int32, String)])] = [
    ("", []),
    ("12", [(0, "12")]),
    ("\u0000", [(1, "0")]),
    ("\u000012", [(1, "0"), (0, "12")]),
    ("12\u0000", [(0, "12"), (1, "0")]),
    ("1\u0000\u00002", [(0, "1"), (1, "0"), (1, "0"), (0, "2")]),
  ]
  for (digits, expected) in cases {
    let pieces : Array[XlsxFormatPiece] = []
    xlsx_append_digits(pieces, digits)
    assert_eq(pieces.length(), expected.length())
    for i in 0..<expected.length() {
      assert_eq(pieces[i].kind, expected[i].0)
      assert_eq(pieces[i].text, expected[i].1)
    }
  }
  // Optional fractional placeholders suppress even the last remaining zero.
  assert_eq(xlsx_fill_fraction("0", "#"), [""])
  // Keep a sign with its digit when distributing integer placeholders.
  assert_eq(xlsx_fill_integer("-9", "00"), ["0", "-9"])
  // Direct helper input: trailing separators remain one bounded unit.
  assert_eq(xlsx_fill_integer("-,,", "00"), ["0", "-,,"])
  // Upstream: mandatory zero, optional blank, then a digit-width gap.
  let parsed = xlsx_parse_number_format("0#\"|\"?0", xlsx_default_palette())
  let (pieces, general) = xlsx_format_numeric(parsed[0], 1.0)
  assert_eq(general, false)
  assert_eq(pieces.length(), 3)
  for (i, expected) in [(0, (0, "0|")), (1, (1, "0")), (2, (0, "1"))] {
    assert_eq(pieces[i].kind, expected.0)
    assert_eq(pieces[i].text, expected.1)
  }
  let fractional = xlsx_parse_number_format(
    "0.0#\"|\"?",
    xlsx_default_palette(),
  )
  let (pieces, general) = xlsx_format_numeric(fractional[0], 1.0)
  assert_eq(general, false)
  assert_eq(pieces.length(), 2)
  assert_eq(pieces[0].kind, 0)
  assert_eq(pieces[0].text, "1.0|")
  assert_eq(pieces[1].kind, 1)
  assert_eq(pieces[1].text, "0")
  // A missing whole part turns spaces into gaps, but not adjacent literals.
  let fractional = xlsx_parse_number_format(
    "# _x\"x\"?/?",
    xlsx_default_palette(),
  )
  let (pieces, general) = xlsx_format_numeric(fractional[0], 0.5)
  assert_eq(general, false)
  assert_eq(pieces.length(), 3)
  for (i, expected) in [(0, (1, " ")), (1, (1, "x")), (2, (0, "x1/2"))] {
    assert_eq(pieces[i].kind, expected.0)
    assert_eq(pieces[i].text, expected.1)
  }
  // Whole values reserve fraction positions even with mandatory zero digits.
  let whole_fraction = xlsx_parse_number_format("# 0/0", xlsx_default_palette())
  let (pieces, general) = xlsx_format_numeric(whole_fraction[0], 1.0)
  assert_eq(general, false)
  assert_eq(pieces.length(), 4)
  for
    (i, expected) in [
      (0, (0, "1 ")),
      (1, (1, "0")),
      (2, (1, "/")),
      (3, (1, "0")),
    ] {
    assert_eq(pieces[i].kind, expected.0)
    assert_eq(pieces[i].text, expected.1)
  }
  // A literal before the slash must not stop the numerator scan.
  let fractional = xlsx_parse_number_format("# ? /?", xlsx_default_palette())
  let (pieces, general) = xlsx_format_numeric(fractional[0], 0.5)
  assert_eq(general, false)
  assert_eq(pieces.length(), 2)
  for (i, expected) in [(0, (1, " ")), (1, (0, "1 /2"))] {
    assert_eq(pieces[i].kind, expected.0)
    assert_eq(pieces[i].text, expected.1)
  }

}

///|
test "numeric digit append merges adjacent text but never crosses a gap" {
  let pieces : Array[XlsxFormatPiece] = [{ kind: 0, text: "-", }]
  xlsx_append_digits(pieces, "1\u0000")
  xlsx_append_digits(pieces, "23")
  assert_eq(pieces.length(), 3)
  assert_eq(pieces[0].kind, 0)
  assert_eq(pieces[0].text, "-1")
  assert_eq(pieces[1].kind, 1)
  assert_eq(pieces[1].text, "0")
  assert_eq(pieces[2].kind, 0)
  assert_eq(pieces[2].text, "23")
}
