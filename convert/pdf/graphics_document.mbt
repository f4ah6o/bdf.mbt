///|
fn pdf_dc_value(
  fields : Map[String, Json],
  key : String,
  value : String,
) -> Unit {
  if value != "" {
    fields[key] = Json::string(value)
  }
}

///|
// A bounded internal path for evaluating the graphics renderer end to end.
// It rejects features whose appearance or content is not implemented yet.
fn pdf_graphics_document(
  data : Bytes,
  box~ : String = "crop",
  kind~ : String = "fixed",
  title~ : String = "",
  no_text_index~ : Bool = false,
  no_share_prefix~ : Bool = false,
  password~ : String = "",
) -> Bytes raise PdfStreamError {
  let (document, _) = pdf_graphics_document_result(
    data,
    box~,
    kind~,
    title~,
    no_text_index~,
    no_share_prefix~,
    password~,
  )
  document
}

///|
fn pdf_graphics_document_result(
  data : Bytes,
  box~ : String = "crop",
  kind~ : String = "fixed",
  title~ : String = "",
  no_text_index~ : Bool = false,
  no_share_prefix~ : Bool = false,
  password~ : String = "",
) -> (Bytes, Array[String]) raise PdfStreamError {
  let (data, warnings, _, _) = pdf_graphics_document_full(
    data,
    box~,
    kind~,
    title~,
    no_text_index~,
    no_share_prefix~,
    password~,
  )
  (data, warnings)
}

///|
fn pdf_graphics_document_full(
  data : Bytes,
  box~ : String = "crop",
  kind~ : String = "fixed",
  title~ : String = "",
  no_text_index~ : Bool = false,
  no_share_prefix~ : Bool = false,
  source~ : String = "pdf",
  password~ : String = "",
  index_budget~ : @render.TextExtractionBudget = @render.TextExtractionBudget::new(),
) -> (Bytes, Array[String], Int32, Int64) raise PdfStreamError {
  let session = pdf_session(
    data,
    box~,
    kind~,
    title~,
    no_text_index~,
    no_share_prefix~,
    source~,
    password~,
  )
  session.assemble(
    Array::makei(session.pages.length(), i => i),
    false,
    index_budget,
  )
}

///|
priv type PdfPageParts = (
  PdfPageGeometry,
  Bytes,
  Array[Bytes],
  Array[String],
  Array[(String, Bytes)],
  Array[(String, Bytes)],
  Array[String],
  Array[PdfListMark],
  Array[PdfTableMark],
)

///|
///|
const PDF_IMAGE_CACHE_MAX_BYTES : Int = 16 * 1024 * 1024

///|
priv struct PdfImageCache {
  object_hashes : Map[Int64, String]
  bytes_by_hash : Map[String, Bytes]
  mut total_bytes : Int
  max_bytes : Int
}

///|
fn pdf_new_image_cache(
  max_bytes~ : Int = PDF_IMAGE_CACHE_MAX_BYTES,
) -> PdfImageCache {
  {
    object_hashes: Map([]),
    bytes_by_hash: Map([]),
    total_bytes: 0,
    max_bytes,
  }
}

///|
fn PdfImageCache::get(self : PdfImageCache, num : Int64) -> (String, Bytes)? {
  match self.object_hashes.get(num) {
    Some(hash) =>
      match self.bytes_by_hash.get(hash) {
        Some(data) => Some((hash, data))
        None => None
      }
    None => None
  }
}

///|
fn PdfImageCache::put(
  self : PdfImageCache,
  num : Int64,
  hash : String,
  data : Bytes,
) -> Unit {
  if self.bytes_by_hash.contains(hash) {
    self.object_hashes[num] = hash
    return
  }
  let size = data.length()
  if size > self.max_bytes || self.total_bytes + size > self.max_bytes {
    return
  }
  self.bytes_by_hash[hash] = data
  self.total_bytes += size
  self.object_hashes[num] = hash
}

///|
pub struct PdfSession {
  priv file : PdfFile
  priv pages : Array[PdfPageLeaf]
  priv box : String
  priv kind : String
  priv document_title : String
  priv meta : Json
  priv no_text_index : Bool
  priv no_share_prefix : Bool
  priv link_targets : PdfLinkTargets?
  priv heading_rows : Map[Int64, Map[Int64, PdfHeading]]
  priv list_rows : Map[Int64, Map[Int64, PdfListTarget]]
  priv table_rows : Map[Int64, PdfTablePlan]
  priv parts : Map[Int32, PdfPageParts]
  priv image_cache : PdfImageCache
}

