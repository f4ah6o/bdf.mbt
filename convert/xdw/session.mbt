///|
priv struct XdwOutput {
  title : String
  writer : @core.DocumentWriter
  warnings : Array[String]
  pages : Array[Json]
  objects : Array[Array[String]]
  index_runs : Array[@core.IndexRun]
  mut saw_text : Bool
  mut index_failed : Bool
}

///|
fn XdwOutput::new(title : String) -> XdwOutput {
  let meta : Map[String, Json] = {
    "source": Json::string("xdw"),
    "generator": Json::string("bdf-moonbit/0.1"),
  }
  if title != "" {
    meta["dc"] = Json::object({ "title": Json::string(title) })
  }
  {
    title,
    writer: @core.DocumentWriter::new(meta=Json::object(meta)),
    warnings: [],
    pages: [],
    objects: [],
    index_runs: [],
    saw_text: false,
    index_failed: false,
  }
}

///|
fn xdw_page_json(w : Int64, h : Int64, layers : Array[Json]) -> Json {
  let width = w.to_double() * xdw_px2pt
  let height = h.to_double() * xdw_px2pt
  Json::object({
    "w": Json::number(width, repr=width.to_string()),
    "h": Json::number(height, repr=height.to_string()),
    "layers": Json::array(layers),
  })
}

///|
fn XdwOutput::append(
  self : XdwOutput,
  doc : XdwDocument,
  page : XdwPage,
  index : Int32,
) -> Unit raise {
  let built = doc.xdw_page_layers(page, index, self.writer, self.warnings)
  self.pages.push(xdw_page_json(page.w, page.h, built.layers))
  self.objects.push(built.objects)
  self.index_runs.append(built.runs)
  self.saw_text = self.saw_text || built.saw_text
  self.index_failed = self.index_failed || built.index_failed
}

///|
fn XdwOutput::view(self : XdwOutput, pages : Array[Json]) -> Map[String, Json] {
  let view : Map[String, Json] = {
    "id": Json::string("pages"),
    "kind": Json::string("fixed"),
    "pages": Json::array(pages),
  }
  if self.title != "" {
    view["title"] = Json::string(self.title)
  }
  view
}

///|
fn XdwOutput::finish(self : XdwOutput, generation : Int64?) -> XdwResult raise {
  let view = self.view(self.pages)
  if xdw_index_part_needed(self.saw_text, self.index_failed) {
    let hash = self.writer.add_part(
      "idx",
      @core.encode_text_index(self.index_runs),
    ) catch {
      error =>
        raise XdwCorrupt(
          "the text index could not be stored: " + error.to_string(),
        )
    }
    view["textIndex"] = Json::string(hash)
  }
  self.writer.add_view(Json::object(view))
  let bdf = self.writer.write_single() catch {
    error =>
      raise XdwCorrupt(
        "the document could not be written: " + error.to_string(),
      )
  }
  let pages = self.pages.length()
  let warnings = self.warnings
  let summary = match generation {
    Some(g) =>
      "\{pages} page(s), generation \{g}, \{warnings.length()} warning(s)"
    None => "\{pages} page(s), \{warnings.length()} warning(s)"
  }
  { bdf, pages, summary, warnings, }
}

///|
priv struct XdwPageRange {
  start : Int32
  mut end : Int32
  depth : Int32
  w : Int64
  h : Int64
}

///|
pub struct XdwSession {
  priv document : XdwDocument
  priv properties : Bytes
  priv ranges : Array[XdwPageRange]
  priv output : XdwOutput
  priv mut closed : Bool
}

///|
/// Index structural records without opening entry bodies or resolving placements.
/// Inline drawings share the outer compressed properties block with page sizes.
pub fn xdw_open_preview(
  data : Bytes,
  include_hidden~ : Bool = false,
) -> XdwSession? raise {
  let limits = Limits::default()
  let container = xdw_container_parse(data, limits)
  let properties = container.properties(data, limits)
  let ranges : Array[XdwPageRange] = []
  let titles : Array[PropRecord] = []
  let mut at = 0
  let mut active : XdwPageRange? = None
  while at < properties.length() {
    let (record, end) = xdw_record(
      properties,
      at,
      properties.length(),
      outline=true,
      title_record=titles.length() < 2,
    )
    if titles.length() < 2 {
      titles.push(record)
    }
    if active is Some(page) && record.depth <= page.depth {
      page.end = at
      active = None
    }
    if record.kind_num() == K_PAGE {
      // Nested page records are not independent subtrees. Keep the legacy path.
      if active is Some(_) {
        return None
      }
      let size = record.ints(5)
      let page = {
        start: at,
        end: properties.length(),
        depth: record.depth,
        w: size.get(0).unwrap_or(21000L),
        h: size.get(1).unwrap_or(29700L),
      }
      ranges.push(page)
      if ranges.length() > limits.max_pages {
        raise XdwTooLarge(
          "\{ranges.length()} pages (limit maxPages \{limits.max_pages})",
        )
      }
      active = Some(page)
    }
    at = end
  }
  if ranges.is_empty() {
    return None
  }
  let document : XdwDocument = {
    _size: data.length(),
    b: data,
    container,
    records: titles,
    entries: [],
    deferred_entries: Some({}),
    pages: [],
    ext_defs: {},
    limits,
    include_hidden,
  }
  Some({
    document,
    properties,
    ranges,
    output: XdwOutput::new(xdw_document_title(document)),
    closed: false,
  })
}

///|
pub fn XdwSession::pages(self : XdwSession) -> Int32 {
  self.ranges.length()
}

///|
pub fn XdwSession::outline(self : XdwSession) -> Bytes raise {
  let writer = @core.DocumentWriter::new(meta=self.output.writer.meta)
  let pages = self.ranges.map(p => xdw_page_json(p.w, p.h, []))
  writer.add_view(Json::object(self.output.view(pages)))
  writer.write_single()
}

///|
fn XdwSession::render_through(self : XdwSession, index : Int32) -> Unit raise {
  guard !self.closed else { raise XdwCorrupt("preview session is closed") }
  errdefer {
    self.closed = true
  }
  for i in self.output.pages.length()..<=index {
    let span = self.ranges[i]
    let records = xdw_records_range(self.properties, span.start, span.end)
    // Only the current page owns these attribute copies and decoded placements.
    let doc = { ..self.document, records, ext_defs: {}, pages: [], }
    xdw_refresh(doc)
    self.output.append(doc, doc.pages[0], i)
  }
}

///|
pub fn XdwSession::page(self : XdwSession, index : Int32) -> Bytes raise {
  guard index >= 0 && index < self.pages() else {
    raise XdwInvalidParam("invalid XDW page index")
  }
  self.render_through(index)
  self.output.writer.write_preview(
    Json::object(self.output.view([self.output.pages[index]])),
    self.output.objects[index],
  )
}

///|
pub fn XdwSession::finish(self : XdwSession) -> XdwResult raise {
  self.render_through(self.pages() - 1)
  self.closed = true
  // Batch open validates unused entries too. Preserve that error at finish.
  for i in 0..<self.document.container.trailer.offsets.length() {
    ignore(self.document.entry(i))
  }
  self.output.finish(self.document.container.generation)
}
