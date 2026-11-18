///|
// Legacy PDFMe accepts values and module rows that differ from the standards.
// Do not substitute merely because the widths or digit strings agree.
fn upce_msi_shared_symbol(
  format : String,
  value : String,
  bits : String,
) -> @barcode.Symbol? {
  if value.length() > @barcode.MAX_TEXT {
    return None
  }
  let symbol = @barcode.encode(format, value, quiet=-1, no_text=true) catch {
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
