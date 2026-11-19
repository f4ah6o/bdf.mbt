///|
test "scientific and fractional displays" {
  let scientific = xlsx_parse_number_format("##0.0E+0", xlsx_default_palette())
  let (parts, _) = xlsx_format_numeric(scientific[0], 1000000000000000.0)
  assert_eq(parts.length(), 1)
  assert_eq(parts[0].text, "1000.0E+12")
  // Upstream a5e4d7a6: rounding carry, multi-digit mantissa, and no carry.
  for
    (code, value, expected) in [
      ("0.0E+0", 9.99, "1.0E+1"),
      ("00.0E+0", 12.3, "12.3E+0"),
      ("0.0E+0", 1.23, "1.2E+0"),
      ("0.0E+0", 0.0, "0.0E+0"),
      ("0E+0.0", 123.0, "1E+0.2"),
      ("0.0E-0", 123.0, "1.2E2"),
      ("##0.0E+0", 12345.0, "12.3E+3"),
      ("##0.0E+0", 0.0123, "12.3E-3"),
      (".0E+0", 1.23, "1.2E+0"),
      ("00.0E+0", 123.4, "12.3E+1"),
    ] {
    let parsed = xlsx_parse_number_format(code, xlsx_default_palette())
    let formatted = xlsx_format_number(parsed, value, false)
    assert_eq(formatted.text(), expected)
    assert_eq(formatted.general, false)
  }
  let fractional = xlsx_parse_number_format("# ?/?", xlsx_default_palette())
  let (parts, _) = xlsx_format_numeric(fractional[0], 1.5)
  let output = StringBuilder()
  for part in parts {
    if part.kind == 0 {
      output.write_string(part.text)
    }
  }
  assert_eq(output.to_string(), "1 1/2")
  for
    (code, value, expected) in [
      ("# ?/8", 1.375, "1 3/8"),
      ("# ?/?", 1.99, "2 "),
      ("?/8", 1.25, "10/8"),
      ("00/8", 1.25, "10/8"),
      ("?/?", 0.1, "1/9"),
      ("?/?", 0.0, "0/1"),
      ("?/?", 1.0e-13, "0/1"),
      ("# ?/?", 0.0, "0 "),
      ("?/00", 0.5, "1/20"),
    ] {
    let parsed = xlsx_parse_number_format(code, xlsx_default_palette())
    let formatted = xlsx_format_number(parsed, value, false)
    assert_eq(formatted.text(), expected)
    assert_eq(formatted.general, false)
  }
  // Accepted by upstream a5e4d7a6; this does not assert Excel format validity.
  for
    (code, expected) in [
      ("?/ ?", "3/ "),
      ("0.0 ?/?", "0. 1/2"),
      ("0E+0 ?/?", "0E+ 1/2"),
    ] {
    let parsed = xlsx_parse_number_format(code, xlsx_default_palette())
    let formatted = xlsx_format_number(parsed, 1.5, false)
    assert_eq(formatted.text(), expected)
    assert_eq(formatted.general, false)
  }
  // Signs after rounding to zero and at the upper nonzero-digit boundary.
  for (code, value, expected) in [("0.0", -0.01, "0.0"), ("0", -9.0, "-9")] {
    let parsed = xlsx_parse_number_format(code, xlsx_default_palette())
    let formatted = xlsx_format_number(parsed, value, false)
    assert_eq(formatted.text(), expected)
    assert_eq(formatted.general, false)
  }
}

///|
test "general formatting preserves its flag and guards recursive rounding" {
  let general = xlsx_parse_number_format("General", xlsx_default_palette())
  let formatted = xlsx_format_number(general, 12.5, false)
  assert_eq(formatted.text(), "12.5")
  assert_eq(formatted.general, true)
  let (negative, is_general) = xlsx_format_numeric(general[0], -1.0)
  assert_eq(negative.length(), 1)
  assert_eq(negative[0].text, "-1")
  assert_eq(is_general, true)
  let zero = xlsx_format_number(general, 0.0, false)
  assert_eq(zero.text(), "0")
  assert_eq(zero.general, true)
  assert_eq(
    xlsx_format_general(0x75154fdd7f73bf3fUL.reinterpret_as_double(), 6),
    "",
  )
  assert_eq(xlsx_format_general(1.2345678901234567, 11), "1.23456789")
}

///|
test "date formats preserve Excel's leap day and elapsed seconds" {
  let leap = xlsx_parse_number_format("yyyy-mm-dd", xlsx_default_palette())
  assert_eq(xlsx_format_number(leap, 60.0, false).text(), "1900-02-29")
  let elapsed = xlsx_parse_number_format("[ss]", xlsx_default_palette())
  assert_eq(
    xlsx_format_number(elapsed, 2958465.0, false).text(),
    "255611376000",
  )
  let era = xlsx_parse_number_format(
    "[$-411]ggge\"年\"m\"月\"d\"日\"",
    xlsx_default_palette(),
  )
  assert_eq(
    xlsx_format_number(era, 43587.0, false).text(),
    "令和1年5月2日",
  )
}

///|
test "tinted colors round like the Go implementation" {
  let base : XlsxRgb = {
    red: 211.0 / 255.0,
    green: 150.0 / 255.0,
    blue: 167.0 / 255.0,
  }
  assert_eq(xlsx_tint_color(base, 0.1).rgba(), 0xd7a1b0ffU)
}
