///|
/// A BDF BARCODE mark. The box includes the symbol's quiet zone.
pub(all) struct Mark {
  kind : String
  text : String
  level : String
  quiet : Int32
  no_text : Bool
  box : (Float, Float, Float, Float)
}

///|
fn mark_string(
  fields : Map[String, Json],
  key : String,
) -> String raise BarcodeError {
  match fields.get(key) {
    Some(Json::String(value)) => value
    Some(Json::Null) | None => ""
    _ => raise BarcodeError("barcode: mark field must be a string")
  }
}

///|
fn mark_number(value : Json) -> Float raise BarcodeError {
  let number = match value {
    Json::Number(value, ..) => value
    Json::Null => 0.0
    _ => raise BarcodeError("barcode: mark box must contain numbers")
  }
  let result = Float::from_double(number)
  if result.is_nan() || result.is_inf() {
    raise BarcodeError("barcode: non-finite mark box")
  }
  result
}

///|
fn mark_check_size(payload : String) -> Unit raise BarcodeError {
  let limit = MAX_TEXT * 2 + 256
  if payload.length() > limit {
    raise BarcodeError("barcode: mark is too large")
  }
  let mut size = 0
  for ch in payload {
    let c = ch.to_int()
    size += if c < 0x80 {
      1
    } else if c < 0x800 {
      2
    } else if c < 0x10000 {
      3
    } else {
      4
    }
    if size > limit {
      raise BarcodeError("barcode: mark is too large")
    }
  }
}

///|
/// Parse a BARCODE payload for an implemented symbology. Unknown symbologies,
/// malformed JSON, oversize payloads and empty or non-finite boxes are rejected.
pub fn parse_mark(payload : String) -> Mark raise BarcodeError {
  mark_check_size(payload)
  let json = @json.parse(payload) catch {
    _ => raise BarcodeError("barcode: invalid mark JSON")
  }
  let fields = match json {
    Json::Object(fields) => fields
    _ => raise BarcodeError("barcode: mark must be an object")
  }
  let format = kind(mark_string(fields, "kind"))
  if format == "" {
    raise BarcodeError("barcode: unsupported mark symbology")
  }
  let text = mark_string(fields, "text")
  let level = mark_string(fields, "level")
  let quiet = match fields.get("quiet") {
    Some(Json::Number(n, ..)) => {
      if n < -2147483648.0 || n > 2147483647.0 || n != n.to_int().to_double() {
        raise BarcodeError("barcode: mark quiet must be an integer")
      }
      n.to_int()
    }
    Some(Json::Null) | None => 0
    _ => raise BarcodeError("barcode: mark quiet must be an integer")
  }
  let no_text = match fields.get("noText") {
    Some(Json::True) => true
    Some(Json::False) | Some(Json::Null) | None => false
    _ => raise BarcodeError("barcode: mark noText must be boolean")
  }
  let coords = match fields.get("box") {
    Some(Json::Array(values)) if values.length() >= 4 => values
    _ => raise BarcodeError("barcode: mark box must have four numbers")
  }
  let x = mark_number(coords[0])
  let y = mark_number(coords[1])
  let width = mark_number(coords[2])
  let height = mark_number(coords[3])
  if width <= 0.0F || height <= 0.0F {
    raise BarcodeError("barcode: mark requires a nonempty box")
  }
  { kind: format, text, level, quiet, no_text, box: (x, y, width, height), }
}

///|
/// Recreate the marked modules. EAN/UPC marks requesting readable digits are
/// rejected until those digit paths are supported.
pub fn Mark::symbol(self : Mark) -> Symbol raise BarcodeError {
  let format = kind(self.kind)
  if !self.no_text &&
    (format == "ean13" || format == "ean8" || format == "upca") {
    raise BarcodeError("barcode: readable EAN/UPC digits are not implemented")
  }
  let source = encode(format, self.text, quiet=self.quiet)
  {
    text: source.text,
    modules: source.modules,
    format: source.format,
    quiet: self.quiet,
    no_text: self.no_text,
    level: self.level,
  }
}
