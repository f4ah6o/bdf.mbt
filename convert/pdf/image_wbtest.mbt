///|
fn pdf_test_pad_offset(offset : Int32) -> String {
  let text = offset.to_string()
  let mut padding = 10 - text.length()
  let out = StringBuilder()
  while padding > 0 {
    out.write_string("0")
    padding -= 1
  }
  out.write_string(text)
  out.to_string()
}

///|
fn pdf_test_stream(extra : String, data : Bytes) -> Bytes {
  let out = @buffer.Buffer()
  out.write_string_utf8("<< ")
  out.write_string_utf8(extra)
  out.write_string_utf8(" /Length ")
  out.write_string_utf8(data.length().to_string())
  out.write_string_utf8(" >>\nstream\n")
  out.write_bytesview(data[:])
  out.write_string_utf8("\nendstream")
  out.to_bytes()
}

///|
fn pdf_test_pdf(objects : Array[Bytes]) -> Bytes {
  let out = @buffer.Buffer()
  out.write_string_utf8("%PDF-1.7\n")
  let offsets : Array[Int32] = []
  for i, body in objects {
    offsets.push(out.length())
    out.write_string_utf8("\{i + 1} 0 obj\n")
    out.write_bytesview(body[:])
    out.write_string_utf8("\nendobj\n")
  }
  let xref = out.length()
  out.write_string_utf8("xref\n0 \{objects.length() + 1}\n")
  out.write_string_utf8("0000000000 65535 f \n")
  for offset in offsets {
    out.write_string_utf8(pdf_test_pad_offset(offset) + " 00000 n \n")
  }
  out.write_string_utf8(
    "trailer\n<< /Size \{objects.length() + 1} /Root 1 0 R >>\nstartxref\n\{xref}\n%%EOF\n",
  )
  out.to_bytes()
}

///|
fn pdf_xobject_test_document(
  content : Bytes,
  xobject_dict : String,
  xobject_data : Bytes,
) -> Bytes {
  pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Resources << /XObject << /Im1 5 0 R >> >> /Contents 4 0 R >>",
    pdf_test_stream("", content),
    pdf_test_stream(xobject_dict, xobject_data),
  ])
}

///|
fn pdf_test_png_u32(png : Bytes, offset : Int32) -> Int32 {
  (png[offset].to_int() << 24) |
  (png[offset + 1].to_int() << 16) |
  (png[offset + 2].to_int() << 8) |
  png[offset + 3].to_int()
}

///|
fn pdf_test_png_idat(png : Bytes) -> Bytes raise {
  let out = @buffer.Buffer()
  let mut pos = 8
  while pos + 12 <= png.length() {
    let length = pdf_test_png_u32(png, pos)
    let kind = png[pos + 4:pos + 8]
    if kind == b"IDAT" {
      out.write_bytesview(png[pos + 8:pos + 8 + length])
    }
    pos += 12 + length
  }
  out.to_bytes()
}

///|
fn pdf_test_image_bytes(document : Bytes) -> Bytes raise {
  let split = @core.single_to_split(document)
  let manifest = @core.parse_manifest(@utf8.decode(split.manifest))
  for part in manifest.parts {
    if part.kind == "img" {
      return @core.open_single(document).part(part.hash)
    }
  }
  fail("PDF image part is missing")
}

///|
fn pdf_inline_content(dict : String, data : Bytes) -> Bytes {
  let out = @buffer.Buffer()
  out.write_string_utf8("q 100 0 0 100 10 20 cm BI\n")
  out.write_string_utf8(dict)
  out.write_string_utf8("\nID ")
  out.write_bytesview(data[:])
  out.write_string_utf8("\nEI Q")
  out.to_bytes()
}

///|
fn pdf_inline_test_document(content : Bytes) -> Bytes {
  pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>",
    pdf_test_stream("", content),
  ])
}

///|
fn pdf_inline_mask_content(dict : String, data : Bytes) -> Bytes {
  let out = @buffer.Buffer()
  out.write_string_utf8("q 1 0 0 rg 100 0 0 100 10 20 cm BI\n")
  out.write_string_utf8(dict)
  out.write_string_utf8("\nID ")
  out.write_bytesview(data[:])
  out.write_string_utf8("\nEI Q")
  out.to_bytes()
}

///|
fn pdf_test_red_mask_scanline(pixels : Int32) -> Bytes {
  let out = @buffer.Buffer()
  out.write_byte(0)
  for _ in 0..<pixels {
    out.write_byte(0xff)
    out.write_byte(0)
    out.write_byte(0)
    out.write_byte(0xff)
  }
  out.to_bytes()
}

///|
fn pdf_test_image_rgb(
  document : Bytes,
  width : Int32,
  height : Int32,
) -> Bytes raise {
  let png = pdf_test_image_bytes(document)
  assert_eq(png[:8], b"\x89PNG\r\n\x1a\n"[:], msg="PDF image PNG signature")
  assert_eq(pdf_test_png_u32(png, 16), width, msg="PDF image width")
  assert_eq(pdf_test_png_u32(png, 20), height, msg="PDF image height")
  @zlib.decompress(pdf_test_png_idat(png))
}

///|
fn pdf_test_image_rgba(
  document : Bytes,
  width : Int32,
  height : Int32,
) -> Bytes raise {
  let png = pdf_test_image_bytes(document)
  assert_eq(png[:8], b"\x89PNG\r\n\x1a\n"[:], msg="PDF image PNG signature")
  assert_eq(pdf_test_png_u32(png, 16), width, msg="PDF image width")
  assert_eq(pdf_test_png_u32(png, 20), height, msg="PDF image height")
  assert_eq(png[25].to_int(), 6, msg="PDF image colour type")
  @zlib.decompress(pdf_test_png_idat(png))
}

///|
test "PDF JPEG image XObject is stored unchanged" {
  let jpeg = b"\xff\xd8\xff\xe0\x00\x10\x4a\x46\x49\x46\x00\x01\x01\x01\x00\x48\x00\x48\x00\x00\xff\xdb\x00\x43\x00\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xdb\x00\x43\x01\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xc0\x00\x11\x08\x00\x01\x00\x01\x03\x01\x22\x00\x02\x11\x01\x03\x11\x01\xff\xc4\x00\x15\x00\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x05\xff\xc4\x00\x14\x10\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xff\xda\x00\x0c\x03\x01\x00\x02\x10\x03\x10\x00\x00\x01\x7f\xff\xc4\x00\x14\x10\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xff\xda\x00\x08\x01\x01\x00\x01\x05\x02\x7f\xff\xc4\x00\x14\x11\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xff\xda\x00\x08\x01\x03\x01\x01\x3f\x01\x7f\xff\xc4\x00\x14\x11\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xff\xda\x00\x08\x01\x02\x01\x01\x3f\x01\x7f\xff\xc4\x00\x14\x10\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xff\xda\x00\x08\x01\x01\x00\x06\x3f\x02\x7f\xff\xc4\x00\x14\x10\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xff\xda\x00\x08\x01\x01\x00\x01\x3f\x21\x7f\xff\xda\x00\x0c\x03\x01\x00\x02\x00\x03\x00\x00\x00\x10\xff\xc4\x00\x14\x11\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xff\xda\x00\x08\x01\x03\x01\x01\x3f\x10\x7f\xff\xc4\x00\x14\x11\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xff\xda\x00\x08\x01\x02\x01\x01\x3f\x10\x7f\xff\xc4\x00\x14\x10\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xff\xda\x00\x08\x01\x01\x00\x01\x3f\x10\x7f\xff\xd9"
  let document = pdf_graphics_document(
    pdf_xobject_test_document(
      b"q 100 0 0 100 10 20 cm /Im1 Do Q", "/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode",
      jpeg,
    ),
    no_text_index=true,
  )
  let split = @core.single_to_split(document)
  let manifest = @core.parse_manifest(@utf8.decode(split.manifest))
  let mut image_hash = ""
  for part in manifest.parts {
    if part.kind == "img" {
      image_hash = part.hash
    }
  }
  assert_true(image_hash != "", msg="PDF image part")
  let opened = @core.open_single(document)
  assert_eq(opened.part(image_hash), jpeg, msg="PDF image bytes")
  let body_hash = manifest.views[0].pages[0].layers[0].object
  let resources = @core.decode_object_resources(opened.part(body_hash))
  assert_eq(resources.object.images, [image_hash], msg="PDF image resource")
}

