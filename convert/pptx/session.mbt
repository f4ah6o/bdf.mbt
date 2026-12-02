///|
/// Holds the shared presentation resources and slides converted so far.
pub struct PptxSession {
  priv ooxml_package : @ooxml.OoxmlPackage
  priv presentation : PptxPresentation
  priv slides : Array[PptxSlide]
  priv link_pages : Map[String, Int32]
  priv writer : @core.DocumentWriter
  priv title : String?
  priv theme : Map[String, UInt32]
  priv theme_fonts : PptxThemeFonts
  priv theme_fills : Array[PptxXmlNode]
  priv theme_bg_fills : Array[PptxXmlNode]
  priv theme_lines : Array[PptxXmlNode]
  priv warnings : Array[String]
  priv warned : Map[String, Bool]
  priv fonts : @canvas.Fonts
  priv missing : Map[Int32, Bool]
  priv index_runs : Array[@core.IndexRun]
  priv index_budget : @render.TextExtractionBudget
  priv cache : PptxRenderCache
  priv rendered : Array[PptxRenderedPage]
  priv mut failed : Bool
}

///|
/// Read the presentation, slide selection and shared theme without rendering slides.
pub fn open_session(
  data : Bytes,
  title~ : String = "",
  pages~ : String = "",
  db~ : @fontdb.Database? = None,
) -> PptxSession raise {
  let (pkg, presentation) = try {
    let pkg = @ooxml.open_ooxml(data)
    (pkg, pptx_presentation(pkg))
  } catch {
    InvalidPptx(message) => raise PptxInvalid(message)
    error => raise PptxInvalid(error.to_string())
  }
  let meta : Map[String, Json] = {
    "source": Json::string("pptx"),
    "generator": Json::string("bdf-go/0.1"),
  }
  let core = pkg.core_properties()
  let dc : Map[String, Json] = Map([])
  let put = (key : String, values : Array[String]) => {
    if values.is_empty() {
      return
    }
    if key == "subject" {
      dc[key] = Json::array(values.map(Json::string))
    } else {
      dc[key] = Json::string(values[0])
    }
  }
  put("title", core.title)
  put("creator", core.creator)
  put("subject", core.subject)
  put("description", core.description)
  put("identifier", core.identifier)
  put("language", core.language)
  put("created", core.created)
  put("modified", core.modified)
  if core.language.is_empty() {
    let language = pptx_default_language(presentation)
    if language != "" {
      put("language", [language])
    }
  }
  if title != "" {
    dc["title"] = Json::string(title)
  }
  if !dc.is_empty() {
    meta["dc"] = Json::object(dc)
  }
  let writer = @core.DocumentWriter::new(meta=Json::object(meta))
  let theme = pptx_theme_colors(pkg)
  let theme_fonts = pptx_theme_fonts(pkg)
  let (theme_fills, theme_bg_fills, theme_lines) = pptx_theme_style_lists(pkg)
  let warnings : Array[String] = []
  let warned : Map[String, Bool] = Map([])
  let fonts = @canvas.Fonts::new(db)
  let has_fonts = fonts.has_fonts()
  let missing : Map[Int32, Bool] = Map([])
  if !has_fonts {
    warnings.push(
      "no fonts found; text is laid out with estimated metrics and not embedded",
    )
  }
  let mut visible_count = 0L
  for slide in presentation.slides {
    if !slide.hidden {
      visible_count += 1L
    }
  }
  let selected = if pages == "" {
    None
  } else {
    let spans = @convert.parse_pages(pages) catch { _ => None }
    @convert.page_numbers(spans, visible_count)
  }
  // The link map must be complete before rendering the first page.
  let link_pages : Map[String, Int32] = Map([])
  let mut link_visible = 0L
  let slides : Array[PptxSlide] = []
  for slide in presentation.slides {
    if slide.hidden {
      continue
    }
    link_visible += 1L
    if selected is Some(values) && !values.contains(link_visible) {
      continue
    }
    slides.push(slide)
    link_pages[slide.part] = slides.length()
  }
  let title = if title == "" { core.title.get(0) } else { Some(title) }
  {
    ooxml_package: pkg,
    presentation,
    slides,
    link_pages,
    writer,
    title,
    theme,
    theme_fonts,
    theme_fills,
    theme_bg_fills,
    theme_lines,
    warnings,
    warned,
    fonts,
    missing,
    index_runs: [],
    index_budget: @render.TextExtractionBudget::new(),
    cache: pptx_new_render_cache(),
    rendered: [],
    failed: false,
  }
}

///|
/// Number of selected visible slides.
pub fn PptxSession::pages(self : PptxSession) -> Int32 {
  self.slides.length()
}

