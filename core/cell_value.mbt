///|
/// Emit complete spreadsheet display text after a CELL mark. This versioned
/// extension is ignored by older readers; it never contains formula source.
pub fn ObjectBuilder::cell_value(self : ObjectBuilder, value : String) -> Unit raise {
  let payload = @utf8.encode("bdf:cell-value:1\x00" + value)
  if payload.length() > 1048593 {
    raise BadFormat("cell display value exceeds 1 MiB")
  }
  self.ext(payload)
}

///|
/// Decode the version-one cell display extension; unknown extensions are absent.
pub fn decode_cell_value(payload : Bytes) -> String? raise {
  let prefix = @utf8.encode("bdf:cell-value:1\x00")
  if payload.length() < prefix.length() {
    return None
  }
  for i in 0..<prefix.length() {
    if payload[i] != prefix[i] {
      return None
    }
  }
  if payload.length() - prefix.length() > 1048576 {
    raise BadFormat("cell display value exceeds 1 MiB")
  }
  // Decode with the namespace attached, preserving a BOM at the value start.
  let text = @utf8.decode(payload) catch {
    _ => raise BadFormat("invalid cell display value UTF-8")
  }
  Some(text.substring(start=prefix.length()).to_string())
}