///|
test "PDF Flate RGB samples become PNG" {
  let document = pdf_graphics_document(
    pdf_xobject_test_document(
      b"q 100 0 0 100 10 20 cm /Im1 Do Q",
      "/Type /XObject /Subtype /Image /Width 2 /Height 1 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode",
      @zlib.compress(b"\xff\x00\x00\x00\xff\x00"[:]),
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_rgb(document, 2, 1),
    b"\x00\xff\x00\x00\x00\xff\x00",
    msg="PDF RGB scanline",
  )
}

///|
test "PDF Flate CMYK samples become RGB PNG" {
  let document = pdf_graphics_document(
    pdf_xobject_test_document(
      b"q 100 0 0 100 10 20 cm /Im1 Do Q",
      "/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceCMYK /BitsPerComponent 8 /Filter /FlateDecode",
      @zlib.compress(b"\x00\x00\x00\x00"[:]),
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_rgb(document, 1, 1),
    b"\x00\xff\xff\xff",
    msg="PDF CMYK scanline",
  )
}

///|
test "PDF image bit depths other than 8 are warned and skipped" {
  let (_, warnings) = pdf_graphics_document_result(
    pdf_xobject_test_document(
      b"q 100 0 0 100 10 20 cm /Im1 Do Q",
      "/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray /BitsPerComponent 1 /Filter /FlateDecode",
      @zlib.compress(b"\x00"[:]),
    ),
    no_text_index=true,
  )
  assert_true(
    warnings.contains(
      "image: PDF image bit depths other than 8 are not supported yet",
    ),
    msg="PDF bit depth warning",
  )
}

///|
test "PDF image Decode arrays invert RGB samples" {
  let document = pdf_graphics_document(
    pdf_xobject_test_document(
      b"q 10 0 0 10 0 0 cm /Im1 Do Q",
      "/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Decode [1 0 1 0 1 0]",
      b"\xff\x00\x00",
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_rgb(document, 1, 1),
    b"\x00\x00\xff\xff",
    msg="PDF decoded RGB sample",
  )
}

///|
test "PDF Indexed image XObject uses its palette" {
  let document = pdf_graphics_document(
    pdf_xobject_test_document(
      b"q 10 0 0 10 0 0 cm /Im1 Do Q",
      "/Type /XObject /Subtype /Image /Width 2 /Height 1 /ColorSpace [/Indexed /DeviceRGB 1 <ff000000ff00>] /BitsPerComponent 8",
      b"\x00\x01",
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_rgb(document, 2, 1),
    b"\x00\xff\x00\x00\x00\xff\x00",
    msg="PDF Indexed image scanline",
  )
}

///|
test "PDF inline JPEG image is stored unchanged" {
  let jpeg = b"\xff\xd8inline\xff\xd9"
  let document = pdf_graphics_document(
    pdf_inline_test_document(
      pdf_inline_content("/W 1 /H 1 /CS /RGB /BPC 8 /F /DCTDecode", jpeg),
    ),
    no_text_index=true,
  )
  assert_eq(pdf_test_image_bytes(document), jpeg, msg="PDF inline JPEG bytes")
}

///|
test "PDF raw inline image length wins over an embedded EI marker" {
  let document = pdf_graphics_document(
    pdf_inline_test_document(
      pdf_inline_content("/W 4 /H 1 /CS /G /BPC 8", b"x EI"),
    ),
    no_text_index=true,
  )
  assert_true(document.length() > 0, msg="PDF raw inline image length")
}

///|
test "PDF inline Flate RGB samples become PNG" {
  let document = pdf_graphics_document(
    pdf_inline_test_document(
      pdf_inline_content(
        "/W 2 /H 1 /CS /RGB /BPC 8 /F /FlateDecode",
        @zlib.compress(b"\xff\x00\x00\x00\xff\x00"[:]),
      ),
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_rgb(document, 2, 1),
    b"\x00\xff\x00\x00\x00\xff\x00",
    msg="PDF inline RGB scanline",
  )
}

///|
test "PDF inline raw gray samples become PNG" {
  let document = pdf_graphics_document(
    pdf_inline_test_document(
      pdf_inline_content("/W 1 /H 1 /CS /G /BPC 8", b"\x80"),
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_rgb(document, 1, 1),
    b"\x00\x80\x80\x80",
    msg="PDF inline gray scanline",
  )
}

///|
test "PDF image mask XObject becomes RGBA PNG" {
  let document = pdf_graphics_document(
    pdf_xobject_test_document(
      b"q 1 0 0 rg 100 0 0 100 10 20 cm /Im1 Do Q",
      "/Type /XObject /Subtype /Image /ImageMask true /Width 8 /Height 1 /BitsPerComponent 1 /Filter /FlateDecode",
      @zlib.compress(b"\x00"[:]),
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_rgba(document, 8, 1),
    pdf_test_red_mask_scanline(8),
    msg="PDF mask scanline",
  )
}

///|
test "PDF inline image mask becomes RGBA PNG" {
  let document = pdf_graphics_document(
    pdf_inline_test_document(
      pdf_inline_mask_content(
        "/W 8 /H 1 /IM true /BPC 1 /F /FlateDecode",
        @zlib.compress(b"\x00"[:]),
      ),
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_rgba(document, 8, 1),
    pdf_test_red_mask_scanline(8),
    msg="PDF inline mask scanline",
  )
}

///|
fn pdf_test_rgba_scanline(
  pixels : Array[(Int32, Int32, Int32, Int32)],
) -> Bytes {
  let out = @buffer.Buffer()
  out.write_byte(0)
  for pixel in pixels {
    let (red, green, blue, alpha) = pixel
    out.write_byte(red.to_byte())
    out.write_byte(green.to_byte())
    out.write_byte(blue.to_byte())
    out.write_byte(alpha.to_byte())
  }
  out.to_bytes()
}

///|
fn pdf_masked_image_test_document(
  width : Int32,
  height : Int32,
  image_extra : String,
  image_data : Bytes,
  mask_dict : String,
  mask_data : Bytes,
) -> Bytes {
  pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Resources << /XObject << /Im1 5 0 R >> >> /Contents 4 0 R >>",
    pdf_test_stream("", b"q 100 0 0 100 10 20 cm /Im1 Do Q"),
    pdf_test_stream(
      "/Type /XObject /Subtype /Image /Width \{width} /Height \{height} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode " +
      image_extra,
      image_data,
    ),
    pdf_test_stream(mask_dict, mask_data),
  ])
}

///|
test "PDF image soft mask supplies alpha" {
  let document = pdf_graphics_document(
    pdf_masked_image_test_document(
      2,
      1,
      "/SMask 6 0 R",
      @zlib.compress(b"\xff\x00\x00\x00\xff\x00"[:]),
      "/Type /XObject /Subtype /Image /Width 2 /Height 1 /ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /FlateDecode",
      @zlib.compress(b"\x00\xff"[:]),
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_rgba(document, 2, 1),
    pdf_test_rgba_scanline([(255, 0, 0, 0), (0, 255, 0, 255)]),
    msg="PDF soft mask scanline",
  )
}

///|
test "PDF image stencil mask removes painted pixels" {
  let document = pdf_graphics_document(
    pdf_masked_image_test_document(
      1,
      1,
      "/Mask 6 0 R",
      @zlib.compress(b"\xff\x00\x00"[:]),
      "/Type /XObject /Subtype /Image /ImageMask true /Width 1 /Height 1 /BitsPerComponent 1 /Filter /FlateDecode",
      @zlib.compress(b"\x00"[:]),
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_rgba(document, 1, 1),
    pdf_test_rgba_scanline([(255, 0, 0, 0)]),
    msg="PDF stencil attachment scanline",
  )
}

///|
test "PDF encoded images with soft masks use BDF mask commands" {
  let document = pdf_graphics_document(
    pdf_masked_image_test_document(
      1,
      1,
      "/Filter /DCTDecode /SMask 6 0 R",
      b"\xff\xd8inline\xff\xd9",
      "/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /FlateDecode",
      @zlib.compress(b"\xff"[:]),
    ),
    no_text_index=true,
  )
  let commands = pdf_test_body_commands(document)
  let mut groups = 0
  let mut masks = 0
  let mut mask_kind = -1
  for command in commands {
    match command {
      @render.GroupBegin(_, _, _, _, _, _) => groups += 1
      @render.MaskBegin(kind, _, _) => {
        masks += 1
        mask_kind = kind
      }
      _ => ()
    }
  }
  assert_eq(groups, 1, msg="PDF encoded mask group count")
  assert_eq(masks, 1, msg="PDF encoded mask command count")
  assert_eq(mask_kind, 1, msg="PDF encoded soft mask kind")
  let split = @core.single_to_split(document)
  let manifest = @core.parse_manifest(@utf8.decode(split.manifest))
  let mut images = 0
  for part in manifest.parts {
    if part.kind == "img" {
      images += 1
    }
  }
  assert_eq(images, 2, msg="PDF encoded image and mask parts")
}

///|
test "PDF encoded images with stencil masks use alpha masks" {
  let document = pdf_graphics_document(
    pdf_masked_image_test_document(
      1,
      1,
      "/Filter /DCTDecode /Mask 6 0 R",
      b"\xff\xd8inline\xff\xd9",
      "/Type /XObject /Subtype /Image /ImageMask true /Width 1 /Height 1 /BitsPerComponent 1 /Filter /FlateDecode",
      @zlib.compress(b"\x00"[:]),
    ),
    no_text_index=true,
  )
  let commands = pdf_test_body_commands(document)
  let mut mask_kind = -1
  for command in commands {
    match command {
      @render.MaskBegin(kind, _, _) => mask_kind = kind
      _ => ()
    }
  }
  assert_eq(mask_kind, 0, msg="PDF encoded stencil mask kind")
}

///|
fn pdf_form_image_test_document(group : Bool) -> Bytes {
  let form_extra = if group { " /Group << /S /Transparency >>" } else { "" }
  pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Resources << /XObject << /Fm1 5 0 R >> >> /Contents 4 0 R >>",
    pdf_test_stream("", b"q /Fm1 Do Q"),
    pdf_test_stream(
      "/Type /XObject /Subtype /Form /BBox [0 0 100 100] /Resources << /XObject << /Im1 6 0 R >> >>" +
      form_extra,
      b"q 100 0 0 100 0 0 cm /Im1 Do Q",
    ),
    pdf_test_stream(
      "/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode",
      b"\xff\xd8form\xff\xd9",
    ),
  ])
}

///|
test "PDF form XObject inherits its own resources" {
  let document = pdf_graphics_document(
    pdf_form_image_test_document(false),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_bytes(document),
    b"\xff\xd8form\xff\xd9",
    msg="PDF form image bytes",
  )
}

///|
test "PDF form transparency groups are emitted" {
  let document = pdf_graphics_document(
    pdf_form_image_test_document(true),
    no_text_index=true,
  )
  let commands = pdf_test_body_commands(document)
  let mut begins = 0
  let mut ends = 0
  for command in commands {
    match command {
      @render.GroupBegin(_, _, _, _, _, _) => begins += 1
      @render.GroupEnd => ends += 1
      _ => ()
    }
  }
  assert_eq((begins, ends), (1, 1), msg="PDF form transparency group")
}

///|
fn pdf_shading_test_document(shading : String) -> Bytes {
  pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Resources << /Shading << /Sh1 5 0 R >> >> /Contents 4 0 R >>",
    pdf_test_stream("", b"/Sh1 sh"),
    @utf8.encode(shading),
  ])
}

///|
fn pdf_test_body_paints(document : Bytes) -> Array[@core.Paint] raise {
  let split = @core.single_to_split(document)
  let manifest = @core.parse_manifest(@utf8.decode(split.manifest))
  let body_hash = manifest.views[0].pages[0].layers[0].object
  @core.decode_object_resources(@core.open_single(document).part(body_hash)).paints
}

///|
test "PDF axial shading becomes a linear gradient" {
  let document = pdf_graphics_document(
    pdf_shading_test_document(
      "<< /ShadingType 2 /ColorSpace /DeviceRGB /Coords [0 0 200 0] /Function << /FunctionType 2 /Domain [0 1] /C0 [1 0 0] /C1 [0 0 1] /N 1 >> >>",
    ),
    no_text_index=true,
  )
  let paints = pdf_test_body_paints(document)
  guard paints.length() == 1 else { fail("PDF axial shading paint count") }
  guard paints[0] is @core.Gradient(0, coords, stops) else {
    fail("PDF axial shading paint kind")
  }
  assert_eq(coords, [0.0, 0.0, 200.0, 0.0], msg="PDF axial shading coords")
  assert_eq(stops.length(), 2, msg="PDF axial shading stops")
  assert_eq(stops[0].offset, 0.0)
  assert_eq(stops[1].offset, 1.0)
  assert_eq(stops[0].color, 0xff0000ffU.reinterpret_as_int())
  assert_eq(stops[1].color, 0x0000ffffU.reinterpret_as_int())
}

///|
test "PDF radial shading becomes a radial gradient" {
  let document = pdf_graphics_document(
    pdf_shading_test_document(
      "<< /ShadingType 3 /ColorSpace /DeviceRGB /Coords [100 100 0 100 100 100] /Function << /FunctionType 2 /Domain [0 1] /C0 [1 1 1] /C1 [0 0 0] /N 1 >> >>",
    ),
    no_text_index=true,
  )
  let paints = pdf_test_body_paints(document)
  guard paints.length() == 1 else { fail("PDF radial shading paint count") }
  guard paints[0] is @core.Gradient(1, coords, stops) else {
    fail("PDF radial shading paint kind")
  }
  assert_eq(
    coords,
    [100.0, 100.0, 0.0, 100.0, 100.0, 100.0],
    msg="PDF radial shading coords",
  )
  assert_eq(stops.length(), 2, msg="PDF radial shading stops")
  assert_eq(stops[0].color, 0xffffffffU.reinterpret_as_int())
  assert_eq(stops[1].color, 0x000000ffU.reinterpret_as_int())
}

///|
test "PDF stitching shading samples its functions" {
  let document = pdf_graphics_document(
    pdf_shading_test_document(
      "<< /ShadingType 2 /ColorSpace /DeviceRGB /Coords [0 0 200 0] /Function << /FunctionType 3 /Domain [0 1] /Functions [<< /FunctionType 2 /Domain [0 1] /C0 [1 0 0] /C1 [0 1 0] /N 1 >> << /FunctionType 2 /Domain [0 1] /C0 [0 1 0] /C1 [0 0 1] /N 1 >>] /Bounds [0.5] /Encode [0 1 0 1] >> >>",
    ),
    no_text_index=true,
  )
  let paints = pdf_test_body_paints(document)
  guard paints.length() == 1 else { fail("PDF stitching paint count") }
  guard paints[0] is @core.Gradient(0, _, stops) else {
    fail("PDF stitching paint kind")
  }
  assert_eq(stops.length(), 33, msg="PDF stitching stops")
}

///|
test "PDF function shading falls back to a flat colour" {
  let document = pdf_graphics_document(
    pdf_shading_test_document(
      "<< /ShadingType 1 /ColorSpace /DeviceRGB /Domain [0 1 0 1] /Function << /FunctionType 2 /Domain [0 1] /C0 [1 0 0] /C1 [1 0 0] /N 1 >> >>",
    ),
    no_text_index=true,
  )
  assert_eq(pdf_test_body_paints(document).length(), 0)
}

///|
fn pdf_pattern_test_document(pattern : String, content : Bytes) -> Bytes {
  pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Resources << /Pattern << /P1 5 0 R >> >> /Contents 4 0 R >>",
    pdf_test_stream("", content),
    @utf8.encode(pattern),
    @utf8.encode(
      "<< /ShadingType 2 /ColorSpace /DeviceRGB /Coords [0 0 100 0] /Function << /FunctionType 2 /Domain [0 1] /C0 [1 0 0] /C1 [0 0 1] /N 1 >> >>",
    ),
  ])
}

///|
fn pdf_tiling_pattern_test_document(
  pattern_extra : String,
  pattern_content : Bytes,
  page_content : Bytes,
) -> Bytes {
  pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Resources << /Pattern << /P1 5 0 R >> >> /Contents 4 0 R >>",
    pdf_test_stream("", page_content),
    pdf_test_stream(
      "/Type /Pattern /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 10 10] /XStep 10 /YStep 10 /Matrix [1 0 0 1 0 0] /Resources << >> " +
      pattern_extra,
      pattern_content,
    ),
  ])
}

