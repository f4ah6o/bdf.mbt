///|
// Adapted from shibukawa/bdf converter/pdf/lexer.go (MIT).
// Arrays and dictionaries are limited to the same nesting depth as upstream.
fn ContentLexer::next(self : ContentLexer, depth : Int32) -> ContentToken {
  while true {
    self.skip_space()
    if self.pos >= self.data.length() {
      return End
    }
    let c = self.data[self.pos]
    if c == b'/' {
      self.pos += 1
      return Operand(Name(self.read_name()))
    } else if c == b'(' {
      self.pos += 1
      return Operand(Literal(self.read_literal()))
    } else if c == b'<' {
      self.pos += 1
      if self.pos < self.data.length() && self.data[self.pos] == b'<' {
        self.pos += 1
        if depth >= 32 {
          continue
        }
        return Operand(Dictionary(self.read_dict(depth + 1)))
      }
      return Operand(Hex(self.read_hex()))
    } else if c == b'[' {
      self.pos += 1
      if depth >= 32 {
        continue
      }
      return Operand(ArrayValue(self.read_array(depth + 1)))
    } else if c == b']' || c == b'>' || c == b')' || c == b'{' || c == b'}' {
      self.pos += 1
      continue
    } else if (c >= b'0' && c <= b'9') || c == b'+' || c == b'-' || c == b'.' {
      return Operand(self.read_number())
    }
    let start = self.pos
    while self.pos < self.data.length() &&
          !content_white(self.data[self.pos]) &&
          !content_delimiter(self.data[self.pos]) {
      self.pos += 1
    }
    if self.pos == start {
      self.pos += 1
      continue
    }
    let word = self.data[start:self.pos].to_owned()
    return match word {
      b"true" => Operand(Boolean(true))
      b"false" => Operand(Boolean(false))
      b"null" => Operand(Null)
      _ => Operator(word)
    }
  }
  End
}

///|
fn ContentLexer::read_name(self : ContentLexer) -> Bytes {
  let out : Array[Byte] = []
  while self.pos < self.data.length() {
    let c = self.data[self.pos]
    if content_white(c) || content_delimiter(c) {
      break
    }
    if c == b'#' && self.pos + 2 < self.data.length() {
      let hi = content_hex_digit(self.data[self.pos + 1])
      let lo = content_hex_digit(self.data[self.pos + 2])
      if hi >= 0 && lo >= 0 {
        out.push((hi * 16 + lo).to_byte())
        self.pos += 3
        continue
      }
    }
    out.push(c)
    self.pos += 1
  }
  Bytes::from_array(out)
}

///|
let content_pow10 : FixedArray[Double] = [
  1.0, 1.0e1, 1.0e2, 1.0e3, 1.0e4, 1.0e5, 1.0e6, 1.0e7, 1.0e8, 1.0e9, 1.0e10,
  1.0e11, 1.0e12, 1.0e13, 1.0e14, 1.0e15, 1.0e16, 1.0e17, 1.0e18, 1.0e19,
  1.0e20, 1.0e21, 1.0e22,
]

