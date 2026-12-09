///|
fn sample_pdf_document(positioned~ : Bool = false) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let builder = @core.ObjectBuilder::new()
  let font = builder.add_font({
    hash: None,
    family: "Example",
    weight: 400,
    style: 0,
  })
  builder.font(font, 12.0F)
  if positioned {
    builder.fill_color(0U)
    builder.fill_text("AB", 20.0F, 40.0F, 60.0F)
    builder.text_drawing_only(true)
    builder.fill_color(0x000000ffU)
    builder.fill_text("A", 20.0F, 40.0F, 0.0F)
    builder.fill_text("B", 45.0F, 40.0F, 0.0F)
    builder.text_drawing_only(false)
  } else {
    builder.fill_text("Hello PDF", 20.0F, 40.0F, 60.0F)
  }
  let object_hash = writer.add_part("obj", builder.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("page1"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(200.0),
          "h": Json::number(200.0),
          "layers": Json::array([
            Json::object({
              "role": Json::string(""),
              "obj": Json::string(object_hash),
            }),
          ]),
        }),
      ]),
    }),
  )
  writer.write_single()
}

///|
test "pdf writes a readable one-page document" {
  let result = write_bytes(sample_pdf_document(), PdfOptions::new())
  assert_eq(result.pages, 1)
  assert_true(result.bytes.has_prefix(b"%PDF-1.7"))
  assert_true(result.bytes.to_string().contains("%%EOF"))
  assert_true(result.bytes.to_string().contains("1 0 0 -1 0 200 cm"))
  let parsed = @pdf.convert(result.bytes) catch {
    _ => {
      assert_true(false)
      return
    }
  }
  assert_eq(parsed.pages, 1)
}

///|
test "pdf keeps positioned glyphs visible and extracts their logical text" {
  let result = write_bytes(sample_pdf_document(positioned=true), PdfOptions::new())
  let pdf = @utf8.decode_lossy(result.bytes)
  assert_eq(result.warnings, [])
  assert_true(pdf.contains("/ca 0 /CA 0"))
  assert_true(pdf.contains("Tm\n(AB) Tj\nET\nQ"))
  assert_eq(pdf.split("/Span << /ActualText () >> BDC").count(), 3)
  assert_true(pdf.contains("Tm\n(B) Tj\nET\nEMC"))
}

///|
fn fontless_pdf_document(text : String) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let builder = @core.ObjectBuilder::new()
  builder.fill_text(text, 20.0F, 40.0F, 60.0F)
  let object_hash = writer.add_part("obj", builder.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("page1"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(200.0),
          "h": Json::number(200.0),
          "layers": Json::array([
            Json::object({
              "role": Json::string(""),
              "obj": Json::string(object_hash),
            }),
          ]),
        }),
      ]),
    }),
  )
  writer.write_single()
}

///|
/// The text of a run that the document gives no font of its own draws with
/// the PDF standard font, and a character beyond its codeset becomes a "?":
/// the writer warns about every such character instead of hiding the loss
/// behind a silent replacement. Text the standard font covers stays quiet.
test "pdf warns about the characters the standard font draws as ?" {
  let japanese = write_bytes(fontless_pdf_document("日本語"), PdfOptions::new())
  let mut warned = false
  for warning in japanese.warnings {
    if warning.starts_with(
        "text without a font of its own is drawn with the PDF standard font, which has no glyph for: 日本語",
      ) {
      warned = true
    }
  }
  assert_true(warned)
  // the "?" replaces the characters in the content stream
  assert_true(japanese.bytes.to_string().contains("(???"))
  // ASCII text the standard font covers draws without any warning;
  // spaces and mixed content are equally inside its codeset
  let ascii = write_bytes(fontless_pdf_document("Hello PDF"), PdfOptions::new())
  assert_eq(ascii.warnings.length(), 0)
  let mixed = write_bytes(fontless_pdf_document("A B"), PdfOptions::new())
  assert_eq(mixed.warnings.length(), 0)
  // the subset embedding of a real fallback font (the warnings-free path
  // for fontless Japanese text) is covered by the Node installed tests,
  // which pass the repository's OFL-licensed TrueType test fonts through
  // the public API
}

