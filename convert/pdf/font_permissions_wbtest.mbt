///|
// Synthetic triangle font from compat/visual/generate_font.py. No third-party
// font bytes: tests change permission flags only on this project-owned fixture.
fn pdf_permission_test_font(flags : Int32, short~ : Bool = false) -> Bytes {
  let bytes = b"\x00\x01\x00\x00\x00\x0a\x00\x80\x00\x03\x00\x20\x4f\x53\x2f\x32\x45\x21\x44\x99\x00\x00\x01\x28\x00\x00\x00\x60\x63\x6d\x61\x70\x00\x0c\x00\x94\x00\x00\x01\x90\x00\x00\x00\x34\x67\x6c\x79\x66\x0c\xa7\xbb\xac\x00\x00\x01\xcc\x00\x00\x00\x26\x68\x65\x61\x64\x5a\x1d\xa4\xce\x00\x00\x00\xac\x00\x00\x00\x36\x68\x68\x65\x61\x05\xde\x02\x28\x00\x00\x00\xe4\x00\x00\x00\x24\x68\x6d\x74\x78\x02\xee\x00\x00\x00\x00\x01\x88\x00\x00\x00\x06\x6c\x6f\x63\x61\x00\x13\x00\x00\x00\x00\x01\xc4\x00\x00\x00\x06\x6d\x61\x78\x70\x00\x05\x00\x08\x00\x00\x01\x08\x00\x00\x00\x20\x6e\x61\x6d\x65\xf4\x1a\xe2\xfd\x00\x00\x01\xf4\x00\x00\x00\x72\x70\x6f\x73\x74\x00\x28\x00\x00\x00\x00\x02\x68\x00\x00\x00\x26\x00\x01\x00\x00\x00\x01\x00\x00\x53\x65\x86\xe7\x5f\x0f\x3c\xf5\x00\x03\x03\xe8\x00\x00\x00\x00\x7c\x25\xb0\x80\x00\x00\x00\x00\x7c\x25\xb0\x80\x00\x32\x00\x00\x02\x8a\x02\xee\x00\x00\x00\x03\x00\x02\x00\x00\x00\x00\x00\x00\x00\x01\x00\x00\x03\x20\xff\x38\x00\x00\x02\xbc\x00\x32\x00\x32\x02\x8a\x00\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01\x00\x01\x00\x00\x00\x02\x00\x06\x00\x02\x00\x00\x00\x00\x00\x02\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x03\x02\xbc\x01\x90\x00\x05\x00\x04\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x3f\x3f\x3f\x3f\x00\x00\x00\x41\x00\x41\x03\x20\xff\x38\x00\x00\x03\x20\x00\xc8\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x20\x00\x00\x02\xbc\x00\x00\x00\x32\x00\x00\x00\x00\x00\x02\x00\x00\x00\x03\x00\x00\x00\x14\x00\x03\x00\x01\x00\x00\x00\x14\x00\x04\x00\x20\x00\x00\x00\x04\x00\x04\x00\x01\x00\x00\x00\x41\xff\xff\x00\x00\x00\x41\xff\xff\xff\xc0\x00\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x13\x00\x00\x00\x02\x00\x32\x00\x00\x02\x8a\x02\xee\x00\x02\x00\x05\x00\x00\x33\x01\x01\x25\x33\x27\x32\x01\x2c\x01\x2c\xfe\x8e\x8c\x46\x02\xee\xfd\x12\xc8\xfa\x00\x00\x00\x00\x00\x00\x04\x00\x36\x00\x01\x00\x00\x00\x00\x00\x01\x00\x0d\x00\x00\x00\x01\x00\x00\x00\x00\x00\x02\x00\x07\x00\x0d\x00\x03\x00\x01\x04\x09\x00\x01\x00\x1a\x00\x14\x00\x03\x00\x01\x04\x09\x00\x02\x00\x0e\x00\x2e\x42\x44\x46\x20\x53\x79\x6e\x74\x68\x65\x74\x69\x63\x52\x65\x67\x75\x6c\x61\x72\x00\x42\x00\x44\x00\x46\x00\x20\x00\x53\x00\x79\x00\x6e\x00\x74\x00\x68\x00\x65\x00\x74\x00\x69\x00\x63\x00\x52\x00\x65\x00\x67\x00\x75\x00\x6c\x00\x61\x00\x72\x00\x00\x00\x02\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x00\x00\x24\x00\x00".to_array()
  let data = Bytes::from_array(bytes)
  for i in 0..<pdf_sfnt_u16(data, 4) {
    let p = 12 + i * 16
    if data[p:p + 4].to_owned() == b"OS/2" {
      let offset = pdf_sfnt_u32(data, p + 8).to_int()
      bytes[offset + 8] = ((flags >> 8) & 255).to_byte()
      bytes[offset + 9] = (flags & 255).to_byte()
      if short {
        bytes[p + 15] = b'\x0a'
      }
    }
  }
  Bytes::from_array(bytes)
}

