///|
/// Decode Markdown as upstream does: prefer valid UTF-8, then try the Go
/// Shift_JIS and EUC-JP decoders without replacement, and finally Windows-1252.
fn md_decode_text(data : Bytes) -> String {
  let bytes = if data.has_prefix(b"\xef\xbb\xbf") {
    data[3:].to_owned()
  } else {
    data
  }
  try {
    return @utf8.decode(bytes[:])
  } catch {
    _ => ()
  }
  for encoding in ["Shift_JIS", "EUC-JP"] {
    let text = @csv.decode_charset(bytes, encoding) catch { _ => "�" }
    if !text.contains("�") {
      return text
    }
  }
  @csv.decode_charset(bytes, "WINDOWS-1252") catch {
    _ => @utf8.decode_lossy(bytes[:])
  }
}