///|
test "PDF shading pattern fills a path" {
  let document = pdf_graphics_document(
    pdf_pattern_test_document(
      "<< /Type /Pattern /PatternType 2 /Shading 6 0 R /Matrix [1 0 0 1 0 0] >>",
      b"q /Pattern cs /P1 scn 0 0 100 100 re f Q",
    ),
    no_text_index=true,
  )
  let paints = pdf_test_body_paints(document)
  guard paints.length() == 1 else { fail("PDF pattern paint count") }
  guard paints[0] is @core.Gradient(0, coords, stops) else {
    fail("PDF pattern paint kind")
  }
  assert_eq(coords, [0.0, 0.0, 100.0, 0.0], msg="PDF pattern coords")
  assert_eq(stops.length(), 2, msg="PDF pattern stops")
  assert_eq(stops[0].color, 0xff0000ffU.reinterpret_as_int())
  assert_eq(stops[1].color, 0x0000ffffU.reinterpret_as_int())
}

///|
test "PDF tiling pattern fills a path with repeated cells" {
  let document = pdf_graphics_document(
    pdf_tiling_pattern_test_document(
      "",
      b"1 0 0 rg 0 0 10 10 re f",
      b"q /Pattern cs /P1 scn 0 0 20 20 re f Q",
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_fill_rects(document),
    4,
    msg="PDF tiling pattern cell count",
  )
}

///|
test "PDF uncoloured tiling pattern uses the current fill" {
  let document = pdf_graphics_document(
    pdf_tiling_pattern_test_document(
      "/PaintType 2",
      b"0 0 10 10 re f",
      b"q 1 0 0 rg /Pattern cs /P1 scn 0 0 20 20 re f Q",
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_fill_rects(document),
    4,
    msg="PDF uncoloured tiling pattern cell count",
  )
}

///|
test "PDF dense clipped JPEG tiles use one repeating paint" {
  let jpeg = @base64.decode(
    "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAoHBwgHBgoICAgLCgoLDhgQDg0NDh0VFhEYIx8lJCIfIiEmKzcvJik0KSEiMEExNDk7Pj4+JS5ESUM8SDc9Pjv/2wBDAQoLCw4NDhwQEBw7KCIoOzs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozv/wAARCAAEAAQDASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAX/xAAjEAABAgUDBQAAAAAAAAAAAAACAwQAAQYREgUTFCEiMTIz/8QAFAEBAAAAAAAAAAAAAAAAAAAAAP/EABQRAQAAAAAAAAAAAAAAAAAAAAD/2gAMAwEAAhEDEQA/AItUVQ8pTUAZMgzTPevPlOEPm4VQHtQUTH1RGfjpfEcQEAFCEB//2Q=="[:],
  )
  let source = pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Resources << /Pattern << /P 5 0 R >> >> /Contents 4 0 R >>",
    pdf_test_stream("", b"2 0 0 2 0 0 cm /Pattern cs /P scn 0 0 200 200 re f"),
    pdf_test_stream(
      "/PatternType 1 /PaintType 1 /TilingType 2 /BBox [0 0 1 1] /XStep 1 /YStep 1 /Matrix [0.75 0 0 -0.75 0 200] /Resources << /XObject << /I 6 0 R >> >>",
      b"q 1.28 0 0 -1.28 0 1.28 cm /I Do Q",
    ),
    pdf_test_stream(
      "/Type /XObject /Subtype /Image /Width 4 /Height 4 /BitsPerComponent 8 /ColorSpace /DeviceRGB /Filter /DCTDecode",
      jpeg,
    ),
  ])
  let document = pdf_graphics_document(source, no_text_index=true)
  guard pdf_test_body_paints(document) is [@core.Pattern(0, 0, matrix)] else {
    fail("expected one repeating image paint")
  }
  assert_eq(matrix, [0.375 / 32.0, 0.0, 0.0, -0.375 / 32.0, 0.0, 100.0])
  let tile = @utf8.decode(pdf_test_image_bytes(document))
  assert_true(
    tile.contains("viewBox=\"0 0 1 1\"") ||
    tile.contains("viewBox=\"0.0 0.0 1.0 1.0\""),
  )
  assert_true(tile.contains(@base64.encode(jpeg[:])))
}

