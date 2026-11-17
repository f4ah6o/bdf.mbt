///|
fn code93_shared_symbol(value : String, bits : String) -> @barcode.Symbol? {
  if value.length() > @barcode.MAX_TEXT {
    return None
  }
  let symbol = @barcode.encode("code93", value, quiet=-1) catch {
    _ => return None
  }
  if symbol.width() != bits.length() {
    return None
  }
  for i in 0..<bits.length() {
    if symbol.at(i, 0) != (bits[i] == '1') {
      return None
    }
  }
  Some(symbol)
}
