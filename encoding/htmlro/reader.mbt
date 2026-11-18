// Bytes-input port of shibukawa/bdf a5e4d7a6 encoding/htmlro/reader.go.
// See LICENSE (Go Authors BSD) and licenses/Shibukawa-bdf.txt.

///|
#derive(Eq, Debug)
pub enum Kind {
  NoToken
  StartTag
  EndTag
  SelfClosingTag
  Text
  Comment
  Doctype
  Eof
}

///|
#derive(Eq, Debug)
pub enum ReaderError {
  EndOfInput
  TokenTooLarge
}

///|
struct AttrSpan {
  start : Int32
  end : Int32
  value_start : Int32
  value_end : Int32
}

///|
pub struct Reader {
  mut source : Bytes
  max_token_bytes : Int32
  fragment : String
  mut pos : Int32
  mut start : Int32
  mut data_start : Int32
  mut data_end : Int32
  mut error : ReaderError?
  mut current : Kind
  attrs : Array[AttrSpan]
  mut attr_index : Int32
  mut raw_tag : String
  mut text_is_raw : Bool
  mut convert_nul : Bool
  mut cdata : Bool
}

///|
fn ascii_lower(b : Byte) -> Byte {
  if b >= b'A' && b <= b'Z' {
    (b.to_int() + 32).to_byte()
  } else {
    b
  }
}

///|
fn ascii_letter(b : Byte) -> Bool {
  let b = ascii_lower(b)
  b >= b'a' && b <= b'z'
}

///|
fn html_space(b : Byte) -> Bool {
  b == b' ' || b == b'\n' || b == b'\r' || b == b'\t' || b == b'\x0c'
}

///|
fn raw_kind(s : String) -> String {
  match s {
    "iframe"
    | "noembed"
    | "noframes"
    | "noscript"
    | "plaintext"
    | "script"
    | "style"
    | "textarea"
    | "title"
    | "xmp" => s
    _ => ""
  }
}

///|
fn bytes_part(source : Bytes, start : Int32, end : Int32) -> Bytes {
  Bytes::from_array(Array::makei(end - start, i => source[start + i]))
}

///|
fn fold_name(source : Bytes) -> Bytes {
  let out : Array[Byte] = []
  for b in source {
    if b == b'\x00' {
      for x in b"\xef\xbf\xbd" {
        out.push(x)
      }
    } else {
      out.push(ascii_lower(b))
    }
  }
  Bytes::from_array(out)
}

///|
fn equal_fold(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if ascii_lower(a[i]) != ascii_lower(b[i]) {
      return false
    }
  }
  true
}

///|
/// Immutable input; no stream, buffer-alias lifetime, or tree parser options.
pub fn Reader::new(
  source : Bytes,
  max_token_bytes~ : Int32 = 0,
  fragment~ : String = "",
) -> Reader {
  let folded = @utf8.decode_lossy(fold_name(@utf8.encode(fragment)), ignore_bom=false)
  let raw = if @utf8.encode(fragment).length() > 16 {
    ""
  } else {
    raw_kind(folded)
  }
  let fragment = match raw {
    "" | "title" | "textarea" => raw
    _ => "plaintext"
  }
  {
    source,
    max_token_bytes,
    fragment,
    pos: 0,
    start: 0,
    data_start: 0,
    data_end: 0,
    error: None,
    current: NoToken,
    attrs: [],
    attr_index: 0,
    raw_tag: fragment,
    text_is_raw: false,
    convert_nul: false,
    cdata: false,
  }
}

///|
pub fn Reader::reset(self : Reader, source : Bytes) -> Unit {
  self.source = source
  self.pos = 0
  self.start = 0
  self.data_start = 0
  self.data_end = 0
  self.error = None
  self.current = NoToken
  self.attrs.clear()
  self.attr_index = 0
  self.raw_tag = self.fragment
  self.text_is_raw = false
  self.convert_nul = false
  self.cdata = false
}

///|
pub fn Reader::allow_cdata(self : Reader, allow : Bool) -> Unit {
  self.cdata = allow
}

///|
pub fn Reader::next_is_not_raw_text(self : Reader) -> Unit {
  self.raw_tag = ""
}

///|
pub fn Reader::kind(self : Reader) -> Kind {
  self.current
}

///|
pub fn Reader::offset(self : Reader) -> Int32 {
  self.start
}

///|
pub fn Reader::raw(self : Reader) -> Bytes {
  bytes_part(self.source, self.start, self.pos)
}

///|
pub fn Reader::name(self : Reader) -> Bytes {
  match self.current {
    StartTag | EndTag | SelfClosingTag =>
      fold_name(bytes_part(self.source, self.data_start, self.data_end))
    _ => b""
  }
}

///|
pub fn Reader::name_is(self : Reader, name : String) -> Bool {
  // Upstream compares a raw name with a caller-supplied lower-case name.
  match self.current {
    StartTag | EndTag | SelfClosingTag =>
      raw_name_is(
        bytes_part(self.source, self.data_start, self.data_end),
        @utf8.encode(name),
      )
    _ => false
  }
}

///|
fn raw_name_is(a : Bytes, lower : Bytes) -> Bool {
  if a.length() != lower.length() {
    return false
  }
  for i in 0..<a.length() {
    if ascii_lower(a[i]) != lower[i] {
      return false
    }
  }
  true
}

///|
pub fn Reader::next_attr(self : Reader) -> (Bytes, Value)? {
  match self.current {
    StartTag | SelfClosingTag => ()
    _ => return None
  }
  if self.attr_index >= self.attrs.length() {
    return None
  }
  let a = self.attrs[self.attr_index]
  self.attr_index += 1
  Some(
    (
      fold_name(bytes_part(self.source, a.start, a.end)),
      Value::new(bytes_part(self.source, a.value_start, a.value_end), Attribute),
    ),
  )
}

///|
pub fn Reader::attr(self : Reader, name : String) -> Value? {
  match self.current {
    StartTag | SelfClosingTag => ()
    _ => return None
  }
  for a in self.attrs {
    if raw_name_is(bytes_part(self.source, a.start, a.end), @utf8.encode(name)) {
      return Some(
        Value::new(
          bytes_part(self.source, a.value_start, a.value_end),
          Attribute,
        ),
      )
    }
  }
  None
}

///|
pub fn Reader::text(self : Reader) -> Value {
  match self.current {
    Text | Comment | Doctype =>
      {
        source: bytes_part(self.source, self.data_start, self.data_end),
        normalize_lines: true,
        references: !self.text_is_raw,
        attribute: false,
        replace_nul: self.convert_nul || self.current == Comment,
      }
    _ => Value::new(b"", Literal)
  }
}

///|
/// Matches the pinned implementation: EOF repeats, and a size error is sticky.
pub fn Reader::next(self : Reader) -> Result[Kind, ReaderError] {
  let k = self.scan_next()
  if k != NoToken {
    self.current = k
    return Ok(k)
  }
  match self.error {
    Some(EndOfInput) => {
      self.current = Eof
      Ok(Eof)
    }
    Some(e) => {
      self.current = NoToken
      Err(e)
    }
    None => {
      self.current = NoToken
      Ok(NoToken)
    }
  }
}

///|
fn Reader::read_byte(self : Reader) -> Byte {
  if self.pos >= self.source.length() {
    self.error = Some(EndOfInput)
    return b'\x00'
  }
  let b = self.source[self.pos]
  self.pos += 1
  if self.max_token_bytes > 0 && self.pos - self.start >= self.max_token_bytes {
    self.error = Some(TokenTooLarge)
    return b'\x00'
  }
  b
}
