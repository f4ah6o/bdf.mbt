///|
/// Options for writing a BDF document as a PDF.
pub(all) struct PdfOptions {
  views : Array[String]
  tagged : Bool
  compress : Bool
  /// Optional PDF/A-2 conformance level: "", "2b", "2u", or "2a".
  pdfa : String
  /// A font program (TrueType or OpenType) that draws the text whose own font
  /// the document does not carry, such as the text a form fill writes. The
  /// writer embeds a subset of it, so Japanese and the lines of a form keep
  /// their characters instead of becoming "?".
  fallback_font : Bytes?
}

///|
pub fn PdfOptions::new() -> PdfOptions {
  { views: [], tagged: false, compress: false, pdfa: "", fallback_font: None }
}

///|
pub(all) struct PdfResult {
  bytes : Bytes
  pages : Int32
  fonts : Int32
  warnings : Array[String]
}

///|
priv struct PageInfo {
  page_ref : Int32
  content_ref : Int32
  annots : Array[Int32]
  width : Double
  height : Double
}

///|
fn has(array : Array[String], value : String) -> Bool {
  for item in array {
    if item == value {
      return true
    }
  }
  false
}

///|
fn selected_views(
  document : @core.Document,
  options : PdfOptions,
) -> Array[@core.View] {
  let views : Array[@core.View] = []
  for view in document.manifest.views {
    if options.views.length() == 0 || has(options.views, view.id) {
      views.push(view)
    }
  }
  views
}

///|
fn num(value : Double) -> String {
  if value.abs() < 0.000001 {
    "0"
  } else {
    value.to_string()
  }
}

///|
fn hex_digit(value : Int32) -> Char {
  if value < 10 {
    (48 + value).unsafe_to_char()
  } else {
    (55 + value).unsafe_to_char()
  }
}

///|
fn pdf_string(text : String) -> String {
  let out = StringBuilder()
  out.write_string("<FEFF")
  for ch in text {
    // Share the existing UTF-16BE code-unit encoder used by ToUnicode maps.
    // Keep the historical BOM/hex representation for ASCII and BMP strings.
    out.write_string(unicode_hex(ch.to_int()))
  }
  out.write_string(">")
  out.to_string()
}

///|
/// A string of the metadata of a document: the converters of forms write
/// theirs at the top of the metadata, the ones of documents under "dc".
fn meta_string(meta : Json, key : String) -> String {
  match (if meta is Object(obj) { obj.get(key) } else { None }) {
    Some(Json::String(text)) => text
    _ => metadata_string(meta, key)
  }
}

///|
fn metadata_string(meta : Json, key : String) -> String {
  let dc = match (if meta is Object(obj) { obj.get("dc") } else { None }) {
    Some(value) => value
    None => return ""
  }
  match (if dc is Object(obj) { obj.get(key) } else { None }) {
    Some(Json::String(text)) => text
    Some(Json::Array(items)) => {
      for item in items {
        match item {
          Json::String(text) => return text
          _ => ()
        }
      }
      ""
    }
    _ => ""
  }
}

fn xmp_escape(text : String) -> String {
  let out = StringBuilder()
  for ch in text {
    match ch {
      '&' => out.write_string("&amp;")
      '<' => out.write_string("&lt;")
      '>' => out.write_string("&gt;")
      '"' => out.write_string("&quot;")
      '\'' => out.write_string("&apos;")
      _ => out.write_char(ch)
    }
  }
  out.to_string()
}

