///|
fn main {
  let out : Map[String, Json] = Map([])
  // Exhaustively compare simple lowercase, not just selected repros.
  // ':' and ';' are parser separators and are ASCII lowercase identities.
  for cp = 0; cp <= 0x10FFFF; cp = cp + 1 {
    if (cp >= 0xD800 && cp <= 0xDFFF) || cp == 58 || cp == 59 {
      continue
    }
    let key = "x" + cp.unsafe_to_char().to_string() + "x"
    let lower = @svg.parse_declarations(key + ":v")[0].0
    if lower != key {
      out["lower:" + cp.to_string()] = Json::string(lower)
    }
  }
  for
    input in [
      "12", " ,\t-1.5e2px", "+.5.5", "3e", "1em", "", "abc", ".", "-", ", 😀",
      "1e999px", "-0", "1e-999tail",
    ] {
    let (v, rest, ok) = @svg.parse_number(input)
    let value = if v.is_inf() || v.is_nan() {
      Json::null()
    } else {
      Json::number(v)
    }
    out["number:" + input] = Json::array([
      value,
      Json::string(rest),
      Json::boolean(ok),
    ])
  }
  for
    input in [
      "10px\u{00A0}", "10", "10İN", "72pt", "1in", "2.54cm", "25.4mm", "6pc", "101.6q", " 3 PX ",
      "50%", "2em", "2ex", "auto", "10furlongs", "1 2",
    ] {
    out["length:" + input] = match
      @svg.parse_length(input, ref=200.0, em=12.0) {
      Some(v) => Json::number(v)
      None => Json::null()
    }
  }
  for
    input in [
      "translate\u{00A0}(10)", "", "translate(10)", "scale(2 3)", "rotate(90)", "rotate(90,10,10)",
      "skewX(45)", "skewY(45)", "matrix(1 2 3 4 5 6)", "translate(10,0) scale(2)",
      "scale(2),translate(10,0)", "translate(5) bogus(1) scale(9)", "matrix(1 2 3)",
      "translate() scale()", "scale(2😀)",
    ] {
    let m = @svg.parse_transform(input)
    out["transform:" + input] = Json::array([
      Json::number(m.a),
      Json::number(m.b),
      Json::number(m.c),
      Json::number(m.d),
      Json::number(m.e),
      Json::number(m.f),
    ])
  }
  let current : @svg.Color = { r: 0.25, g: 0.5, b: 0.75, a: 1.0, }
  for
    input in [
      "\u{000C}red", "\u{0085}red\u{3000}", "\u{1680}red\u{2007}", "\u{2028}red\u{202F}",
      "whİte", "#f00", "#F00a", "#0080ff", "#0080ff80", "rgb(0,128,255)", "rgba(0,0,0,.5)",
      "rgb(100% 0% 50% / 25%)", "rgb(300,-5,0)", "rgb(1e999,0,0)", "rgb(+nan,0,0)",
      "rgb(-nan,0,0)", "hsl(1e20,100%,50%)", "hsl(120,100%,50%)", "hsla(240deg 100% 50% / .5)",
      "hsl(-120,100%,50%)", "hsl(0,0%,40%)", "rebeccapurple", " ReD ", "transparent",
      "currentColor", "", "none", "url(#g)", "#ff", "#ggg", "#0_0", "#0x0", "#12345",
      "rgb(1,2)", "rgb(", "notacolour",
    ] {
    out["color:" + input] = match @svg.parse_color(input, current~) {
      Some(c) =>
        Json::array([
          Json::number(c.r),
          Json::number(c.g),
          Json::number(c.b),
          Json::number(c.a),
        ])
      None => Json::null()
    }
  }
  for
    input in [
      "\u{000C}fill:red !important\u{000C}", " FILL : red !important;stroke:blue;bad; A: b:c",
      "FİLL:red;ẞ:Σ;𐐀:x", "a:; :x; a:2 !important", "color:red!important ; x:1:2",
    ] {
    let pairs : Array[Json] = []
    for (k, v) in @svg.parse_declarations(input) {
      pairs.push(Json::array([Json::string(k), Json::string(v)]))
    }
    out["css:" + input] = Json::array(pairs)
  }
  println(Json::object(out).stringify())
}
