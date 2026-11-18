///|
// Go strings.ToLower uses one-codepoint Unicode lowercase, not full case folding.
fn svg_go_lower(input : String) -> String {
  let out = StringBuilder::new()
  for c in input.iter() {
    // UCD 0.5.2 is Unicode 16.0.0. These are all 28 lowercase changes
    // in Go's Unicode 17.0.0, verified over every Unicode scalar value.
    let cp = c.to_int()
    let lower = if cp == 0xA7CE || cp == 0xA7D2 || cp == 0xA7D4 {
      (cp + 1).unsafe_to_char()
    } else if cp >= 0x16EA0 && cp <= 0x16EB8 {
      (cp + 0x1B).unsafe_to_char()
    } else {
      @ucd.to_simple_lowercase(c)
    }
    out.write_char(lower)
  }
  out.to_string()
}

// SVG value parsing adapted from shibukawa/bdf image/svg/value.go at
// a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22 (MIT).
// See licenses/Shibukawa-bdf.txt.

///|
// Go unicode.IsSpace / strings.TrimSpace, deliberately not number separators.
fn svg_go_space(code : Int32) -> Bool {
  (code >= 0x09 && code <= 0x0D) ||
  code == 0x20 ||
  code == 0x85 ||
  code == 0xA0 ||
  code == 0x1680 ||
  (code >= 0x2000 && code <= 0x200A) ||
  code == 0x2028 ||
  code == 0x2029 ||
  code == 0x202F ||
  code == 0x205F ||
  code == 0x3000
}

///|
fn svg_trim_space(input : String) -> String {
  let mut start = 0
  let mut end = input.length()
  while start < end && svg_go_space(input[start].to_int()) {
    start += 1
  }
  while end > start && svg_go_space(input[end - 1].to_int()) {
    end -= 1
  }
  input[start:end].to_owned()
}

///|
fn svg_number_space(c : UInt16) -> Bool {
  c == ' ' || c == ',' || c == '\t' || c == '\n' || c == '\r'
}

///|
fn svg_digit(c : UInt16) -> Bool {
  c >= '0' && c <= '9'
}

///|
/// Parse one SVG number after ASCII whitespace and commas, returning its
/// value, unconsumed input and success. Invalid and overflowing numbers fail.
fn svg_number_at(input : String, offset : Int32) -> (Double, Int32, Bool) {
  let mut start = offset
  while start < input.length() && svg_number_space(input[start]) {
    start += 1
  }
  let mut end = start
  if end < input.length() && (input[end] == '+' || input[end] == '-') {
    end += 1
  }
  let mut digits = false
  let mut dot = false
  while end < input.length() {
    let c = input[end]
    if svg_digit(c) {
      digits = true
    } else if c == '.' && !dot {
      dot = true
    } else {
      break
    }
    end += 1
  }
  if !digits {
    return (0.0, start, false)
  }
  if end < input.length() && (input[end] == 'e' || input[end] == 'E') {
    let mut k = end + 1
    if k < input.length() && (input[k] == '+' || input[k] == '-') {
      k += 1
    }
    if k < input.length() && svg_digit(input[k]) {
      while k < input.length() && svg_digit(input[k]) {
        k += 1
      }
      end = k
    }
  }
  let value = @string.parse_double(input[start:end]) catch {
    _ =>
      return (
        if input[start] == '-' {
          @double.neg_infinity
        } else {
          @double.infinity
        },
        end,
        false,
      )
  }
  (value, end, !value.is_inf())
}

///|
/// Parse one SVG number after ASCII whitespace and commas, returning its
/// value, unconsumed input and success. Invalid and overflowing numbers fail.
pub fn parse_number(input : String) -> (Double, String, Bool) {
  let (value, end, ok) = svg_number_at(input, 0)
  (value, input[end:].to_owned(), ok)
}

///|
/// Parse numbers until the first non-number.
pub fn parse_numbers(input : String) -> Array[Double] {
  let out : Array[Double] = []
  let mut pos = 0
  while true {
    let (value, next, ok) = svg_number_at(input, pos)
    if !ok {
      break
    }
    out.push(value)
    pos = next
  }
  out
}