///|
test "PDF dense gray image pattern follows the form transform" {
  let source = pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 300 400] >>",
    b"<< /Type /Page /Parent 2 0 R /Resources << /XObject << /F 5 0 R >> >> /Contents 4 0 R >>",
    pdf_test_stream("", b"/F Do"),
    pdf_test_stream(
      "/Type /XObject /Subtype /Form /BBox [0 0 200 200] /Matrix [1 0 0 1 10 20] /Resources << /Pattern << /P 6 0 R >> >>",
      b"2 0 0 2 0 0 cm /Pattern cs /P scn 0 0 100 100 re f",
    ),
    pdf_test_stream(
      "/PatternType 1 /PaintType 1 /TilingType 2 /BBox [0 0 1 1] /XStep 1 /YStep 1 /Matrix [0.5 0 0 0.5 2 4] /Resources << /XObject << /I 7 0 R >> >>",
      b"q 1 0 0 1 0 0 cm /I Do Q",
    ),
    pdf_test_stream(
      "/Type /XObject /Subtype /Image /Width 2 /Height 2 /BitsPerComponent 8 /ColorSpace /DeviceGray /Filter /FlateDecode",
      @zlib.compress(b"\x00\xff\x40\x80"[:]),
    ),
  ])
  let document = pdf_graphics_document(source, no_text_index=true)
  guard pdf_test_body_paints(document) is [@core.Pattern(0, 0, matrix)] else {
    fail("expected one repeating image paint inside the form")
  }
  assert_eq(matrix, [0.25 / 32.0, 0.0, 0.0, 0.25 / 32.0, 1.0, 2.0])
  assert_true(@utf8.decode(pdf_test_image_bytes(document)).contains("data:image/png;base64,"))
}