///|
test "PDF font permission flags respect precedence and short OS2" {
  for short in [false, true] {
    for flags in [0, 1, 4, 8, 6, 10, 14, 0x100, 0x104, 0x108] {
      let (allowed, warning) = pdf_font_permission(
        pdf_permission_test_font(flags, short~),
        "ABCDEF+Synthetic",
      )
      assert_true(allowed)
      assert_eq(warning is Some(_), (flags & 0x100) != 0)
    }
    for flags in [2, 3, 0x102, 0x200, 0x202, 0x204, 0x208, 0x300] {
      let (allowed, warning) = pdf_font_permission(
        pdf_permission_test_font(flags, short~),
        "ABCDEF+Synthetic",
      )
      assert_false(allowed)
      assert_true(warning.unwrap().contains("ABCDEF+Synthetic"))
      assert_false(warning.unwrap().contains("embedding every glyph"))
    }
  }
  assert_eq(
    pdf_font_permission(pdf_permission_test_font(2), "Embedded").1,
    Some(
      "font Embedded: its embedding permission (OS/2 fsType 0x0002) is Restricted License; using a system font",
    ),
  )
  assert_eq(
    pdf_font_permission(pdf_permission_test_font(0x200), "Embedded").1,
    Some(
      "font Embedded: its embedding permission (OS/2 fsType 0x0200) allows bitmaps only; using a system font",
    ),
  )
}

///|
test "PDF font permission rejects outline embedding and deduplicates warnings" {
  for flags in [2, 3, 0x200, 0x202, 0x302] {
    let input = pdf_embedded_font_test_document(
      pdf_permission_test_font(flags),
      "",
    )
    let file = pdf_open_file(input)
    let g = PdfGraphics::new(200, 200, (1, 0, 0, -1, 0, 200), file=Some(file))
    let (font, _) = g.simple_font_resource(file, PdfRef(5L, 0L))
    ignore(g.simple_font_resource(file, PdfRef(5L, 0L)))
    assert_eq(font.embedded, None)
    assert_eq(g.warnings.length(), 1)
    let (document, warnings) = pdf_graphics_document_result(
      input,
      no_text_index=true,
    )
    assert_eq(warnings.length(), 1)
    let manifest = @core.open_single(document).manifest
    assert_eq(manifest.parts.filter(p => p.kind == "font").length(), 0)
  }
}

///|
test "PDF font permission NoSubset retains whole font and flag" {
  for short in [false, true] {
    let source = pdf_permission_test_font(0x100, short~)
    let input = pdf_embedded_font_test_document(source, "")
    let (document, warnings) = pdf_graphics_document_result(
      input,
      no_text_index=true,
    )
    assert_eq(warnings, [
      "font Embedded: its embedding permission (OS/2 fsType 0x0100) forbids subsetting; embedding every glyph",
    ])
    let (_, data) = pdf_test_font_part(document)
    let original = @sfnt.parse(source)
    let emitted = @sfnt.parse(data)
    assert_eq(emitted.metrics.glyph_count, original.metrics.glyph_count)
    assert_eq(emitted.table("glyf"), original.table("glyf"))
    assert_eq(emitted.table("loca"), original.table("loca"))
    assert_eq(pdf_font_fstype(data), Some(0x100))
  }
}

///|
test "PDF font permission warning waits for NoSubset output" {
  let input = pdf_embedded_font_test_document(
    pdf_permission_test_font(0x100),
    "",
  )
  let file = pdf_open_file(input)
  let g = PdfGraphics::new(200, 200, (1, 0, 0, -1, 0, 200), file=Some(file))
  let (font, _) = g.simple_font_resource(file, PdfRef(5L, 0L))
  assert_eq(g.warnings.length(), 0)
  g.warn_font_permission(font)
  g.warn_font_permission(font)
  assert_eq(g.warnings.length(), 1)
}

///|
test "PDF font permission permitted programs preserve whole canvas bytes" {
  for flags in [0, 4, 8, 6, 10] {
    let data = pdf_permission_test_font(flags)
    let (document, warnings) = pdf_graphics_document_result(
      pdf_embedded_font_test_document(data, ""),
      no_text_index=true,
    )
    assert_eq(warnings.length(), 0)
    let (_, program) = pdf_test_font_part(document)
    assert_eq(program, @sfnt.parse(data).canvas_program())
  }
}
