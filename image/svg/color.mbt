// CSS color parsing adapted from shibukawa/bdf image/svg/color.go at
// a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22 (MIT).
// See licenses/Shibukawa-bdf.txt.

///|
/// Straight (not premultiplied) red, green, blue and alpha components.
#derive(Eq, Debug)
pub(all) struct Color {
  r : Double
  g : Double
  b : Double
  a : Double
}

///|
fn svg_clamp(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn svg_color_number(value : String, scale : Double) -> Double {
  let percent = value.has_suffix("%")
  let text = if percent {
    value[:value.length() - 1].to_owned()
  } else if value.has_suffix("deg") {
    value[:value.length() - 3].to_owned()
  } else {
    value
  }
  // Go's ParseFloat rejects signed NaN, even though MoonBit accepts it.
  if text == "+nan" || text == "-nan" {
    return 0.0
  }
  let number = @string.parse_double(text) catch {
    Failure(message) if message == "value out of range" =>
      if text.has_prefix("-") {
        @double.neg_infinity
      } else {
        @double.infinity
      }
    _ => 0.0
  }
  number / (if percent { 100.0 } else { scale })
}

///|
fn svg_hue(p : Double, q : Double, input : Double) -> Double {
  let mut t = input
  if t < 0.0 {
    t += 1.0
  }
  if t > 1.0 {
    t -= 1.0
  }
  if t < 1.0 / 6.0 {
    p + (q - p) * 6.0 * t
  } else if t < 0.5 {
    q
  } else if t < 2.0 / 3.0 {
    p + (q - p) * (2.0 / 3.0 - t) * 6.0
  } else {
    p
  }
}

///|
/// Parse a named, hex, rgb/rgba, hsl/hsla, transparent or currentColor value.
/// Unknown paint values return None. This is a reader, not a renderer.
pub fn parse_color(input : String, current~ : Color) -> Color? {
  let value = svg_go_lower(svg_trim_space(input))
  if value == "currentcolor" {
    return Some(current)
  }
  if value == "transparent" {
    return Some({ r: 0.0, g: 0.0, b: 0.0, a: 0.0, })
  }
  if value.has_prefix("#") {
    let h = value[1:].to_owned()
    if h.length() != 3 && h.length() != 4 && h.length() != 6 && h.length() != 8 {
      return None
    }
    for ch in h {
      if !(ch >= '0' && ch <= '9') && !(ch >= 'a' && ch <= 'f') {
        return None
      }
    }
    let n = @string.parse_uint(h[:], radix=16) catch { _ => return None }
    let mut v = n
    let bytes : Array[Double] = []
    let count = h.length()
    if count <= 4 {
      for _ in 0..<count {
        bytes.push((v & 15U).to_double() / 15.0)
        v = v >> 4
      }
    } else {
      for _ in 0..<(count / 2) {
        bytes.push((v & 255U).to_double() / 255.0)
        v = v >> 8
      }
    }
    if count == 3 || count == 6 {
      return Some({ r: bytes[2], g: bytes[1], b: bytes[0], a: 1.0, })
    }
    return Some({ r: bytes[3], g: bytes[2], b: bytes[1], a: bytes[0], })
  }
  if value.has_prefix("rgb") || value.has_prefix("hsl") {
    let open = match value.find("(") {
      Some(v) => v
      None => return None
    }
    let chars = value[open + 1:].to_owned().to_array()
    let mut close = chars.length() - 1
    while close >= 0 && chars[close] != ')' {
      close -= 1
    }
    if close < 0 {
      return None
    }
    let parts : Array[String] = []
    let buf = StringBuilder()
    for c in chars[:close] {
      if c == ',' || c == ' ' || c == '/' {
        if buf.to_string() != "" {
          parts.push(buf.to_string())
          buf.reset()
        }
      } else {
        buf.write_char(c)
      }
    }
    if buf.to_string() != "" {
      parts.push(buf.to_string())
    }
    if parts.length() < 3 {
      return None
    }
    let alpha = if parts.length() >= 4 {
      svg_clamp(svg_color_number(parts[3], 1.0))
    } else {
      1.0
    }
    if value.has_prefix("rgb") {
      return Some({
        r: svg_clamp(svg_color_number(parts[0], 255.0)),
        g: svg_clamp(svg_color_number(parts[1], 255.0)),
        b: svg_clamp(svg_color_number(parts[2], 255.0)),
        a: alpha,
      })
    }
    let degrees = svg_color_number(parts[0], 1.0)
    let mut h = degrees % 360.0 / 360.0
    if h < 0.0 {
      h += 1.0
    }
    let sat = svg_clamp(svg_color_number(parts[1], 100.0))
    let light = svg_clamp(svg_color_number(parts[2], 100.0))
    if sat == 0.0 {
      return Some({ r: light, g: light, b: light, a: alpha, })
    }
    let q = if light < 0.5 {
      light * (1.0 + sat)
    } else {
      light + sat - light * sat
    }
    let p = 2.0 * light - q
    return Some({
      r: svg_hue(p, q, h + 1.0 / 3.0),
      g: svg_hue(p, q, h),
      b: svg_hue(p, q, h - 1.0 / 3.0),
      a: alpha,
    })
  }
  match svg_named_color(value) {
    Some(v) =>
      Some({
        r: ((v >> 16) & 255U).to_double() / 255.0,
        g: ((v >> 8) & 255U).to_double() / 255.0,
        b: (v & 255U).to_double() / 255.0,
        a: 1.0,
      })
    None => None
  }
}