///|
test "PDF non-stream tiling patterns fail closed" {
  let rejected = try {
    ignore(
      pdf_graphics_document(
        pdf_pattern_test_document(
          "<< /Type /Pattern /PatternType 1 /XStep 10 /YStep 10 /BBox [0 0 10 10] >>",
          b"q /Pattern cs /P1 scn 0 0 100 100 re f Q",
        ),
        no_text_index=true,
      ),
    )
    false
  } catch {
    InvalidStream(message) => message.contains("not a stream")
    _ => false
  }
  assert_true(rejected)
}

///|
test "PDF pattern outside a Pattern colour space fails closed" {
  let rejected = try {
    ignore(
      pdf_graphics_document(
        pdf_pattern_test_document(
          "<< /Type /Pattern /PatternType 2 /Shading 6 0 R >>", b"q /P1 scn 0 0 100 100 re f Q",
        ),
        no_text_index=true,
      ),
    )
    false
  } catch {
    InvalidStream(message) => message.contains("Pattern colour space")
    _ => false
  }
  assert_true(rejected)
}

///|
fn pdf_embedded_font_test_document(font_data : Bytes, filter : String) -> Bytes {
  pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>",
    pdf_test_stream("", b"BT /F1 12 Tf 10 10 Td (A) Tj ET"),
    @utf8.encode(
      "<< /Type /Font /Subtype /TrueType /BaseFont /Embedded /FirstChar 32 /LastChar 32 /Widths [600] /FontDescriptor 6 0 R /Encoding /WinAnsiEncoding >>",
    ),
    @utf8.encode(
      "<< /Type /FontDescriptor /FontName /Embedded /Flags 32 /FontBBox [0 0 1000 1000] /ItalicAngle 0 /Ascent 800 /Descent -200 /CapHeight 700 /StemV 80 /FontFile2 7 0 R >>",
    ),
    pdf_test_stream(filter, font_data),
  ])
}

///|
fn pdf_test_font_part(document : Bytes) -> (String, Bytes) raise {
  let split = @core.single_to_split(document)
  let manifest = @core.parse_manifest(@utf8.decode(split.manifest))
  for part in manifest.parts {
    if part.kind == "font" {
      return (part.hash, @core.open_single(document).part(part.hash))
    }
  }
  fail("PDF font part is missing")
}

///|
test "PDF embedded TrueType font is stored unchanged" {
  // A face the sfnt writer cannot parse is stored as the PDF ships it.
  let font_data = b"\x00\x01\x00\x00embedded-true-type"
  let document = pdf_graphics_document(
    pdf_embedded_font_test_document(font_data, ""),
    no_text_index=true,
  )
  let (hash, data) = pdf_test_font_part(document)
  assert_eq(data, font_data, msg="PDF embedded font bytes")
  let split = @core.single_to_split(document)
  let manifest = @core.parse_manifest(@utf8.decode(split.manifest))
  let body_hash = manifest.views[0].pages[0].layers[0].object
  let resources = @core.decode_object_resources(
    @core.open_single(document).part(body_hash),
  )
  assert_eq(resources.fonts[0].hash, Some(hash), msg="PDF font resource hash")
}

///|
test "PDF embedded Flate font stream is decoded" {
  let font_data = b"\x00\x01\x00\x00flate-font"
  let document = pdf_graphics_document(
    pdf_embedded_font_test_document(
      @zlib.compress(font_data[:]),
      "/Filter /FlateDecode",
    ),
    no_text_index=true,
  )
  let (_, data) = pdf_test_font_part(document)
  assert_eq(data, font_data, msg="PDF embedded Flate font bytes")
}

///|
test "PDF Type1 font programs fall back to a system font" {
  let (_, warnings) = pdf_graphics_document_result(
    pdf_test_pdf([
      b"<< /Type /Catalog /Pages 2 0 R >>",
      b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
      b"<< /Type /Page /Parent 2 0 R /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>",
      pdf_test_stream("", b"BT /F1 12 Tf 10 10 Td (A) Tj ET"),
      @utf8.encode(
        "<< /Type /Font /Subtype /Type1 /BaseFont /Embedded /FirstChar 32 /LastChar 32 /Widths [600] /FontDescriptor 6 0 R /Encoding /WinAnsiEncoding >>",
      ),
      @utf8.encode(
        "<< /Type /FontDescriptor /FontName /Embedded /Flags 32 /FontBBox [0 0 1000 1000] /ItalicAngle 0 /Ascent 800 /Descent -200 /CapHeight 700 /StemV 80 /FontFile 7 0 R >>",
      ),
      pdf_test_stream("", b"%!PS-AdobeFont-1.0"),
    ]),
    no_text_index=true,
  )
  let mut found = false
  for warning in warnings {
    if warning.contains("system font") {
      found = true
    }
  }
  assert_true(found, msg="PDF font fallback warning")
}