///|
fn pdf_session(
  data : Bytes,
  box~ : String = "crop",
  kind~ : String = "fixed",
  title~ : String = "",
  no_text_index~ : Bool = false,
  no_share_prefix~ : Bool = false,
  source~ : String = "pdf",
  password~ : String = "",
) -> PdfSession raise PdfStreamError {
  if !["", "crop", "media", "bleed", "trim", "art"].contains(box) {
    raise InvalidStream("unknown PDF page box")
  }
  if !["", "fixed", "flow"].contains(kind) {
    raise InvalidStream("unknown PDF view kind")
  }
  let file = pdf_open_file(data)
  file.unlock(password)
  let catalog = file.page_deref(file.trailer_entry(b"Root"))
  let (pages, left) = file.page_leaves()
  if left != 0 {
    raise InvalidStream("PDF page tree has omitted repetitions")
  }
  let link_targets = Some(PdfLinkTargets::new(file, catalog, pages))
  // Keep the existing search fallback for documents without an index.
  let heading_rows = if no_text_index {
    {}
  } else {
    file.page_heading_rows(catalog, pages)
  }
  let list_rows = if no_text_index {
    {}
  } else {
    file.page_list_rows(catalog, pages)
  }
  let table_rows = if no_text_index { {} } else { file.table_page_plans(catalog, pages) }
  let metadata = file.metadata()
  let document_title = if title == "" { metadata.title } else { title }
  let fields : Map[String, Json] = Map([])
  pdf_dc_value(fields, "title", document_title)
  pdf_dc_value(fields, "creator", metadata.creator)
  if metadata.subjects.length() == 1 {
    fields["subject"] = Json::string(metadata.subjects[0])
  } else if metadata.subjects.length() > 1 {
    fields["subject"] = Json::array(
      metadata.subjects.map(fn(value) { Json::string(value) }),
    )
  }
  pdf_dc_value(fields, "description", metadata.description)
  pdf_dc_value(
    fields,
    "language",
    file.metadata_text(pdf_dict_get(catalog, b"Lang")).trim().to_owned(),
  )
  pdf_dc_value(fields, "created", metadata.created)
  pdf_dc_value(fields, "modified", metadata.modified)
  let meta : Map[String, Json] = Map([])
  if !fields.is_empty() {
    meta["dc"] = Json::object(fields)
  }
  meta["source"] = Json::string(if source == "" { "pdf" } else { source })
  {
    file,
    pages,
    box,
    kind,
    document_title,
    meta: Json::object(meta),
    no_text_index,
    no_share_prefix,
    link_targets,
    heading_rows,
    list_rows,
    table_rows,
    parts: Map([]),
    image_cache: pdf_new_image_cache(),
  }
}

///|
fn PdfSession::page_parts(
  self : PdfSession,
  i : Int32,
) -> PdfPageParts raise PdfStreamError {
  if self.parts.get(i) is Some(parts) {
    return parts
  }
  let page = self.pages[i]
  let headings = match page.reference {
    Some(PdfRef(number, _)) => self.heading_rows.get(number).unwrap_or({})
    _ => {}
  }
  let lists = match page.reference {
    Some(PdfRef(number, _)) => self.list_rows.get(number).unwrap_or({})
    _ => {}
  }
  let table = match page.reference {
    Some(PdfRef(number, _)) => self.table_rows.get(number)
    _ => None
  }
  let parts = self.file.graphics_page_parts(
    page,
    self.box,
    link_targets=self.link_targets,
    headings~,
    lists~,
    table~,
    image_cache=Some(self.image_cache),
  )
  self.parts[i] = parts
  parts
}

