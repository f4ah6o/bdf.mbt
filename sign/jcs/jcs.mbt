///|
/// Errors from parsing or serializing JSON for RFC 8785.
#derive(Debug, Eq)
pub(all) suberror CanonicalError {
  InputTooLarge
  OutputTooLarge
  DepthLimitExceeded
  InvalidUtf8
  InvalidJson(@json.ParseError)
  InvalidUnicode
  NonFiniteNumber
}

///|
const MaxBytes : Int32 = 8 * 1024 * 1024

///|
const MaxDepth : Int32 = 512

///|
/// Canonicalizes one UTF-8 JSON value. Duplicate decoded names, malformed
/// input (including a leading BOM), and out-of-range numbers raise errors.
/// Input and canonical output are limited to 8 MiB each, with at most 512
/// nested arrays or objects.
pub fn canonical(input : BytesView) -> Bytes raise CanonicalError {
  guard input.length() <= MaxBytes else { raise InputTooLarge }
  let source = @utf8.decode(input) catch { _ => raise InvalidUtf8 }
  let value = @json.parse(
    source,
    max_nesting_depth=MaxDepth,
    reject_duplicate_keys=true,
    preserve_number_repr=source.length() > LongNumberLength,
  ) catch {
    @json.DepthLimitExceeded => raise DepthLimitExceeded
    error => raise InvalidJson(error)
  }
  serialize(value, from_source=true)
}

///|
/// Serializes a programmatically constructed JSON value as canonical UTF-8.
/// Use the raw-input API to detect duplicates in incoming JSON. Numbers use
/// the binary64 value even when a decimal spelling is attached to the node.
/// Output is limited to 8 MiB and container nesting is limited to 512.
pub fn canonical_value(value : Json) -> Bytes raise CanonicalError {
  serialize(value, from_source=false)
}

///|
fn serialize(value : Json, from_source~ : Bool) -> Bytes raise CanonicalError {
  let out = { buffer: StringBuilder(), remaining: MaxBytes, from_source, }
  out.write_value(value, depth=0)
  @utf8.encode(out.buffer.to_string())
}

///|
priv struct Output {
  buffer : StringBuilder
  mut remaining : Int32
  from_source : Bool
}

///|
fn Output::write_ascii(
  self : Output,
  text : String,
) -> Unit raise CanonicalError {
  guard text.length() <= self.remaining else { raise OutputTooLarge }
  self.remaining -= text.length()
  self.buffer.write_string(text)
}

///|
fn Output::write_string(
  self : Output,
  text : String,
) -> Unit raise CanonicalError {
  // Check the exact UTF-8 output size before asking the JSON string encoder
  // to allocate. Inspect UTF-16 units so lone surrogates cannot be repaired.
  guard text.length() <= self.remaining - 2 else { raise OutputTooLarge }
  let units = text.code_units()
  let remaining = for i = 0, left = self.remaining - 2; i < units.length(); {
    let unit = units[i].to_int()
    let (scalar, width) = match unit {
      0xD800..<=0xDBFF => {
        guard units.get(i + 1) is Some(low) && low >= 0xDC00 && low <= 0xDFFF else {
          raise InvalidUnicode
        }
        (0x10000 + ((unit - 0xD800) << 10) + (low.to_int() - 0xDC00), 2)
      }
      0xDC00..<=0xDFFF => raise InvalidUnicode
      _ => (unit, 1)
    }
    // I-JSON excludes Unicode noncharacters.
    guard !(scalar is (0xFDD0..<=0xFDEF) || (scalar & 0xFFFF) >= 0xFFFE) else {
      raise InvalidUnicode
    }
    let bytes = match scalar {
      0x08 | 0x09 | 0x0A | 0x0C | 0x0D | 0x22 | 0x5C => 2
      0..<=0x1F => 6
      0x20..<=0x7F => 1
      0x80..<=0x7FF => 2
      0x800..<=0xFFFF => 3
      _ => 4
    }
    guard bytes <= left else { raise OutputTooLarge }
    continue i + width, left - bytes
  } nobreak {
    left
  }
  self.remaining = remaining
  self.buffer.write_string(Json::string(text).stringify())
}

///|
fn Output::write_value(
  self : Output,
  value : Json,
  depth~ : Int32,
) -> Unit raise CanonicalError {
  match value {
    Null => self.write_ascii("null")
    True => self.write_ascii("true")
    False => self.write_ascii("false")
    String(text) => self.write_string(text)
    Number(parsed, repr~) => {
      let number = match repr {
        Some(token) if self.from_source && token.length() > LongNumberLength =>
          parse_long_number(token)
        _ => parsed
      }
      guard number.is_finite() else { raise NonFiniteNumber }
      self.write_ascii(if number == 0.0 { "0" } else { number.to_string() })
    }
    Array(elements) => {
      guard depth < MaxDepth else { raise DepthLimitExceeded }
      self.write_ascii("[")
      for i, element in elements {
        if i > 0 {
          self.write_ascii(",")
        }
        self.write_value(element, depth=depth + 1)
      }
      self.write_ascii("]")
    }
    Object(members) => {
      guard depth < MaxDepth else { raise DepthLimitExceeded }
      // Each member needs at least four bytes (e.g. "":0).
      guard members.length() <= self.remaining / 4 else { raise OutputTooLarge }
      let keys = members.keys().collect()
      keys.sort_by(String::lexical_compare)
      self.write_ascii("{")
      for i, key in keys {
        if i > 0 {
          self.write_ascii(",")
        }
        self.write_string(key)
        self.write_ascii(":")
        self.write_value(members[key], depth=depth + 1)
      }
      self.write_ascii("}")
    }
  }
}