///|
fn PptxSession::view(
  self : PptxSession,
  pages : Array[Json],
) -> Map[String, Json] {
  let view : Map[String, Json] = {
    "id": Json::string("slides"),
    "kind": Json::string("fixed"),
    "pages": Json::array(pages),
  }
  if self.title is Some(title) {
    view["title"] = Json::string(title)
  }
  view
}

///|
fn PptxSession::blank_page(self : PptxSession, layers : Array[Json]) -> Json {
  let { width, height, .. } = self.presentation
  Json::object({
    "w": Json::number(width, repr=width.to_string()),
    "h": Json::number(height, repr=height.to_string()),
    "layers": Json::array(layers),
  })
}

///|
/// An outline with dimensions for each selected slide and no rendered parts.
pub fn PptxSession::outline(self : PptxSession) -> Bytes raise {
  let writer = @core.DocumentWriter::new(meta=self.writer.meta)
  let pages = Array::makei(self.pages(), _ => self.blank_page([]))
  writer.add_view(Json::object(self.view(pages)))
  writer.write_single()
}

///|
fn PptxSession::render_through(self : PptxSession, index : Int32) -> Unit raise {
  guard !self.failed else { raise PptxInvalid("PowerPoint session failed") }
  // A failed slide can have registered parts and warnings before raising.
  errdefer {
    self.failed = true
  }
  // Rendering in presentation order keeps layer reuse, part insertion, warning
  // order and the document-wide text-index budget independent of request order.
  for page_index in self.rendered.length()..<=index {
    let slide = self.slides[page_index]
    let root = pptx_read_xml(self.ooxml_package, slide.part)
    self.rendered.push(
      pptx_render_page(
        self.ooxml_package,
        self.writer,
        self.theme,
        self.theme_fonts,
        self.theme_fills,
        self.theme_bg_fills,
        self.theme_lines,
        self.presentation.default_text_style,
        slide.part,
        root,
        self.presentation.width,
        self.presentation.height,
        page_index,
        self.link_pages,
        self.pages(),
        self.index_runs,
        self.index_budget,
        self.cache,
        self.warnings,
        self.warned,
        self.fonts,
        self.missing,
      ),
    )
  }
}

///|
/// Convert through the requested zero-based slide and return its preview.
pub fn PptxSession::page(self : PptxSession, index : Int32) -> Bytes raise {
  guard index >= 0 && index < self.pages() else {
    raise PptxInvalid("invalid PowerPoint slide index")
  }
  self.render_through(index)
  let slide = self.rendered[index]
  self.writer.write_preview(
    Json::object(self.view([slide.page])),
    slide.objects,
    table_refs=object => {
      let ids = []
      for command in @render.compile_object(object) {
        if command is @render.Mark(kind, id) && kind == @core.MARK_DATA.to_int() {
          ids.push(id)
        }
      }
      ids
    },
  )
}

///|
/// Finish the conversion, preserving the part order of a one-shot conversion.
pub fn PptxSession::finish(self : PptxSession) -> PptxResult raise {
  self.render_through(self.pages() - 1)
  let output_pages = self.rendered.map(slide => slide.page)
  if output_pages.is_empty() {
    let object = @core.ObjectBuilder::new()
    let hash = self.writer.add_part("obj", object.encode())
    output_pages.push(self.blank_page([pptx_layer_json("body", hash)]))
  }
  let view = self.view(output_pages)
  if !self.index_runs.is_empty() {
    let encoded = @core.encode_text_index(self.index_runs) catch { _ => b"" }
    if encoded.length() > 0 {
      view["textIndex"] = Json::string(self.writer.add_part("idx", encoded))
    }
  }
  // Finalizing again must not append duplicate views or missing-glyph warnings.
  self.writer.views.clear()
  self.writer.add_view(Json::object(view))
  let warnings = self.warnings.copy()
  if self.fonts.has_fonts() &&
    pptx_missing_glyph_warning(self.missing) is Some(message) {
    warnings.push(message)
  }
  let count = output_pages.length()
  let embedded_fonts = self.cache.embedded_fonts
  {
    bdf: self.writer.write_single(),
    pages: count,
    summary: "\{count} slide(s), \{embedded_fonts} embedded font(s)",
    warnings,
  }
}

///|
/// Convert the supported PresentationML shape/text subset to BDF.
///
/// The host supplies the fonts it found (a PowerPoint font directory, for
/// example) as `db`; with faces, text measures real glyphs and the faces it
/// uses are embedded as subsets. With no database text keeps upstream's
/// estimated metrics, no font parts are written, and one warning says so.
pub fn convert(
  data : Bytes,
  title~ : String = "",
  pages~ : String = "",
  db~ : @fontdb.Database? = None,
) -> PptxResult raise {
  open_session(data, title~, pages~, db~).finish()
}