///|
test "PDF link annotations become link commands" {
  let document = pdf_graphics_document(
    pdf_test_pdf([
      b"<< /Type /Catalog /Pages 2 0 R >>",
      b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
      b"<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Annots [5 0 R] >>",
      pdf_test_stream("", b""),
      @utf8.encode(
        "<< /Type /Annot /Subtype /Link /Rect [10 20 30 40] /A << /S /URI /URI (https://example.org/) >> >>",
      ),
    ]),
    no_text_index=true,
  )
  let split = @core.single_to_split(document)
  let manifest = @core.parse_manifest(@utf8.decode(split.manifest))
  let body_hash = manifest.views[0].pages[0].layers[0].object
  let resources = @core.decode_object_resources(
    @core.open_single(document).part(body_hash),
  )
  let commands = @render.compile_object(resources.object)
  let mut found : (Double, Double, Double, Double, String)? = None
  for command in commands {
    match command {
      @render.Link(x, y, width, height, url) =>
        found = Some((x, y, width, height, url))
      _ => ()
    }
  }
  match found {
    Some((x, y, width, height, url)) => {
      assert_eq((x, y, width, height), (10.0, 20.0, 20.0, 20.0))
      assert_eq(url, "https://example.org/")
    }
    None => fail("PDF link annotation is missing")
  }
}

///|
test "PDF widget field actions become link commands" {
  let document = pdf_graphics_document(
    pdf_test_pdf([
      b"<< /Type /Catalog /Pages 2 0 R >>",
      b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
      b"<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Annots [5 0 R] >>",
      pdf_test_stream("", b""),
      @utf8.encode(
        "<< /Type /Annot /Subtype /Widget /Rect [15 25 45 55] /A << /S /URI /URI (https://example.org/field) >> >>",
      ),
    ]),
    no_text_index=true,
  )
  let split = @core.single_to_split(document)
  let manifest = @core.parse_manifest(@utf8.decode(split.manifest))
  let body_hash = manifest.views[0].pages[0].layers[0].object
  let resources = @core.decode_object_resources(
    @core.open_single(document).part(body_hash),
  )
  let commands = @render.compile_object(resources.object)
  let mut found : (Double, Double, Double, Double, String)? = None
  for command in commands {
    match command {
      @render.Link(x, y, width, height, url) =>
        found = Some((x, y, width, height, url))
      _ => ()
    }
  }
  match found {
    Some((x, y, width, height, url)) => {
      assert_eq((x, y, width, height), (15.0, 25.0, 30.0, 30.0))
      assert_eq(url, "https://example.org/field")
    }
    None => fail("PDF widget field action is missing")
  }
}

///|
fn pdf_optional_content_test_document(config : String, tagged : Bool) -> Bytes {
  let catalog = if tagged {
    "<< /Type /Catalog /Pages 2 0 R /StructTreeRoot << /Type /StructTreeRoot >> /OCProperties << /OCGs [5 0 R] /D " +
    config +
    " >> >>"
  } else {
    "<< /Type /Catalog /Pages 2 0 R /OCProperties << /OCGs [5 0 R] /D " +
    config +
    " >> >>"
  }
  let content = if tagged {
    b"q /P << /MCID 0 >> BDC 0 0 100 100 re f EMC Q"
  } else {
    b"q /OC /L1 BDC 0 0 100 100 re f EMC Q"
  }
  pdf_test_pdf([
    @utf8.encode(catalog),
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Resources << /Properties << /L1 5 0 R >> >> /Contents 4 0 R >>",
    pdf_test_stream("", content),
    b"<< /Type /OCG /Name (Layer) >>",
  ])
}

///|
fn pdf_test_body_commands(document : Bytes) -> Array[@render.Command] raise {
  let split = @core.single_to_split(document)
  let manifest = @core.parse_manifest(@utf8.decode(split.manifest))
  let body_hash = manifest.views[0].pages[0].layers[0].object
  let resources = @core.decode_object_resources(
    @core.open_single(document).part(body_hash),
  )
  @render.compile_object(resources.object)
}

///|
fn pdf_test_fill_rects(document : Bytes) -> Int32 raise {
  let commands = pdf_test_body_commands(document)
  let mut count = 0
  for command in commands {
    match command {
      @render.FillRect(_, _, _, _) | @render.FillPath(_, _) => count += 1
      _ => ()
    }
  }
  count
}

///|
test "PDF optional content off layers are hidden" {
  let document = pdf_graphics_document(
    pdf_optional_content_test_document("<< /OFF [5 0 R] >>", false),
    no_text_index=true,
  )
  assert_eq(pdf_test_fill_rects(document), 0, msg="PDF hidden layer")
}

///|
test "PDF optional content on layers are visible" {
  let document = pdf_graphics_document(
    pdf_optional_content_test_document("<< /ON [5 0 R] >>", false),
    no_text_index=true,
  )
  assert_eq(pdf_test_fill_rects(document), 1, msg="PDF visible layer")
}

///|
test "PDF tagged structure is ignored for rendering" {
  let document = pdf_graphics_document(
    pdf_optional_content_test_document("<< /ON [5 0 R] >>", true),
    no_text_index=true,
  )
  assert_eq(pdf_test_fill_rects(document), 1, msg="PDF tagged content")
}

///|
fn pdf_annotation_appearance_document(with_appearance : Bool) -> Bytes {
  let annotation = if with_appearance {
    "<< /Type /Annot /Subtype /Square /Rect [10 20 30 40] /AP << /N 6 0 R >> >>"
  } else {
    "<< /Type /Annot /Subtype /Square /Rect [10 20 30 40] >>"
  }
  let objects : Array[Bytes] = [
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Annots [5 0 R] >>",
    pdf_test_stream("", b""),
    @utf8.encode(annotation),
  ]
  if with_appearance {
    objects.push(
      pdf_test_stream(
        "/Type /XObject /Subtype /Form /BBox [0 0 10 10] /Resources << >>", b"0 0 1 rg 0 0 10 10 re f",
      ),
    )
  }
  pdf_test_pdf(objects)
}

///|
test "PDF compressed form XObject streams are decoded" {
  let form = @zlib.compress(b"0 0 1 rg 0 0 10 10 re f"[:])
  let document = pdf_graphics_document(
    pdf_xobject_test_document(
      b"q 10 0 0 10 0 0 cm /Im1 Do Q",
      "/Type /XObject /Subtype /Form /BBox [0 0 10 10] /Resources << >> /Filter /FlateDecode",
      form,
    ),
    no_text_index=true,
  )
  assert_eq(pdf_test_fill_rects(document), 1, msg="PDF compressed form XObject")
}

///|
test "PDF annotation appearance streams are drawn" {
  let document = pdf_graphics_document(
    pdf_annotation_appearance_document(true),
    no_text_index=true,
  )
  assert_eq(pdf_test_fill_rects(document), 1, msg="PDF annotation appearance")
}

