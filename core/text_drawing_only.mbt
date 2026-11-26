///|
/// Mark a sequence of text drawing commands already represented by a logical
/// text run. Older readers ignore the extension and still paint the text.
pub fn ObjectBuilder::text_drawing_only(
  self : ObjectBuilder,
  enabled : Bool,
) -> Unit {
  self.ext(
    if enabled {
      b"bdf:text-drawing-only:1\x01"
    } else {
      b"bdf:text-drawing-only:1\x00"
    },
  )
}

///|
pub fn decode_text_drawing_only(payload : Bytes) -> Bool? {
  if payload == b"bdf:text-drawing-only:1\x01" {
    Some(true)
  } else if payload == b"bdf:text-drawing-only:1\x00" {
    Some(false)
  } else {
    None
  }
}