///|
fn PdfSession::assemble(
  self : PdfSession,
  indices : Array[Int32],
  preview : Bool,
  index_budget : @render.TextExtractionBudget,
) -> (Bytes, Array[String], Int32, Int64) raise PdfStreamError {
  let no_share_prefix = preview || self.no_share_prefix
  let no_text_index = preview || self.no_text_index
  let writer = @core.DocumentWriter::new(meta=self.meta)
  let warnings : Array[String] = []
  let pending : Array[PdfPendingObject] = []
  let bodies : Array[Int32] = []
  let geometry : Array[PdfPageGeometry] = []
  let heading_pages : Array[Bool] = []
  let pending_lists : Map[Int32, Array[PdfListMark]] = {}
  let pending_tables : Map[Int32, Array[PdfTableMark]] = {}
  let added_images : Map[String, Bool] = Map([])
  let added_fonts : Map[String, Bool] = Map([])
  for i in indices {
    let page = self.pages[i]
    heading_pages.push(
      match page.reference {
        Some(PdfRef(number, _)) => self.heading_rows.contains(number)
        _ => false
      },
    )
    let (
      page_geometry,
      object,
      children,
      font_ids,
      images,
      fonts,
      page_warnings,
      marks,
      table_marks,
    ) = self.page_parts(i)
    if !preview {
      self.parts.remove(i)
    }
    for warning in page_warnings {
      if !warnings.contains(warning) {
        warnings.push(warning)
      }
    }
    for entry in images {
      let (hash, image) = entry
      if !added_images.contains(hash) {
        added_images[hash] = true
        ignore(
          writer.add_part("img", image) catch {
            _ => raise InvalidStream("PDF image output failed")
          },
        )
      }
    }
    for entry in fonts {
      let (hash, font) = entry
      if !added_fonts.contains(hash) {
        added_fonts[hash] = true
        ignore(
          writer.add_part("font", font) catch {
            _ => raise InvalidStream("PDF font output failed")
          },
        )
      }
    }
    let body_id = pending.length()
    if !preview && !marks.is_empty() {
      pending_lists[body_id] = marks
    }
    if !preview && !table_marks.is_empty() { pending_tables[body_id] = table_marks }
    let child_ids : Array[Int32] = []
    let child_bounds : Array[(Float, Float, Float, Float)] = []
    for i, child in children {
      child_ids.push(body_id + 1 + i)
      let resource = @core.decode_object_resources(child) catch {
        _ => raise InvalidStream("invalid PDF child object")
      }
      if !resource.object.objects.is_empty() {
        raise InvalidStream("nested PDF pending child unsupported")
      }
      let (x, y, w, h) = resource.object.bbox
      child_bounds.push(
        (
          Float::from_double(x),
          Float::from_double(y),
          Float::from_double(w),
          Float::from_double(h),
        ),
      )
    }
    pending.push(pdf_pending(object, child_ids, child_bounds, font_ids))
    for child in children {
      pending.push(pdf_pending(child, [], [], []))
    }
    bodies.push(body_id)
    geometry.push(page_geometry)
  }
  let original_count = pending.length()
  let mut selected_bodies = bodies.copy()
  let mut replaced : Map[Int32, Bool] = {}
  let mut shared_count = 0
  let mut shared_bytes = 0L
  if !no_share_prefix && bodies.length() >= 2 {
    try {
      let (staged, selected, removed, count, saved) = pdf_plan_shared(
        pending, bodies,
      )
      for object in staged {
        pending.push(object)
      }
      selected_bodies = selected
      replaced = removed
      shared_count = count
      shared_bytes = saved
    } catch {
      error => warnings.push("prefix sharing: " + error.to_string())
    }
  }
  let objects : Map[String, @core.ObjectResources] = {}
  // Resolve original resources and their index first. Candidate structures
  // only alter page bodies, so child hashes remain valid.
  let staged = !pending_lists.is_empty() || !pending_tables.is_empty()
  let object_writer = if staged { @core.DocumentWriter::new() } else { writer }
  for i in 0..<pending.length() {
    if i < original_count && replaced.contains(i) {
      continue
    }
    ignore(pdf_finalize_pending(pending, i, object_writer, objects))
  }
  let index : Array[@core.IndexRun] = []
  let structured_objects : Map[Int32, @core.ObjectResources] = {}
  let mut index_error : String? = None
  for i, body in selected_bodies {
    let item = pending[body]
    if !no_text_index && index_error is None {
      let object = @core.encode_object_resources(item.resources) catch {
        _ => raise InvalidStream("PDF object encoding failed")
      }
      let first = index.length()
      index_error = pdf_collect_index(
        index,
        objects,
        object,
        index_budget,
        i,
        heading_pages[i],
      )
      let mut accepted_list : Array[PdfListMark] = []
      // Prefix sharing can rewrite a body. Its original offsets are unsafe.
      if index_error is None && pending_lists.get(body) is Some(marks) {
        let proposed = pdf_list_tag_object(item.resources, marks)
        let visible = pdf_list_visible_marks(proposed, marks)
        if !visible.is_empty() {
          let candidate = if visible.length() == marks.length() {
            proposed
          } else {
            pdf_list_tag_object(item.resources, visible)
          }
          if pdf_list_index_matches(
              item.resources,
              candidate,
              visible,
              objects,
              index[first:],
              i,
              heading_pages[i],
            ) {
            structured_objects[body] = candidate
            accepted_list = visible
          }
        }
      }
      if index_error is None && pending_tables.get(body) is Some(table) {
        let candidate = pdf_table_tag_object(item.resources, table, accepted_list)
        let baseline = structured_objects.get(body).unwrap_or(item.resources)
        if pdf_table_index_matches(baseline, candidate, table, objects, index[first:], i) {
          structured_objects[body] = candidate
        }
      }
    }
  }
  if staged {
    object_writer.parts.clear()
    if index_error is None {
      for body, candidate in structured_objects {
        let original = pending[body]
        pending[body] = { ..original, resources: candidate, }
      }
    }
    for item in pending {
      item.phase = 0
    }
    for i in 0..<pending.length() {
      if i < original_count && replaced.contains(i) {
        continue
      }
      ignore(pdf_finalize_pending(pending, i, writer, objects))
    }
  }
  let output_pages : Array[Json] = []
  for i, body in selected_bodies {
    let layer = Json::object({
      "role": Json::string("body"),
      "obj": Json::string(pending[body].hash),
    })
    output_pages.push(pdf_page_json(geometry[i], self.kind, [layer]))
  }
  let view = self.view()
  for
    warning in pdf_write_index(writer, view, index, index_error, no_text_index) {
    warnings.push(warning)
  }
  self.set_view_pages(view, output_pages)
  writer.add_view(Json::object(view))
  let document = writer.write_single() catch {
    _ => raise InvalidStream("PDF BDF document output failed")
  }

  (document, warnings, shared_count, shared_bytes)
}

