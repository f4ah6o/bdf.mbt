///|
#export_name("png_fixture")
pub fn png_fixture(mode : Int32) -> Bytes {
  let kind = if mode == 0 {
    @source_rowenc.RGBA
  } else if mode == 1 {
    @source_rowenc.Gray
  } else if mode == 2 {
    @source_rowenc.Bilevel
  } else {
    @source_rowenc.BilevelIndexed
  }
  let input = if mode == 0 {
    b"\x00\x00\x00\x00\x10\x20\x40\x80\xff\x64\x0a\xff\x07\x06\x05\x0a\x02\x01\x00\x03\x08\x08\x08\x09"
  } else if mode == 3 {
    b"\x00\x00\x01\x01\x01\x00"
  } else {
    b"\x00\x7f\x80\xff\x80\x01"
  }
  let out = @buffer.Buffer()
  let sink : (Bytes) -> Unit raise = bytes => out.write_bytes(bytes)
  let writer = try! @source_rowenc.new_png(3, 2, kind, sink, level=6, dpi=96.0)
  let stride = if mode == 0 { 12 } else { 3 }
  try! writer.write_rows(input[:stride].to_owned(), 1)
  try! writer.write_rows(input[stride:].to_owned(), 1)
  try! writer.close()
  out.to_bytes()
}

///|
#export_name("tiff_fixture")
pub fn tiff_fixture(mode : Int32) -> Bytes {
  let kind = if mode == 0 {
    @source_rowenc.RGBA
  } else if mode == 1 {
    @source_rowenc.Gray
  } else if mode == 2 {
    @source_rowenc.Bilevel
  } else {
    @source_rowenc.BilevelIndexed
  }
  let input = if mode == 0 {
    b"\x00\x00\x00\x00\x10\x20\x40\x80\xff\x64\x0a\xff\x07\x06\x05\x0a\x02\x01\x00\x03\x08\x08\x08\x09"
  } else if mode == 3 {
    b"\x00\x00\x01\x01\x01\x00"
  } else {
    b"\x00\x7f\x80\xff\x80\x01"
  }
  let out = @buffer.Buffer()
  let sink : (Bytes) -> Unit raise = bytes => out.write_bytes(bytes)
  let writer = try! @source_rowenc.new_tiff(3, 2, kind, sink, dpi=96.0)
  let stride = if mode == 0 { 12 } else { 3 }
  try! writer.write_rows(input[:stride].to_owned(), 1)
  try! writer.write_rows(input[stride:].to_owned(), 1)
  try! writer.close()
  out.to_bytes()
}