///|
test "PDF annotations without appearance streams are skipped" {
  let document = pdf_graphics_document(
    pdf_annotation_appearance_document(false),
    no_text_index=true,
  )
  assert_eq(pdf_test_fill_rects(document), 0, msg="PDF annotation without AP")
}

///|
test "PDF colour key mask removes matching pixels" {
  let document = pdf_graphics_document(
    pdf_masked_image_test_document(
      2,
      1,
      "/Mask [0 0 0 0 0 0]",
      @zlib.compress(b"\x00\x00\x00\xff\xff\xff"[:]),
      "",
      b"",
    ),
    no_text_index=true,
  )
  assert_eq(
    pdf_test_image_rgba(document, 2, 1),
    pdf_test_rgba_scanline([(0, 0, 0, 0), (255, 255, 255, 255)]),
    msg="PDF colour key scanline",
  )
}

///|
fn pdf_annotation_state_document(state : String) -> Bytes {
  let annotation = "<< /Type /Annot /Subtype /Square /Rect [10 20 30 40] /AP << /N << /Off 6 0 R /On 7 0 R >> >> /AS /" +
    state +
    " >>"
  pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Annots [5 0 R] >>",
    pdf_test_stream("", b""),
    @utf8.encode(annotation),
    pdf_test_stream(
      "/Type /XObject /Subtype /Form /BBox [0 0 10 10] /Resources << >>", b"",
    ),
    pdf_test_stream(
      "/Type /XObject /Subtype /Form /BBox [0 0 10 10] /Resources << >>", b"0 0 1 rg 0 0 10 10 re f",
    ),
  ])
}

///|
test "PDF annotation appearance state selects the on stream" {
  let document = pdf_graphics_document(
    pdf_annotation_state_document("On"),
    no_text_index=true,
  )
  assert_eq(pdf_test_fill_rects(document), 1, msg="PDF annotation on state")
}

///|
test "PDF annotation appearance state selects the off stream" {
  let document = pdf_graphics_document(
    pdf_annotation_state_document("Off"),
    no_text_index=true,
  )
  assert_eq(pdf_test_fill_rects(document), 0, msg="PDF annotation off state")
}

///|
test "PDF Type3 fonts fall back to a system font" {
  let (_, warnings) = pdf_graphics_document_result(
    pdf_test_pdf([
      b"<< /Type /Catalog /Pages 2 0 R >>",
      b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
      b"<< /Type /Page /Parent 2 0 R /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>",
      pdf_test_stream("", b"BT /F1 12 Tf 10 10 Td (A) Tj ET"),
      b"<< /Type /Font /Subtype /Type3 /FontBBox [0 0 1000 1000] /FontMatrix [0.001 0 0 0.001 0 0] /CharProcs << >> /Encoding << /Type /Encoding /Differences [65 /A] >> /FirstChar 65 /LastChar 65 /Widths [600] >>",
    ]),
    no_text_index=true,
  )
  let mut found = false
  for warning in warnings {
    if warning.contains("system font") {
      found = true
    }
  }
  assert_true(found, msg="PDF Type3 fallback warning")
}

///|
test "PDF bare CFF fonts embed as OpenType" {
  let cff = b"\x01\x00\x04\x01\x00\x01\x01\x01\x05Test\x00\x01\x01\x01\x07\x1d\x00\x00\x00\x1c\x11\x00\x00\x00\x00\x00\x01\x01\x01\x02\x0e"
  let data = pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>",
    pdf_test_stream("", b"BT /F1 12 Tf 10 10 Td (A) Tj ET"),
    b"<< /Type /Font /Subtype /Type1 /BaseFont /Minimal /FirstChar 65 /LastChar 65 /Widths [500] /Encoding /WinAnsiEncoding /FontDescriptor 6 0 R >>",
    b"<< /Type /FontDescriptor /FontName /Minimal /Flags 4 /FontBBox [0 0 1000 1000] /ItalicAngle 0 /Ascent 800 /Descent -200 /CapHeight 700 /StemV 80 /FontFile3 7 0 R >>",
    pdf_test_stream("/Subtype /Type1C", cff),
  ])
  let (document, warnings) = pdf_graphics_document_result(
    data,
    no_text_index=true,
  )
  let split = @core.single_to_split(document)
  let manifest = @core.parse_manifest(@utf8.decode(split.manifest))
  let body_hash = manifest.views[0].pages[0].layers[0].object
  let resources = @core.decode_object_resources(
    @core.open_single(document).part(body_hash),
  )
  let mut embedded = false
  for font in resources.fonts {
    if font.hash is Some(_) {
      embedded = true
    }
  }
  assert_true(embedded, msg="PDF CFF embedded font")
  let mut fallback = false
  for warning in warnings {
    if warning.contains("system font") {
      fallback = true
    }
  }
  assert_false(fallback, msg="PDF CFF fallback")
}

///|
// Checks that the image op is wrapped in a local Y flip about the unit square
// and returns the index of the Image command.
fn pdf_test_image_flip_wrapper(
  commands : Array[@render.Command],
) -> Int32 raise {
  let mut image = -1
  for i, command in commands {
    match command {
      @render.Image(_, _, _, _, _) => if image < 0 { image = i }
      _ => ()
    }
  }
  guard image >= 2 else { fail("PDF image command is missing") }
  guard image + 1 < commands.length() else {
    fail("PDF image wrapper is truncated")
  }
  let smoothed = image >= 3 &&
    (match commands[image - 1] {
      @render.Smoothing(false, 0) => true
      _ => false
    })
  let save_index = if smoothed { image - 3 } else { image - 2 }
  guard commands[save_index] is @render.Save else {
    fail("PDF image wrapper is missing Save")
  }
  let (a, b, c, d, e, f) = match commands[save_index + 1] {
    @render.Transform(a, b, c, d, e, f) => (a, b, c, d, e, f)
    _ => fail("PDF image wrapper is missing Transform")
  }
  assert_eq(
    (a, b, c, d, e, f),
    (1.0, 0.0, 0.0, -1.0, 0.0, 1.0),
    msg="PDF image local Y flip",
  )
  guard commands[image + 1] is @render.Restore else {
    fail("PDF image wrapper is missing Restore")
  }
  match commands[image] {
    @render.Image(_, x, y, width, height) =>
      assert_eq(
        (x, y, width, height),
        (0.0, 0.0, 1.0, 1.0),
        msg="PDF image unit square",
      )
    _ => fail("PDF image command")
  }
  image
}

///|
// Checks that the first path fill after the image is emitted outside the local
// flip wrapper.
fn pdf_test_fill_after_image(
  commands : Array[@render.Command],
  image : Int32,
) -> Unit raise {
  let mut fill = -1
  for i, command in commands {
    if i > image + 1 {
      match command {
        @render.FillRect(_, _, _, _) | @render.FillPath(_, _) =>
          if fill < 0 {
            fill = i
          }
        _ => ()
      }
    }
  }
  guard fill > image + 1 else {
    fail("PDF path fill is missing after the image wrapper")
  }
}

