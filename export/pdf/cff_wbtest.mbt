///|
/// The subset fixture has three glyphs. Its format-0 charset intentionally
/// assigns CIDs out of GID order: GID 1 is CID 1000, GID 2 is CID 500.
fn cff_pdf_fixture(duplicate~ : Bool = false) -> Bytes raise {
  let cff : Bytes = b"\x01\x00\x04\x01\x00\x01\x01\x01\x0d\x53\x79\x6e\x74\x68\x65\x74\x69\x63\x43\x49\x44\x00\x01\x01\x01\x2c\x1d\x00\x00\x00\x00\x1d\x00\x00\x00\x00\x1d\x00\x00\x00\x00\x0c\x1e\x1d\x00\x00\x00\x60\x11\x1d\x00\x00\x00\x6e\x0c\x24\x1d\x00\x00\x00\x55\x0c\x25\x1d\x00\x00\x00\x50\x0f\x00\x00\x00\x02\x01\x01\x02\x04\x0b\x8b\x0b\x00\x03\xe8\x01\xf4\x03\x00\x02\x00\x00\x00\x00\x01\x01\x00\x03\x00\x03\x01\x01\x02\x05\x08\x0e\x20\x0a\x0e\x21\x1d\x0e\x00\x02\x01\x01\x0c\x17\x1d\x00\x00\x00\x06\x1d\x00\x00\x00\x8a\x12\x1d\x00\x00\x00\x06\x1d\x00\x00\x00\x98\x12\x1d\x00\x00\x00\x06\x13\x00\x02\x01\x01\x02\x03\x0b\x0b\x1d\x00\x00\x00\x06\x13\x00\x02\x01\x01\x02\x03\x0b\x0b"
  let program = cff.to_array()
  if duplicate {
    // Both drawing glyphs must not be allowed to claim CID 1000.
    program[83] = program[81]
    program[84] = program[82]
  }
  @sfnt.from_cff(
    Bytes::from_array(program),
    1000,
    3,
    [500, 700, 900],
    { 26085: 1, 26412: 2 },
    "SyntheticCID",
    400,
    false,
  )
}

///|
test "CID-keyed CFF uses CIDs for PDF text, widths and Unicode" {
  let options = { ..PdfOptions::new(), fallback_font: Some(cff_pdf_fixture()), }
  let result = write_bytes(fontless_pdf_document("日本"), options)
  assert_eq(result.warnings, [])
  let pdf = @utf8.decode_lossy(result.bytes[:])
  assert_true(pdf.contains("/Subtype /CIDFontType0C"))
  assert_true(pdf.contains("/W [500 [900] 1000 [700]]"))
  assert_true(pdf.contains("<03E801F4> Tj"))
  assert_true(pdf.contains("<03E8> <65E5>"))
  assert_true(pdf.contains("<01F4> <672C>"))

  let resources = PdfResources::new(PdfWriter::new())
  assert_eq(
    resources.prepare_fallback(Some(cff_pdf_fixture()), [26085, 26412]),
    None,
  )
  ignore(resources.fallback_text("日本"))
  assert_eq(resources.char_glyphs(resources.fonts[0], "日本"), [
    (1000, 700),
    (500, 900),
  ])
}

///|
test "ambiguous CFF charset is reported and not embedded" {
  let options = {
    ..PdfOptions::new(),
    fallback_font: Some(cff_pdf_fixture(duplicate=true)),
  }
  let result = write_bytes(fontless_pdf_document("日本"), options)
  assert_true(
    result.warnings.contains(
      "the fallback font is not embedded: unsupported OpenType/CFF font structure",
    ),
  )
  assert_false(@utf8.decode_lossy(result.bytes[:]).contains("/FontFile3"))
}
