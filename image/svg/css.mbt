// Declaration parsing adapted from shibukawa/bdf image/svg/css.go at
// a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22 (MIT).
// See licenses/Shibukawa-bdf.txt.

///|
/// Parse simple CSS declaration pairs in source order. This matches the
/// upstream subset: it splits on semicolons and the first colon, strips a
/// trailing !important, and does not parse quoted semicolons or CSS escapes.
pub fn parse_declarations(input : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for raw in input.split(";") {
    let part = raw.to_owned()
    match part.find(":") {
      Some(pos) => {
        let name = svg_go_lower(svg_trim_space(part[:pos].to_owned()))
        let trimmed = svg_trim_space(part[pos + 1:].to_owned())
        let value = if trimmed.has_suffix("!important") {
          svg_trim_space(trimmed[:trimmed.length() - 10].to_owned())
        } else {
          trimmed
        }
        out.push((name, value))
      }
      None => ()
    }
  }
  out
}
