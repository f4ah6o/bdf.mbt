///|
test "SVG value trims match Go Unicode White Space" {
  for
    code in [
      9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197,
      8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288,
    ] {
    assert_true(svg_go_space(code))
  }
  for code in [0, 8, 14, 8203, 65279] {
    assert_false(svg_go_space(code))
  }
  assert_eq(svg_trim_space("\u{000C}red\u{00A0}"), "red")
  let current : Color = { r: 0.0, g: 0.0, b: 0.0, a: 1.0, }
  assert_eq(
    parse_color("\u{000C}red", current~),
    Some({ r: 1.0, g: 0.0, b: 0.0, a: 1.0, }),
  )
  assert_eq(parse_length("10px\u{00A0}", ref=100.0, em=10.0), Some(10.0))
  assert_eq(parse_declarations("\u{000C}fill:red !important\u{000C}"), [
    ("fill", "red"),
  ])
  assert_eq(parse_transform("translate\u{00A0}(10)").e, 10.0)
  // ParseNumber intentionally uses upstream's narrower ASCII separators.
  assert_false(parse_number("\u{00A0}10").2)
}

///|
test "SVG casing matches Go simple Unicode lowercase" {
  assert_eq(svg_go_lower("İẞΣ𐐀"), "ißσ𐐨")
  assert_eq(parse_length("10İN", ref=100.0, em=10.0), Some(960.0))
  let current : Color = { r: 0.0, g: 0.0, b: 0.0, a: 1.0, }
  assert_eq(parse_color("whİte", current~), Some({ r: 1.0, g: 1.0, b: 1.0, a: 1.0, }))
  assert_eq(parse_declarations("FİLL:red;ẞ:Σ;𐐀:x"), [("fill", "red"), ("ß", "Σ"), ("𐐨", "x")])
}

///|
test "SVG Go Unicode 17 lowercase additions and boundaries" {
  for cp in [0xA7CE, 0xA7D2, 0xA7D4] {
    assert_eq(svg_go_lower(cp.unsafe_to_char().to_string()), (cp + 1).unsafe_to_char().to_string())
  }
  for cp = 0x16EA0; cp <= 0x16EB8; cp = cp + 1 {
    assert_eq(svg_go_lower(cp.unsafe_to_char().to_string()), (cp + 0x1B).unsafe_to_char().to_string())
  }
  for cp in [0x16E9F, 0x16EB9, 0x16EBB, 0xA7CD, 0xA7CF] {
    assert_eq(svg_go_lower(cp.unsafe_to_char().to_string()), cp.unsafe_to_char().to_string())
  }
  assert_eq(parse_declarations("--𖺠:wide"), [("--𖺻", "wide")])
}
