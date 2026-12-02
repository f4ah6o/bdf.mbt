// Value decoding follows shibukawa/bdf a5e4d7a6 encoding/htmlro/value.go.
// See encoding/htmlro/LICENSE (Go Authors BSD) and licenses/Shibukawa-bdf.txt.

///|
/// Decoding context for a standalone HTML value, not a tokenizer state.
/// Comment and Doctype follow the pinned upstream Reader, which decodes
/// character references in them. Literal performs no normalization.
pub(all) enum Context {
  Literal
  Text
  Attribute
  RawText
  Rcdata
  Comment
  Doctype
}

///|
/// An immutable byte value. Unlike upstream's borrowed reader buffer, it
/// remains valid independently of any reader. No tokenization is performed.
pub struct Value {
  source : Bytes
  references : Bool
  attribute : Bool
  replace_nul : Bool
  normalize_lines : Bool
}

///|
/// Construct a value with context-specific, single-pass decoding rules.
pub fn Value::new(source : Bytes, context : Context) -> Value {
  {
    source,
    references: match context {
      Literal | RawText => false
      _ => true
    },
    attribute: match context {
      Attribute => true
      _ => false
    },
    replace_nul: match context {
      Attribute | RawText | Rcdata | Comment => true
      _ => false
    },
    normalize_lines: match context {
      Literal => false
      _ => true
    },
  }
}

///|
/// Original bytes, including original line endings, NULs and malformed UTF-8.
pub fn Value::raw(self : Value) -> Bytes {
  self.source
}

///|
/// Conservative trigger detection, not an output-difference test. Unknown
/// references such as &bogus; also return true when references are enabled.
pub fn Value::needs_decoding(self : Value) -> Bool {
  for byte in self.source {
    if (self.normalize_lines && byte == b'\r') ||
      (self.references && byte == b'&') ||
      (self.replace_nul && byte == b'\x00') {
      return true
    }
  }
  false
}

///|
/// Append decoded bytes without reprocessing generated output. Malformed
/// UTF-8 not part of a character reference is preserved byte for byte.
pub fn Value::append_to(self : Value, destination : Array[Byte]) -> Unit {
  let source = self.source
  let mut i = 0
  while i < source.length() {
    let byte = source[i]
    if self.normalize_lines && byte == b'\r' {
      destination.push(b'\n')
      i += 1
      if i < source.length() && source[i] == b'\n' {
        i += 1
      }
    } else if self.replace_nul && byte == b'\x00' {
      for b in b"\xef\xbf\xbd" {
        destination.push(b)
      }
      i += 1
    } else if self.references && byte == b'&' {
      if html_numeric_reference(source, i) is Some((value, length)) {
        for b in @utf8.encode(value.to_string()) {
          destination.push(b)
        }
        i += length
      } else if html_named_reference(source, i, self.attribute)
        is Some((value, length)) {
        for b in @utf8.encode(value) {
          destination.push(b)
        }
        i += length
      } else {
        destination.push(byte)
        i += 1
      }
    } else {
      destination.push(byte)
      i += 1
    }
  }
}

///|
/// Decode to bytes. This is the lossless API for malformed UTF-8 input.
pub fn Value::decode(self : Value) -> Bytes {
  if !self.needs_decoding() {
    return self.source
  }
  let destination : Array[Byte] = []
  self.append_to(destination)
  Bytes::from_array(destination)
}

///|
/// Decode as UTF-8, replacing malformed sequences. Use decode for lossless
/// bytes; unlike Go strings, MoonBit strings cannot retain malformed UTF-8.
pub fn Value::to_string(self : Value) -> String {
  @utf8.decode_lossy(self.decode(), ignore_bom=false)
}

///|
/// Compare decoded bytes with the UTF-8 representation of a string. Invalid
/// UTF-8 does not compare equal to the replacement character.
pub fn Value::equal(self : Value, expected : String) -> Bool {
  self.decode() == @utf8.encode(expected)
}

///|
/// Decode references only; literal CR/LF and NUL are unchanged. Attribute
/// mode suppresses ambiguous semicolonless names followed by ASCII names/=.
pub fn unescape_string(text : String, attribute~ : Bool = false) -> String {
  if !text.contains("&") {
    return text
  }
  let value : Value = {
    source: @utf8.encode(text),
    references: true,
    attribute,
    replace_nul: false,
    normalize_lines: false,
  }
  value.to_string()
}
