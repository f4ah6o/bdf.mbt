///|
// Non-ASCII vectors independently checked against upstream a5e4d7a6
// vector/pdfbdf/writer.go text(), using Go unicode/utf16.Encode.
// ASCII intentionally retains this port's historical BOM/hex representation.
test "PDF strings preserve supplementary UTF-16BE pairs and legacy BMP bytes" {
  for pair in [
    ("", "<FEFF>"),
    ("A ()\\", "<FEFF0041002000280029005C>"),
    ("\u0000\t\n\r", "<FEFF00000009000A000D>"),
    ("日本語", "<FEFF65E5672C8A9E>"),
    ("\u{feff}\u{fffd}", "<FEFFFEFFFFFD>"),
    ("\u{ffff}", "<FEFFFFFF>"),
    ("\u{10000}", "<FEFFD800DC00>"),
    ("\u{10ffff}", "<FEFFDBFFDFFF>"),
    ("😀", "<FEFFD83DDE00>"),
    ("𝄞", "<FEFFD834DD1E>"),
    ("𠀀", "<FEFFD840DC00>"),
    ("A😀日𝄞Z", "<FEFF0041D83DDE0065E5D834DD1E005A>"),
  ] {
    assert_eq(pdf_string(pair.0), pair.1)
  }
}

///|
fn unicode_string_document() -> Bytes raise {
  let writer = @core.DocumentWriter::new(meta=Json::object({
    "dc": Json::object({
      "title": Json::string("日本😀𠀀"),
      "creator": Json::string("A𝄞\u{10000}\u{10ffff}"),
    }),
  }))
  let builder = @core.ObjectBuilder::new()
  builder.link(10.0F, 20.0F, 30.0F, 40.0F, "https://example.test/日本/😀")
  let hash = writer.add_part("obj", builder.encode())
  writer.add_view(Json::object({
    "id": Json::string("default"), "kind": Json::string("fixed"),
    "pages": Json::array([Json::object({
      "w": Json::number(100), "h": Json::number(100),
      "layers": Json::array([Json::object({"role":Json::string(""),"obj":Json::string(hash)})]),
    })]),
  }))
  writer.write_single()
}

///|
test "PDF Title Author and URI preserve supplementary text in actual output" {
  let result = write_bytes(unicode_string_document(), PdfOptions::new())
  let raw = result.bytes.to_string()
  assert_true(raw.contains("/Title <FEFF65E5672CD83DDE00D840DC00>"))
  assert_true(raw.contains("/Author <FEFF0041D834DD1ED800DC00DBFFDFFF>"))
  assert_true(raw.contains("/URI <FEFF00680074007400700073003A002F002F006500780061006D0070006C0065002E0074006500730074002F65E5672C002FD83DDE00>"))
  let imported = @pdf.convert(result.bytes)
  let doc = @core.open_single(imported.bdf)
  assert_eq(metadata_string(@core.manifest_json(doc.data).value("meta").unwrap_or(Json::empty_object()),"title"),"日本😀𠀀")
  assert_eq(metadata_string(@core.manifest_json(doc.data).value("meta").unwrap_or(Json::empty_object()),"creator"),"A𝄞\u{10000}\u{10ffff}")
  let links = []
  for part in doc.manifest.parts {
    if part.kind == "obj" {
      let resources = @core.decode_object_resources(doc.part(part.hash))
      for command in @render.compile_object(resources.object) {
        if command is Link(_,_,_,_,url) { links.push(url) }
      }
    }
  }
  assert_eq(links,["https://example.test/日本/😀"])
}

///|
test "PDF BMP code units retain the previous serialization including surrogates" {
  for code in 0..=0xffff {
    // Keep the legacy behavior even for an unsafe isolated surrogate Char;
    // this change is not a string-validation or normalization policy change.
    let text = code.unsafe_to_char().to_string()
    let expected = "<FEFF" + hex4(code) + ">"
    assert_eq(pdf_string(text), expected)
  }
}
