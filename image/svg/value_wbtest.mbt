///|
fn svg_near(a : Double, b : Double) -> Bool {
  a - b < 0.000000001 && a - b > -0.000000001
}

///|
test "SVG number and length boundaries" {
  for
    (source, expected, rest, valid) in [
      ("12", 12.0, "", true),
      (" ,\t-1.5e2px", -150.0, "px", true),
      ("+.5.5", 0.5, ".5", true),
      ("3e", 3.0, "e", true),
      ("1em", 1.0, "em", true),
      ("", 0.0, "", false),
      ("abc", 0.0, "abc", false),
      (".", 0.0, ".", false),
      ("-", 0.0, "-", false),
      (", 😀", 0.0, "😀", false),
    ] {
    let (number, remains, ok) = parse_number(source)
    assert_eq(ok, valid)
    assert_eq(number, expected)
    assert_eq(remains, rest)
  }
  assert_eq(parse_numbers("10-5.5.5 1e1,x 7"), [10.0, -5.5, 0.5, 10.0])
  for
    (source, expected) in [
      ("10", 10.0),
      ("72pt", 96.0),
      ("1in", 96.0),
      ("2.54cm", 96.0),
      ("25.4mm", 96.0),
      ("6pc", 96.0),
      ("101.6q", 96.0),
      (" 3 PX ", 3.0),
      ("50%", 100.0),
      ("2em", 24.0),
      ("2ex", 12.0),
    ] {
    assert_true(
      svg_near(parse_length(source, ref=200.0, em=12.0).unwrap(), expected),
    )
  }
  for source in ["", "auto", "10furlongs", "px", "1 2"] {
    assert_true(parse_length(source, ref=200.0, em=12.0) is None)
  }
}

///|
test "SVG transforms compose in source order and stop on invalid input" {
  for
    (source, x, y, expected_x, expected_y) in [
      ("", 1.0, 2.0, 1.0, 2.0),
      ("translate(10)", 1.0, 2.0, 11.0, 2.0),
      ("scale(2 3)", 1.0, 2.0, 2.0, 6.0),
      ("rotate(90)", 1.0, 0.0, 0.0, 1.0),
      ("rotate(90,10,10)", 10.0, 0.0, 20.0, 10.0),
      ("skewX(45)", 0.0, 1.0, 1.0, 1.0),
      ("skewY(45)", 1.0, 0.0, 1.0, 1.0),
      ("matrix(1 2 3 4 5 6)", 1.0, 1.0, 9.0, 12.0),
      ("translate(10,0) scale(2)", 1.0, 1.0, 12.0, 2.0),
      ("scale(2),translate(10,0)", 1.0, 1.0, 22.0, 2.0),
      ("translate(5) bogus(1) scale(9)", 1.0, 1.0, 6.0, 1.0),
      ("matrix(1 2 3)", 1.0, 2.0, 1.0, 2.0),
    ] {
    let m = parse_transform(source)
    assert_true(svg_near(m.a * x + m.c * y + m.e, expected_x))
    assert_true(svg_near(m.b * x + m.d * y + m.f, expected_y))
  }
}

///|
test "SVG CSS color and declaration subsets" {
  let current : Color = { r: 0.25, g: 0.5, b: 0.75, a: 1.0, }
  for
    (source, r, g, b, a) in [
      ("#f00", 1.0, 0.0, 0.0, 1.0),
      ("#F00a", 1.0, 0.0, 0.0, 170.0 / 255.0),
      ("#0080ff80", 0.0, 128.0 / 255.0, 1.0, 128.0 / 255.0),
      ("rgb(100% 0% 50% / 25%)", 1.0, 0.0, 0.5, 0.25),
      ("rgb(300, -5, 0)", 1.0, 0.0, 0.0, 1.0),
      ("hsl(120,100%,50%)", 0.0, 1.0, 0.0, 1.0),
      ("hsla(240deg 100% 50% / .5)", 0.0, 0.0, 1.0, 0.5),
      ("rebeccapurple", 102.0 / 255.0, 51.0 / 255.0, 153.0 / 255.0, 1.0),
      ("transparent", 0.0, 0.0, 0.0, 0.0),
      ("currentColor", 0.25, 0.5, 0.75, 1.0),
    ] {
    let got = parse_color(source, current~).unwrap()
    assert_true(
      svg_near(got.r, r) &&
      svg_near(got.g, g) &&
      svg_near(got.b, b) &&
      svg_near(got.a, a),
    )
  }
  for
    source in [
      "", "none", "url(#g)", "#ff", "#ggg", "#0_0", "#0x0", "#12345", "rgb(1,2)",
      "rgb(", "notacolour",
    ] {
    assert_true(parse_color(source, current~) is None)
  }
  assert_eq(
    parse_declarations(" FILL : red !important;stroke:blue;bad; A: b:c"),
    [("fill", "red"), ("stroke", "blue"), ("a", "b:c")],
  )
}

///|
test "SVG numeric range and invalid hex regressions" {
  let (large, remaining, ok) = parse_number("1e999x")
  assert_true(large.is_pos_inf())
  assert_eq(remaining, "x")
  assert_false(ok)
  let (negative, _, negative_ok) = parse_number("-1e999")
  assert_true(negative.is_neg_inf())
  assert_false(negative_ok)
  assert_true(parse_length("1e308%", ref=100.0, em=2.0).unwrap().is_pos_inf())
  assert_true(parse_length("1e308ex", ref=100.0, em=2.0).unwrap().is_pos_inf())
  let current : Color = { r: 0.0, g: 0.0, b: 0.0, a: 1.0, }
  assert_eq(parse_color("rgb(+nan,0,0)", current~).unwrap().r, 0.0)
  assert_eq(parse_color("rgb(-nan,0,0)", current~).unwrap().r, 0.0)
  let rgb = parse_color("rgb(1e999,0,0)", current~).unwrap()
  assert_eq(rgb.r, 1.0)
  let hsl = parse_color("hsl(1e20,100%,50%)", current~).unwrap()
  assert_true(
    svg_near(hsl.r, 2.0 / 3.0) && svg_near(hsl.g, 0.0) && svg_near(hsl.b, 1.0),
  )
  assert_true(parse_color("#0_0", current~) is None)
  assert_true(parse_color("#0x0", current~) is None)
}

///|
test "SVG number and transform lists handle long input" {
  let numbers = StringBuilder()
  let transforms = StringBuilder()
  for _ in 0..<4000 {
    numbers.write_string("1,")
    transforms.write_string("translate(1)")
  }
  assert_eq(parse_numbers(numbers.to_string()).length(), 4000)
  assert_eq(parse_transform(transforms.to_string()).e, 4000.0)
}