///|
/// Resolve CSS-pixel SVG lengths; percentages use ref and em/ex use em.
pub fn parse_length(input : String, ref~ : Double, em~ : Double) -> Double? {
  let (value, rest, ok) = parse_number(input)
  if !ok {
    return None
  }
  let unit = svg_go_lower(svg_trim_space(rest))
  let factor = match unit {
    "" | "px" => 1.0
    "pt" => 96.0 / 72.0
    "pc" => 16.0
    "in" => 96.0
    "cm" => 96.0 / 2.54
    "mm" => 96.0 / 25.4
    "q" => 96.0 / 101.6
    "%" => return Some(value * ref / 100.0)
    "em" => return Some(value * em)
    "ex" => return Some(value * em / 2.0)
    _ => return None
  }
  Some(value * factor)
}

///|
/// Canvas-style affine matrix: x' = a*x + c*y + e, y' = b*x + d*y + f.
#derive(Eq, Debug)
pub(all) struct Matrix {
  a : Double
  b : Double
  c : Double
  d : Double
  e : Double
  f : Double
}

///|
/// Return the identity transform.
pub fn identity() -> Matrix {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: 0.0, f: 0.0, }
}

///|
/// Compose two transforms, with other applied first.
pub fn Matrix::mul(self : Matrix, other : Matrix) -> Matrix {
  {
    a: self.a * other.a + self.c * other.b,
    b: self.b * other.a + self.d * other.b,
    c: self.a * other.c + self.c * other.d,
    d: self.b * other.c + self.d * other.d,
    e: self.a * other.e + self.c * other.f + self.e,
    f: self.b * other.e + self.d * other.f + self.f,
  }
}

///|
fn svg_arg(args : Array[Double], i : Int32, default : Double) -> Double {
  if i < args.length() {
    args[i]
  } else {
    default
  }
}

///|
/// Read an SVG transform list, stopping at the first unknown or invalid item.
pub fn parse_transform(input : String) -> Matrix {
  let mut current = identity()
  let mut pos = 0
  while true {
    while pos < input.length() && svg_number_space(input[pos]) {
      pos += 1
    }
    let start = pos
    while pos < input.length() && input[pos] != '(' {
      pos += 1
    }
    if pos == input.length() {
      break
    }
    let name = svg_trim_space(input[start:pos].to_owned())
    pos += 1
    let args_start = pos
    while pos < input.length() && input[pos] != ')' {
      pos += 1
    }
    if pos == input.length() {
      break
    }
    let args = parse_numbers(input[args_start:pos].to_owned())
    pos += 1
    let transform = match name {
      "matrix" => {
        if args.length() != 6 {
          break
        }
        {
          a: args[0],
          b: args[1],
          c: args[2],
          d: args[3],
          e: args[4],
          f: args[5],
        }
      }
      "translate" =>
        { ..identity(), e: svg_arg(args, 0, 0.0), f: svg_arg(args, 1, 0.0), }
      "scale" => {
        let sx = svg_arg(args, 0, 1.0)
        { ..identity(), a: sx, d: svg_arg(args, 1, sx), }
      }
      "rotate" => {
        let angle = svg_arg(args, 0, 0.0) * 3.141592653589793 / 180.0
        let sn = @math.sin(angle)
        let cs = @math.cos(angle)
        let cx = svg_arg(args, 1, 0.0)
        let cy = svg_arg(args, 2, 0.0)
        let before = { ..identity(), e: cx, f: cy, }
        let rotation = { a: cs, b: sn, c: -sn, d: cs, e: 0.0, f: 0.0, }
        let after = { ..identity(), e: -cx, f: -cy, }
        before.mul(rotation).mul(after)
      }
      "skewX" =>
        {
          ..identity(),
          c: @math.tan(svg_arg(args, 0, 0.0) * 3.141592653589793 / 180.0),
        }
      "skewY" =>
        {
          ..identity(),
          b: @math.tan(svg_arg(args, 0, 0.0) * 3.141592653589793 / 180.0),
        }
      _ => break
    }
    current = current.mul(transform)
  }
  current
}