///|
fn pdf_collect_index(
  index : Array[@core.IndexRun],
  objects : Map[String, @core.ObjectResources],
  object : Bytes,
  budget : @render.TextExtractionBudget,
  page : Int32,
  preserve_pdf_separators : Bool,
) -> String? {
  let content = try {
    let resources = @core.decode_object_resources(object)
    @render.extract_text_with_budget(
      resources,
      fn(hash) { objects.get(hash) },
      budget,
    )
  } catch {
    @render.InvalidOperands(message) => return Some(message)
    error => return Some(error.to_string())
  }
  for i, run in content.runs {
    index.push({
      a: page,
      b: 0,
      ordinal: run.ordinal,
      separator: pdf_index_separator(content.runs, i, preserve_pdf_separators),
      text: run.text,
    })
  }
  None
}

///|
fn pdf_index_separator(
  runs : Array[@render.TextRun],
  i : Int32,
  preserve_pdf_separators : Bool,
) -> Int32 {
  if i == 0 {
    return 2
  }
  let run = runs[i]
  if !preserve_pdf_separators || run.separator != 2 {
    return run.separator
  }
  // Preserve the existing PDF heading index's geometric boundaries.
  let previous = runs[i - 1]
  let size = if previous.size > 0.0 { previous.size } else { 10.0 }
  if (run.y - previous.y).abs() > size * 0.5 ||
    previous.advance == 0.0 ||
    run.x - (previous.x + previous.advance) > 0.20000000298023224 * size {
    1
  } else {
    0
  }
}

///|
fn pdf_write_index(
  writer : @core.DocumentWriter,
  view : Map[String, Json],
  index : Array[@core.IndexRun],
  failure : String?,
  disabled : Bool,
) -> Array[String] raise PdfStreamError {
  if disabled {
    return []
  }
  match failure {
    Some(message) => ["text index: bdf: " + message]
    None => {
      let encoded = @core.encode_text_index(index) catch {
        _ => raise InvalidStream("PDF BDF text index encoding failed")
      }
      let hash = writer.add_part("idx", encoded) catch {
        _ => raise InvalidStream("PDF BDF text index output failed")
      }
      view["textIndex"] = Json::string(hash)
      []
    }
  }
}

///|
fn pdf_page_json(
  geometry : PdfPageGeometry,
  kind : String,
  layers : Array[Json],
) -> Json {
  let width = Float::from_double(geometry.width)
  let height = Float::from_double(geometry.height)
  let page : Map[String, Json] = {
    "w": Json::number(width.to_double(), repr=width.to_string()),
    "h": Json::number(height.to_double(), repr=height.to_string()),
    "layers": Json::array(layers),
  }
  if kind == "flow" {
    page["body"] = Json::object({
      "x": Json::number(0.0, repr="0"),
      "y": Json::number(0.0, repr="0"),
      "w": Json::number(width.to_double(), repr=width.to_string()),
      "h": Json::number(height.to_double(), repr=height.to_string()),
    })
  }
  Json::object(page)
}

///|
fn PdfSession::view(self : PdfSession) -> Map[String, Json] {
  let kind = self.kind
  let view : Map[String, Json] = {
    "id": Json::string("pages"),
    "kind": Json::string(if kind == "" { "fixed" } else { kind }),
  }
  if kind == "flow" {
    view["continuous"] = Json::object({ "gap": Json::number(16.0) })
  }
  view
}

///|
fn PdfSession::set_view_pages(
  self : PdfSession,
  view : Map[String, Json],
  pages : Array[Json],
) -> Unit {
  if self.document_title != "" {
    view["title"] = Json::string(self.document_title)
  }
  if !pages.is_empty() {
    view["pages"] = Json::array(pages)
  }
}