///|
fn pdfa_xmp_metadata(
  conformance : String,
  title : String,
  author : String,
) -> Bytes {
  let xml = StringBuilder()
  xml.write_string("<?xpacket begin=\"\u{feff}\" id=\"W5M0MpCehiHzreSzNTczkc9d\"?>\n")
  xml.write_string("<x:xmpmeta xmlns:x=\"adobe:ns:meta/\">\n")
  xml.write_string("<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">\n")
  xml.write_string("<rdf:Description rdf:about=\"\" xmlns:pdfaid=\"http://www.aiim.org/pdfa/ns/id/\">\n")
  xml.write_string("<pdfaid:part>2</pdfaid:part>\n")
  xml.write_string("<pdfaid:conformance>" + conformance + "</pdfaid:conformance>\n")
  xml.write_string("</rdf:Description>\n")
  xml.write_string("<rdf:Description rdf:about=\"\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:pdf=\"http://ns.adobe.com/pdf/1.3/\" xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\">\n")
  xml.write_string("<pdf:Producer>bdf.mbt</pdf:Producer>\n")
  xml.write_string("<xmp:CreatorTool>bdf.mbt</xmp:CreatorTool>\n")
  if title != "" {
    xml.write_string("<dc:title><rdf:Alt><rdf:li xml:lang=\"x-default\">" + xmp_escape(title) + "</rdf:li></rdf:Alt></dc:title>\n")
  }
  if author != "" {
    xml.write_string("<dc:creator><rdf:Seq><rdf:li>" + xmp_escape(author) + "</rdf:li></rdf:Seq></dc:creator>\n")
  }
  xml.write_string("</rdf:Description>\n")
  xml.write_string("</rdf:RDF>\n")
  xml.write_string("</x:xmpmeta>\n")
  xml.write_string("<?xpacket end=\"w\"?>")
  @utf8.encode(xml.to_string())
}

///|
fn icc_be32(out : Array[Byte], value : UInt) -> Unit {
  out.push(((value >> 24) & 0xffU).to_byte())
  out.push(((value >> 16) & 0xffU).to_byte())
  out.push(((value >> 8) & 0xffU).to_byte())
  out.push((value & 0xffU).to_byte())
}

///|
fn icc_fourcc(out : Array[Byte], s : String) -> Unit {
  for b in @utf8.encode(s) {
    out.push(b)
  }
}

///|
/// Minimal valid ICC v2.1 sRGB display profile for PDF/A OutputIntent.
fn pdfa_srgb_icc_profile() -> Bytes {
  // 128-byte header + tag count (4) + 9 tags * 12 (108) = 240 bytes table
  // Tags: desc, wtpt, rXYZ, gXYZ, bXYZ, rTRC, gTRC, bTRC, cprt
  // Tag data starts at offset 240:
  //   desc: 96 bytes (240..336)
  //   wtpt: 20 bytes (336..356)
  //   rXYZ: 20 bytes (356..376)
  //   gXYZ: 20 bytes (376..396)
  //   bXYZ: 20 bytes (396..416)
  //   TRC (shared for r/g/b): 14 bytes padded to 16 (416..432)
  //   cprt: 20 bytes (432..452)
  let total_size = 452U
  let out : Array[Byte] = []
  // Header (128 bytes)
  icc_be32(out, total_size) // Profile size
  icc_be32(out, 0U) // Preferred CMM
  icc_be32(out, 0x02100000U) // Version 2.1.0
  icc_fourcc(out, "mntr") // Device class: Display
  icc_fourcc(out, "RGB ") // Color space: RGB
  icc_fourcc(out, "XYZ ") // PCS: XYZ
  // Date/time: 2026-01-01 00:00:00
  out.push(b'\x07')
  out.push(b'\xea')
  out.push(b'\x00')
  out.push(b'\x01')
  out.push(b'\x00')
  out.push(b'\x01')
  for _ in 0..<6 {
    out.push(b'\x00')
  }
  icc_fourcc(out, "acsp") // Signature
  for _ in 0..<28 {
    out.push(b'\x00')
  }
  // D50 illuminant (0.9642, 1.0000, 0.8249) in s15Fixed16
  icc_be32(out, 0x0000f6d6U)
  icc_be32(out, 0x00010000U)
  icc_be32(out, 0x0000d32dU)
  // Pad rest of 128-byte header
  while out.length() < 128 {
    out.push(b'\x00')
  }
  // Tag table: 9 tags
  icc_be32(out, 9U)
  let tags : Array[(String, UInt, UInt)] = [
    ("desc", 240U, 96U),
    ("wtpt", 336U, 20U),
    ("rXYZ", 356U, 20U),
    ("gXYZ", 376U, 20U),
    ("bXYZ", 396U, 20U),
    ("rTRC", 416U, 14U),
    ("gTRC", 416U, 14U),
    ("bTRC", 416U, 14U),
    ("cprt", 432U, 20U),
  ]
  for tag in tags {
    icc_fourcc(out, tag.0)
    icc_be32(out, tag.1)
    icc_be32(out, tag.2)
  }
  // desc (96 bytes at 240)
  icc_fourcc(out, "desc")
  icc_be32(out, 0U)
  icc_be32(out, 5U) // "sRGB\0"
  for b in @utf8.encode("sRGB") {
    out.push(b)
  }
  out.push(b'\x00')
  while out.length() < 336 {
    out.push(b'\x00')
  }
  // wtpt D65 (20 bytes at 336)
  icc_fourcc(out, "XYZ ")
  icc_be32(out, 0U)
  icc_be32(out, 0x0000f351U)
  icc_be32(out, 0x00010000U)
  icc_be32(out, 0x000116ccU)
  // rXYZ (20 bytes at 356)
  icc_fourcc(out, "XYZ ")
  icc_be32(out, 0U)
  icc_be32(out, 0x00006fa2U)
  icc_be32(out, 0x000038f5U)
  icc_be32(out, 0x00000390U)
  // gXYZ (20 bytes at 376)
  icc_fourcc(out, "XYZ ")
  icc_be32(out, 0U)
  icc_be32(out, 0x00006299U)
  icc_be32(out, 0x0000b785U)
  icc_be32(out, 0x000018daU)
  // bXYZ (20 bytes at 396)
  icc_fourcc(out, "XYZ ")
  icc_be32(out, 0U)
  icc_be32(out, 0x000024a0U)
  icc_be32(out, 0x00000f84U)
  icc_be32(out, 0x0000b6cfU)
  // TRC curve gamma 2.2 (14 bytes + 2 pad at 416)
  icc_fourcc(out, "curv")
  icc_be32(out, 0U)
  icc_be32(out, 1U)
  out.push(b'\x02')
  out.push(b'\x33')
  out.push(b'\x00')
  out.push(b'\x00')
  // cprt (20 bytes at 432)
  icc_fourcc(out, "text")
  icc_be32(out, 0U)
  for b in @utf8.encode("CC0 / sRGB") {
    out.push(b)
  }
  while out.length() < 452 {
    out.push(b'\x00')
  }
  Bytes::from_array(out)
}

///|
/// Write an opened BDF document as a PDF.
pub fn write_document(
  document : @core.Document,
  options : PdfOptions,
) -> PdfResult raise {
  let views = selected_views(document, options)
  let warnings : Array[String] = []
  let pdfa_conformance = match options.pdfa.to_lower() {
    "" => ""
    "2b" | "pdf/a-2b" => "B"
    "2u" | "pdf/a-2u" => "U"
    "2a" | "pdf/a-2a" => "A"
    other => {
      warnings.push("unsupported PDF/A level: " + other)
      ""
    }
  }
  let is_pdfa = pdfa_conformance != ""
  let is_tagged = options.tagged || pdfa_conformance == "A"
  let writer = PdfWriter::new()
  let resources = PdfResources::new(writer)
  let _std = resources.standard_font()
  // The characters of the text that the fallback font has to draw: the
  // writer embeds only their glyphs, so a page of Japanese text adds a few
  // kilobytes rather than the whole font.
  let fallback_codes : Array[Int32] = []
  match options.fallback_font {
    Some(_) => {
      let seen : Map[Int32, Bool] = Map([])
      for view in views {
        for page in view.pages {
          for layer in page.layers {
            let layer_resources = @core.decode_object_resources(
              document.part(layer.object),
            ) catch {
              _ => continue
            }
            collect_text_codepoints(
              document,
              layer_resources,
              0,
              seen,
              fallback_codes,
            )
          }
        }
      }
    }
    None => ()
  }
  match resources.prepare_fallback(options.fallback_font, fallback_codes) {
    Some(warning) => warnings.push(warning)
    None => ()
  }
  // The text of a form sits on a grid of fixed cells: its runs are drawn as
  // wide as the cells they fill, so that the columns and the lines meet.
  let meta = match (if @core.manifest_json(document.data) is Object(obj) { obj.get("meta") } else { None }) {
    Some(value) => value
    None => Json::empty_object()
  }
  let grid_text = meta_string(meta, "source") == "text"
  let ambiguous = match (if meta is Object(obj) { obj.get("ambiguousWide") } else { None }) {
    Some(Json::True) => true
    _ => false
  }
  let pages_ref = writer.reserve()
  let page_infos : Array[PageInfo] = []
  for view in views {
    if view.pages.length() == 0 {
      warnings.push("view " + view.id + " has no pages")
      continue
    }
    for page in view.pages {
      let width = if page.width > 0.0 { page.width } else { 612.0 }
      let height = if page.height > 0.0 { page.height } else { 792.0 }
      let content = page_content(
        document,
        resources,
        page,
        height,
        grid_text,
        ambiguous,
      )
      for warning in content.warnings {
        warnings.push(warning)
      }
      let stream_text = if is_tagged {
        "/P << /MCID 0 >> BDC\n" + content.stream + "\nEMC\n"
      } else {
        content.stream
      }
      let content_ref = writer.add_stream("", @utf8.encode(stream_text))
      let page_ref = writer.reserve()
      page_infos.push({
        page_ref,
        content_ref,
        annots: content.annots,
        width,
        height,
      })
    }
  }
  let resource_dict = resources.finish()
  for warning in resources.font_warnings {
    warnings.push(warning)
  }
  let missing = resources.missing_text()
  if missing != "" {
    warnings.push("the fallback font has no glyph for: " + missing)
  }
  let missing_standard = resources.missing_standard_text()
  if missing_standard != "" {
    warnings.push(
      "text without a font of its own is drawn with the PDF standard font, which has no glyph for: " +
      missing_standard,
    )
  }
  for page_index, info in page_infos {
    let mut annotations = ""
    if info.annots.length() > 0 {
      let refs = StringBuilder()
      for index, id in info.annots {
        if index > 0 {
          refs.write_string(" ")
        }
        refs.write_string(id.to_string())
        refs.write_string(" 0 R")
      }
      annotations = " /Annots [" + refs.to_string() + "]"
    }
    let struct_parents = if is_tagged {
      " /StructParents " + page_index.to_string()
    } else {
      ""
    }
    writer.set_string(
      info.page_ref,
      "<< /Type /Page /Parent " +
      pages_ref.to_string() +
      " 0 R /MediaBox [0 0 " +
      num(info.width) +
      " " +
      num(info.height) +
      "] /Resources " +
      resource_dict +
      " /Contents " +
      info.content_ref.to_string() +
      " 0 R" +
      struct_parents +
      annotations +
      " >>",
    )
  }
  let kids = StringBuilder()
  for index, info in page_infos {
    if index > 0 {
      kids.write_string(" ")
    }
    kids.write_string(info.page_ref.to_string())
    kids.write_string(" 0 R")
  }
  writer.set_string(
    pages_ref,
    "<< /Type /Pages /Kids [" +
    kids.to_string() +
    "] /Count " +
    page_infos.length().to_string() +
    " >>",
  )
  let title = metadata_string(meta, "title")
  let author = metadata_string(meta, "creator")
  let mut catalog_extra = ""
  if is_tagged {
    let struct_root_ref = writer.reserve()
    let doc_elem_ref = writer.reserve()
    let p_refs : Array[Int32] = []
    let parent_nums = StringBuilder()
    for page_index, info in page_infos {
      let p_ref = writer.add_string(
        "<< /Type /StructElem /S /P /P " +
        doc_elem_ref.to_string() +
        " 0 R /Pg " +
        info.page_ref.to_string() +
        " 0 R /K 0 >>",
      )
      p_refs.push(p_ref)
      if page_index > 0 {
        parent_nums.write_string(" ")
      }
      parent_nums.write_string(
        page_index.to_string() + " [" + p_ref.to_string() + " 0 R]",
      )
    }
    let doc_kids = StringBuilder()
    for index, p_ref in p_refs {
      if index > 0 {
        doc_kids.write_string(" ")
      }
      doc_kids.write_string(p_ref.to_string() + " 0 R")
    }
    writer.set_string(
      doc_elem_ref,
      "<< /Type /StructElem /S /Document /P " +
      struct_root_ref.to_string() +
      " 0 R /K [" +
      doc_kids.to_string() +
      "] >>",
    )
    let parent_tree_ref = writer.add_string(
      "<< /Nums [" + parent_nums.to_string() + "] >>",
    )
    writer.set_string(
      struct_root_ref,
      "<< /Type /StructTreeRoot /K [" +
      doc_elem_ref.to_string() +
      " 0 R] /ParentTree " +
      parent_tree_ref.to_string() +
      " 0 R /ParentTreeNextKey " +
      page_infos.length().to_string() +
      " >>",
    )
    catalog_extra = catalog_extra +
      " /StructTreeRoot " +
      struct_root_ref.to_string() +
      " 0 R /MarkInfo << /Marked true >> /Lang (ja) /ViewerPreferences << /DisplayDocTitle true >>"
  }
  if is_pdfa {
    let xmp_ref = writer.add_stream(
      "/Type /Metadata /Subtype /XML",
      pdfa_xmp_metadata(pdfa_conformance, title, author),
    )
    let icc_ref = writer.add_stream("/N 3", pdfa_srgb_icc_profile())
    catalog_extra = catalog_extra +
      " /Metadata " +
      xmp_ref.to_string() +
      " 0 R /OutputIntents [<< /Type /OutputIntent /S /GTS_PDFA1 /OutputConditionIdentifier (sRGB) /RegistryName (http://www.color.org) /Info (sRGB IEC61966-2.1) /DestOutputProfile " +
      icc_ref.to_string() +
      " 0 R >>]"
  }
  let catalog = writer.add_string(
    "<< /Type /Catalog /Pages " +
    pages_ref.to_string() +
    " 0 R" +
    catalog_extra +
    " >>",
  )
  let mut info = "<< /Producer " + pdf_string(if is_pdfa { "bdf.mbt" } else { "bdf.mbt demo" })
  if title != "" {
    info = info + " /Title " + pdf_string(title)
  }
  if author != "" {
    info = info + " /Author " + pdf_string(author)
  }
  info = info + " >>"
  let info_ref = writer.add_string(info)
  let font_count = resources.fonts.length() +
    (if resources.std_ref is Some(_) { 1 } else { 0 })
  {
    bytes: writer.write(catalog, Some(info_ref), write_id=is_pdfa),
    pages: page_infos.length(),
    fonts: font_count,
    warnings,
  }
}

///|
/// Write a single-file BDF document as a PDF.
pub fn write_bytes(data : Bytes, options : PdfOptions) -> PdfResult raise {
  write_document(@core.open_single(data), options)
}