///|
fn ContentLexer::read_number(self : ContentLexer) -> ContentValue {
  let start = self.pos
  let len = self.data.length()
  let mut pos = start + 1
  let mut has_dot_or_exp = self.data.unsafe_get(start) == b'.'
  while pos < len {
    let c = self.data.unsafe_get(pos)
    if c >= b'0' && c <= b'9' {
      pos += 1
    } else if c == b'.' || c == b'-' || c == b'+' || c == b'e' || c == b'E' {
      has_dot_or_exp = true
      pos += 1
    } else {
      break
    }
  }
  self.pos = pos
  // Fast path: parse ASCII integers and simple decimals without allocating Strings.
  if !has_dot_or_exp {
    let mut i = start
    let mut negative = false
    let first = self.data.unsafe_get(i)
    if first == b'-' {
      negative = true
      i += 1
    } else if first == b'+' {
      i += 1
    }
    if i < pos && pos - i <= 18 {
      let mut value = 0L
      let mut ok = true
      while i < pos {
        let d = self.data.unsafe_get(i)
        if d < b'0' || d > b'9' {
          ok = false
          break
        }
        value = value * 10L + (d.to_int() - 48).to_int64()
        i += 1
      }
      if ok {
        return Integer(if negative { -value } else { value })
      }
    }
  } else {
    let mut i = start
    let mut negative = false
    let first = self.data.unsafe_get(i)
    if first == b'-' {
      negative = true
      i += 1
    } else if first == b'+' {
      i += 1
    }
    let mut mantissa = 0L
    let mut sig_digits = 0
    let mut saw_digit = false
    let mut saw_dot = false
    let mut frac_digits = 0
    let mut simple = true
    while i < pos {
      let d = self.data.unsafe_get(i)
      if d >= b'0' && d <= b'9' {
        saw_digit = true
        let digit = (d.to_int() - 48).to_int64()
        if mantissa != 0L || digit != 0L {
          sig_digits += 1
          if sig_digits > 15 {
            simple = false
            break
          }
          mantissa = mantissa * 10L + digit
        }
        if saw_dot {
          frac_digits += 1
          if frac_digits > 22 {
            simple = false
            break
          }
        }
      } else if d == b'.' && !saw_dot {
        saw_dot = true
      } else {
        simple = false
        break
      }
      i += 1
    }
    if simple && saw_digit && saw_dot {
      let value = if mantissa == 0L {
        0.0
      } else {
        mantissa.to_double() / content_pow10.unsafe_get(frac_digits)
      }
      return Real(if negative { -value } else { value })
    }
  }
  let bytes = self.data[start:pos]
  if !has_dot_or_exp {
    let text = @utf8.decode_lossy(bytes)
    let integer : Int64? = Some(@string.parse_int64(text)) catch { _ => None }
    if integer is Some(value) {
      return Integer(value)
    }
  }
  let mut end = bytes.length()
  while end > 0 {
    let part = @utf8.decode_lossy(bytes[:end])
    let parsed : Double? = Some(@string.parse_double(part)) catch { _ => None }
    if parsed is Some(value) {
      return Real(value)
    }
    end -= 1
  }
  Real(0.0)
}

///|
fn ContentLexer::read_hex(self : ContentLexer) -> Bytes {
  let out : Array[Byte] = []
  while self.pos < self.data.length() && self.data[self.pos] != b'>' {
    let c = self.data[self.pos]
    self.pos += 1
    if !content_white(c) {
      out.push(c)
    }
  }
  if self.pos < self.data.length() {
    self.pos += 1
  }
  Bytes::from_array(out)
}

///|
fn ContentLexer::read_array(
  self : ContentLexer,
  depth : Int32,
) -> Array[ContentValue] {
  let out : Array[ContentValue] = []
  while true {
    self.skip_space()
    if self.pos >= self.data.length() {
      return out
    }
    if self.data[self.pos] == b']' {
      self.pos += 1
      return out
    }
    match self.next(depth) {
      End => return out
      Operand(value) => out.push(value)
      Operator(_) => ()
    }
  }
  out
}

///|
fn ContentLexer::read_dict(
  self : ContentLexer,
  depth : Int32,
) -> Array[(Bytes, ContentValue)] {
  let out : Array[(Bytes, ContentValue)] = []
  while true {
    self.skip_space()
    if self.pos >= self.data.length() {
      return out
    }
    if self.data[self.pos] == b'>' {
      self.pos += 1
      if self.pos < self.data.length() && self.data[self.pos] == b'>' {
        self.pos += 1
      }
      return out
    }
    match self.next(depth) {
      End => return out
      Operand(Name(key)) =>
        match self.next(depth) {
          Operand(value) => {
            let mut found = false
            for i in 0..<out.length() {
              if out[i].0 == key {
                out[i] = (key, value)
                found = true
                break
              }
            }
            if !found {
              out.push((key, value))
            }
          }
          _ => return out
        }
      _ => ()
    }
  }
  out
}