///|
test "PDF Flate RGB image is flipped into page orientation" {
  let document = pdf_graphics_document(
    pdf_xobject_test_document(
      b"q 200 0 0 200 0 0 cm /Im1 Do Q\n0 0 40 40 re f",
      "/Type /XObject /Subtype /Image /Width 2 /Height 2 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode",
      @zlib.compress(b"\xff\x00\x00\xff\x00\x00\x00\x00\xff\x00\x00\xff"[:]),
    ),
    no_text_index=true,
  )
  let commands = pdf_test_body_commands(document)
  guard commands[0] is @render.Transform(a, b, c, d, e, f) else {
    fail("PDF page transform is missing")
  }
  assert_eq(
    (a, b, c, d, e, f),
    (1.0, 0.0, 0.0, -1.0, 0.0, 200.0),
    msg="PDF page Y flip",
  )
  let image = pdf_test_image_flip_wrapper(commands)
  pdf_test_fill_after_image(commands, image)
}

///|
test "PDF image formats keep the local Y flip" {
  let inline_flate = pdf_graphics_document(
    pdf_inline_test_document(
      pdf_inline_content(
        "/W 2 /H 2 /CS /RGB /BPC 8 /F /FlateDecode",
        @zlib.compress(b"\xff\x00\x00\xff\x00\x00\x00\x00\xff\x00\x00\xff"[:]),
      ),
    ),
    no_text_index=true,
  )
  let inline_mask = pdf_graphics_document(
    pdf_inline_test_document(
      pdf_inline_mask_content(
        "/W 8 /H 1 /IM true /BPC 1 /F /FlateDecode",
        @zlib.compress(b"\x00"[:]),
      ),
    ),
    no_text_index=true,
  )
  let xobject_mask = pdf_graphics_document(
    pdf_xobject_test_document(
      b"q 1 0 0 rg 100 0 0 100 10 20 cm /Im1 Do Q",
      "/Type /XObject /Subtype /Image /ImageMask true /Width 8 /Height 1 /BitsPerComponent 1 /Filter /FlateDecode",
      @zlib.compress(b"\x00"[:]),
    ),
    no_text_index=true,
  )
  let jpeg = pdf_graphics_document(
    pdf_xobject_test_document(
      b"q 100 0 0 100 10 20 cm /Im1 Do Q", "/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode",
      b"\xff\xd8\xff\xd9",
    ),
    no_text_index=true,
  )
  for document in [inline_flate, inline_mask, xobject_mask, jpeg] {
    ignore(pdf_test_image_flip_wrapper(pdf_test_body_commands(document)))
  }
}

///|
test "PDF image flip is undone when the state limit suppresses save" {
  let graphics = PdfGraphics::new(
    200.0,
    200.0,
    (1.0, 0.0, 0.0, -1.0, 0.0, 200.0),
  )
  for _ in 0..<1024 {
    graphics.save()
  }
  assert_eq(graphics.stack.length(), 1024, msg="PDF state limit setup")
  assert_eq(graphics.unsaved, 0, msg="PDF state limit setup")
  let before = graphics.state.matrix
  let unsaved = graphics.unsaved
  graphics.emit_image(b"\xff\xd8\xff\xd9")
  assert_eq(graphics.unsaved, unsaved, msg="PDF suppressed image save")
  assert_eq(
    graphics.stack.length(),
    1024,
    msg="PDF suppressed image must not grow the state stack",
  )
  assert_eq(
    graphics.state.matrix,
    before,
    msg="PDF suppressed image must restore the caller CTM",
  )
  let resources = @core.decode_object_resources(graphics.object.encode())
  let commands = @render.compile_object(resources.object)
  let mut image = -1
  for i, command in commands {
    match command {
      @render.Image(_, _, _, _, _) => image = i
      _ => ()
    }
  }
  guard image >= 1 else { fail("PDF suppressed image command is missing") }
  guard image + 1 < commands.length() else {
    fail("PDF suppressed image wrapper is truncated")
  }
  guard commands[image - 1] is @render.Transform(a, b, c, d, e, f) else {
    fail("PDF suppressed image is missing the local Y flip")
  }
  assert_eq(
    (a, b, c, d, e, f),
    (1.0, 0.0, 0.0, -1.0, 0.0, 1.0),
    msg="PDF suppressed image local Y flip",
  )
  guard commands[image + 1] is @render.Transform(a, b, c, d, e, f) else {
    fail("PDF suppressed image leaves an unmatched local Y flip")
  }
  assert_eq(
    (a, b, c, d, e, f),
    (1.0, 0.0, 0.0, -1.0, 0.0, 1.0),
    msg="PDF suppressed image inverse Y flip",
  )
  assert_eq(
    image + 2,
    commands.length(),
    msg="PDF suppressed image trailing commands",
  )
}

///|
fn pdf_rotated_image_test_document(rotate : Int32) -> Bytes {
  let rotation = if rotate == 0 { "" } else { " /Rotate \{rotate}" }
  pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    @utf8.encode(
      "<< /Type /Page /Parent 2 0 R" +
      rotation +
      " /Resources << /XObject << /Im1 5 0 R >> >> /Contents 4 0 R >>",
    ),
    pdf_test_stream("", b"q 200 0 0 200 0 0 cm /Im1 Do Q"),
    pdf_test_stream(
      "/Type /XObject /Subtype /Image /Width 2 /Height 2 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode",
      @zlib.compress(b"\xff\x00\x00\xff\x00\x00\x00\x00\xff\x00\x00\xff"[:]),
    ),
  ])
}

///|
test "PDF image flip stays local under page rotation" {
  let cases : Array[(Int32, (Double, Double, Double, Double, Double, Double))] = [
    (0, (1.0, 0.0, 0.0, -1.0, 0.0, 200.0)),
    (90, (0.0, 1.0, 1.0, 0.0, 0.0, 0.0)),
    (180, (-1.0, 0.0, 0.0, 1.0, 200.0, 0.0)),
    (270, (0.0, -1.0, -1.0, 0.0, 200.0, 200.0)),
  ]
  for (rotate, expected) in cases {
    let document = pdf_graphics_document(
      pdf_rotated_image_test_document(rotate),
      no_text_index=true,
    )
    let commands = pdf_test_body_commands(document)
    guard commands[0] is @render.Transform(a, b, c, d, e, f) else {
      fail("PDF rotated page transform is missing")
    }
    assert_eq(
      (a, b, c, d, e, f),
      expected,
      msg="PDF rotated page transform \{rotate}",
    )
    ignore(pdf_test_image_flip_wrapper(commands))
  }
}

///|
test "PDF RGB colour-key alpha masks the keyed colour" {
  let rgb = Bytes::from_array([
    0, 0, 0,
    255, 0, 0,
    0, 255, 0,
  ])
  let alpha = pdf_color_key_alpha_rgb(
    3, 1, PdfRGB, rgb, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
  ) catch {
    _ => b""
  }
  let values = alpha.to_array()
  assert_eq(values[0].to_int(), 0)
  assert_eq(values[1].to_int(), 255)
  assert_eq(values[2].to_int(), 255)
  let rgba = pdf_rgb_to_rgba(rgb) catch { _ => b"" }
  assert_eq(rgba.length(), 12)
}
