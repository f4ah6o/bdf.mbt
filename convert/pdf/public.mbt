///|
pub suberror PdfError {
  PdfFailure(String)
}

///|
/// The converted document and the warnings collected while reading it.
pub(all) struct PdfResult {
  bdf : Bytes
  format : String
  pages : Int32
  summary : String
  warnings : Array[String]
  shared_prefixes : Int32
  shared_bytes : Int64
}

///|
/// Recognize a PDF header in the first KiB, as PDF readers do.
pub fn detect(data : Bytes) -> Bool {
  let limit = Int32::min(data.length(), 1024)
  let mut i = 0
  while i + 5 <= limit {
    if data[i:i + 5] == b"%PDF-"[:] {
      return true
    }
    i += 1
  }
  false
}

///|
/// Convert a PDF into a single-file BDF document. Unsupported content fails
/// with an explicit message instead of producing a partial page.
pub fn convert(
  data : Bytes,
  box~ : String = "crop",
  kind~ : String = "fixed",
  title~ : String = "",
  no_text_index~ : Bool = false,
  no_share_prefix~ : Bool = false,
  source~ : String = "pdf",
  password~ : String = "",
) -> PdfResult raise PdfError {
  let (bdf, warnings, shared_prefixes, shared_bytes) = pdf_graphics_document_full(
    data,
    box~,
    kind~,
    title~,
    no_text_index~,
    no_share_prefix~,
    source~,
    password~,
  ) catch {
    InvalidStream(message) => raise PdfFailure(message)
  }
  let pages = @core.open_single(bdf) catch {
    _ => raise PdfFailure("PDF document output is invalid")
  }
  let count = if pages.manifest.views.is_empty() {
    0
  } else {
    pages.manifest.views[0].pages.length()
  }
  pdf_result(bdf, count, warnings, shared_prefixes, shared_bytes)
}

///|
fn pdf_result(
  bdf : Bytes,
  count : Int32,
  warnings : Array[String],
  shared_prefixes : Int32,
  shared_bytes : Int64,
) -> PdfResult {
  {
    bdf,
    format: "pdf",
    pages: count,
    summary: "\{count} page(s), \{shared_prefixes} shared prefix(es) saving \{shared_bytes} bytes",
    warnings,
    shared_prefixes,
    shared_bytes,
  }
}

///|
/// Prepare the page tree and structure without interpreting page content.
pub fn open_session(
  data : Bytes,
  box~ : String = "crop",
  kind~ : String = "fixed",
  title~ : String = "",
  no_text_index~ : Bool = false,
  no_share_prefix~ : Bool = false,
  password~ : String = "",
) -> PdfSession raise PdfError {
  pdf_session(
    data,
    box~,
    kind~,
    title~,
    no_text_index~,
    no_share_prefix~,
    password~,
  ) catch {
    InvalidStream(message) => raise PdfFailure(message)
  }
}

///|
pub fn PdfSession::pages(self : PdfSession) -> Int32 {
  self.pages.length()
}

///|
/// Size every page without painting any layers.
pub fn PdfSession::outline(self : PdfSession) -> Bytes raise PdfError {
  let writer = @core.DocumentWriter::new(meta=self.meta)
  let pages = self.pages.map(page => {
    pdf_page_json(self.file.page_geometry(page, self.box), self.kind, [])
  })
  let view = self.view()
  self.set_view_pages(view, pages)
  writer.add_view(Json::object(view))
  writer.write_single() catch {
    _ => raise PdfFailure("PDF outline output failed")
  }
}

///|
/// Render one original page. New LIST semantics are committed by finish.
pub fn PdfSession::page(self : PdfSession, i : Int32) -> Bytes raise PdfError {
  guard i >= 0 && i < self.pages.length() else {
    raise PdfFailure("invalid PDF page index")
  }
  let (bytes, _, _, _) = self.assemble(
    [i],
    true,
    @render.TextExtractionBudget::new(),
  ) catch {
    InvalidStream(message) => raise PdfFailure(message)
  }
  bytes
}

///|
pub fn PdfSession::finish(self : PdfSession) -> PdfResult raise PdfError {
  let (bdf, warnings, shared_prefixes, shared_bytes) = self.assemble(
    Array::makei(self.pages.length(), i => i),
    false,
    @render.TextExtractionBudget::new(),
  ) catch {
    InvalidStream(message) => raise PdfFailure(message)
  }
  pdf_result(bdf, self.pages.length(), warnings, shared_prefixes, shared_bytes)
}