///|
/// The converters of forms write the source of a document at the top of its
/// metadata, the ones of documents under "dc": the writer reads both, so that
/// a filled text form is drawn on the cells of its grid.
test "pdf reads the source of a form from the top of the metadata" {
  let form = Json::object({
    "source": Json::string("text"),
    "ambiguousWide": Json::boolean(true),
  })
  assert_eq(meta_string(form, "source"), "text")
  assert_eq(meta_string(form, "ambiguousWide"), "")
  let document = Json::object({
    "dc": Json::object({ "title": Json::string("A document") }),
  })
  assert_eq(meta_string(document, "title"), "A document")
  assert_eq(meta_string(document, "source"), "")
  assert_eq(meta_string(Json::empty_object(), "source"), "")
}

///|
test "embedded font subtypes are PDF names for CFF and TrueType" {
  assert_eq(cid_font_subtype(true), "/CIDFontType0")
  assert_eq(cid_font_subtype(false), "/CIDFontType2")
}

///|
test "tagged PDF writes StructTreeRoot, MarkInfo, and marked content without warning" {
  let result = write_bytes(
    sample_pdf_document(),
    { ..PdfOptions::new(), tagged: true },
  )
  assert_eq(result.warnings.length(), 0)
  let text = @utf8.decode_lossy(result.bytes[:])
  assert_true(text.contains("/StructTreeRoot"), msg="missing StructTreeRoot")
  assert_true(text.contains("/MarkInfo << /Marked true >>"), msg="missing MarkInfo")
  assert_true(text.contains("/StructParents 0"), msg="missing StructParents")
  assert_true(text.contains("/P << /MCID 0 >> BDC"), msg="missing BDC")
}

///|
test "PDF/A-2b, 2u, and 2a write XMP metadata, sRGB OutputIntent, and trailer ID" {
  for pair in [("2b", "B", false), ("2u", "U", false), ("2a", "A", true)] {
    let (level, conf, expect_tagged) = pair
    let result = write_bytes(
      sample_pdf_document(),
      { ..PdfOptions::new(), pdfa: level },
    )
    assert_eq(result.warnings.length(), 0)
    let text = @utf8.decode_lossy(result.bytes[:])
    assert_true(text.contains("<pdfaid:part>2</pdfaid:part>"), msg=level)
    assert_true(
      text.contains("<pdfaid:conformance>" + conf + "</pdfaid:conformance>"),
      msg=level,
    )
    assert_true(text.contains("/OutputIntents"), msg=level)
    assert_true(text.contains("/GTS_PDFA1"), msg=level)
    assert_true(text.contains("/ID [<"), msg=level)
    assert_eq(text.contains("/StructTreeRoot"), expect_tagged)
  }
}

///|
test "PDF text scales horizontally via Tz when embedded font advance exceeds BDF advance" {
  let font_bytes = cff_pdf_fixture()
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let font = object.add_font({
    hash: None,
    family: "FallbackTest",
    weight: 400,
    style: 0,
  })
  object.font(font, 10.0F)
  // Two 1.0em glyphs = 20pt natural width; squeeze into 10pt advance -> 50 Tz
  object.fill_text("日本", 10.0F, 30.0F, 10.0F)
  // Same two glyphs with generous 25pt advance -> no Tz emitted
  object.fill_text("日本", 10.0F, 50.0F, 25.0F)
  let hash = writer.add_part("obj", object.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("page"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(200.0),
          "h": Json::number(200.0),
          "layers": Json::array([
            Json::object({
              "role": Json::string("body"),
              "obj": Json::string(hash),
            }),
          ]),
        }),
      ]),
    }),
  )
  let bdf = writer.write_single()
  let result = write_bytes(
    bdf,
    { ..PdfOptions::new(), fallback_font: Some(font_bytes) },
  )
  let pdf = @utf8.decode_lossy(result.bytes[:])
  let tz_lines : Array[String] = []
  for line in pdf.split("\n") {
    if line.has_suffix(" Tz") {
      tz_lines.push(line.to_owned())
    }
  }
  // Exactly one shrink + reset pair (the generous run emits no Tz).
  assert_eq(tz_lines.length(), 2)
  assert_true(tz_lines[0] != "100 Tz", msg=tz_lines[0])
  assert_eq(tz_lines[1], "100 Tz")
}
