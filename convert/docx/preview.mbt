///|
pub struct DocxPreview {
  priv data : Bytes
  priv document : DocxTextDocument
  priv starts : Array[Int32]
  priv natural : Array[Array[DocxPreviewLine]]
  priv title : String
  priv selection : Array[@convert.PageSpan]?
  priv indices : Array[Int]?
}

///|
fn docx_preview_node(
  node : DocxXmlNode,
  parent : String,
  allow_fixed_table~ : Bool = false,
) -> Bool {
  let ns = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
  if node.element.name.namespace_uri != Some(ns) {
    return false
  }
  let name = node.name()
  if allow_fixed_table && parent == "body" && name == "tbl" {
    return docx_preview_fixed_table_xml(node)
  }
  let attrs : Array[String] = match (parent, name) {
    ("", "document")
    | ("document", "body")
    | ("body", "p")
    | ("p", "pPr")
    | ("p", "r")
    | ("r", "t")
    | ("pPr", "pageBreakBefore")
    | ("body", "sectPr") => []
    ("pPr", "shd") => ["val", "fill"]
    ("sectPr", "pgSz") => ["w", "h"]
    ("sectPr", "pgMar") => ["top", "bottom", "left", "right"]
    _ => return false
  }
  for attr in node.element.attributes {
    if attr.name.namespace_uri != Some(ns) ||
      !attrs.contains(attr.name.local_name) {
      return false
    }
  }
  if name != "t" && !node.text.to_string().trim().is_empty() {
    return false
  }
  if name == "t" && node.text.to_string().trim().is_empty() {
    return false
  }
  if name == "document" && node.children.length() != 1 {
    return false
  }
  if name == "body" {
    guard node.children.last() is Some(last) && last.name() == "sectPr" else {
      return false
    }
  }
  let seen : Map[String, Bool] = Map([])
  for child in node.children {
    let key = child.name()
    if key != "p" && key != "r" && seen.contains(key) {
      return false
    }
    seen[key] = true
    if !docx_preview_node(child, name, allow_fixed_table~) {
      return false
    }
  }
  if (name == "p" && !seen.contains("r")) ||
    (name == "r" && !seen.contains("t")) {
    return false
  }
  if name == "sectPr" && (!seen.contains("pgSz") || !seen.contains("pgMar")) {
    return false
  }
  if name == "pgSz" || name == "pgMar" {
    for key in attrs {
      let value = @string.parse_int(docx_attribute(node.element, key, "")) catch {
        _ => return false
      }
      if value < 0 || (name == "pgSz" && value == 0) {
        return false
      }
    }
  }
  true
}

///|
/// A strict fit proves that normal layout never takes its wrap/overflow path.
/// The XML allowlist excludes run formatting, tabs, fields and inline objects.
fn docx_preview_single_line_height(
  p : DocxTextParagraph,
  available : Double,
  pitch : Double,
) -> Double? {
  let mut width = 0.0
  let mut natural = 0.0
  for item in p.items {
    guard item.kind == "char" &&
      !item.small_caps &&
      item.props.vertical_align == "" &&
      item.props.spacing == 0.0 &&
      item.props.scale == 1.0 else {
      return None
    }
    let size = if item.props.size > 0.0 { item.props.size } else { 10.0 }
    for c in item.text {
      width += docx_char_width(c, size)
      if width >= available {
        return None
      }
    }
    natural = Double::max(natural, size * 1.2)
  }
  if width <= 0.0 {
    return None
  }
  Some(Double::max(docx_line_box_height(natural, p.props, pitch), 1.0))
}

///|
pub fn open_docx_preview(
  data : Bytes,
  title~ : String = "",
  pages~ : String = "",
) -> DocxPreview? raise {
  let selection = @convert.parse_pages(pages)
  guard open_docx_preview_all(data, title) is Some(session) else {
    return None
  }
  guard selection is Some(_) else { return Some(session) }
  let (keep, _) = docx_page_selection(selection, session.pages())
  let indices = []
  for index, kept in keep {
    if kept {
      indices.push(index)
    }
  }
  // An empty page view uses the batch response so both views can still be read.
  guard !indices.is_empty() else { return None }
  Some({ ..session, selection, indices: Some(indices) })
}

///|
/// Native Worker opt-in for the unselected default two-view route.
/// The existing public pages entry deliberately does not admit tables.
pub fn open_docx_default_both_preview(
  data : Bytes,
  title~ : String = "",
) -> DocxPreview? raise {
  open_docx_preview_all(data, title, allow_fixed_table=true)
}

///|
fn open_docx_preview_all(
  data : Bytes,
  title : String,
  allow_fixed_table~ : Bool = false,
) -> DocxPreview? raise {
  let pkg = @ooxml.open_ooxml(data)
  guard pkg.has("[Content_Types].xml") &&
    pkg.has("_rels/.rels") &&
    pkg.has("word/document.xml") else {
    return None
  }
  let xml = pkg.read("word/document.xml")
  let root = docx_text_xml(@utf8.decode(xml[:], ignore_bom=true))
  if docx_natural_node(root, "") {
    return docx_natural_preview(pkg, data, title)
  }
  guard pkg.archive.entries.length() == 3 else { return None }
  guard pkg.relationships("") is [rel] &&
    !rel.external &&
    rel.kind.has_suffix("/officeDocument") &&
    rel.target == "word/document.xml" else {
    return None
  }
  guard docx_preview_node(root, "", allow_fixed_table~) else { return None }
  // Only the three basic package parts are present; parsing here cannot resolve
  // images, fonts or stories from other parts.
  let document = docx_document_text(data)
  guard document.sections is [section] else {
    return None
  }
  let width = section.width - section.left - section.right
  let height = section.height - section.top - section.bottom
  let starts = [0]
  let mut used = 0.0
  let pitch = docx_section_grid_pitch(section)
  let mut has_table = false
  for i, block in document.blocks {
    match block {
      DocxParaBlock(p) => {
        guard !p.items.is_empty() else { return None }
        if p.props.page_break_before {
          if i == 0 {
            return None
          }
          starts.push(i)
          used = 0.0
        }
        guard docx_preview_single_line_height(p, width, pitch) is Some(line_height) else {
          return None
        }
        used += docx_para_before(p.props) + line_height + docx_para_after(p.props)
      }
      DocxTableBlock(table) => {
        guard allow_fixed_table && !has_table && starts.length() > 1 &&
          docx_preview_fixed_table_height(table, width, pitch) is Some(occupied) else {
          return None
        }
        has_table = true
        used += occupied
      }
    }
    if used >= height {
      return None
    }
  }
  guard starts.length() >= 2 else { return None }
  starts.push(document.blocks.length())
  Some({
    data,
    document,
    starts,
    natural: [],
    title,
    selection: None,
    indices: None,
  })
}

///|
fn DocxPreview::physical_pages(self : DocxPreview) -> Int32 {
  if self.natural.is_empty() {
    self.starts.length() - 1
  } else {
    self.natural.length()
  }
}

///|
pub fn DocxPreview::pages(self : DocxPreview) -> Int32 {
  match self.indices {
    Some(indices) => indices.length()
    None => self.physical_pages()
  }
}

///|
pub fn DocxPreview::outline(self : DocxPreview) -> Bytes raise {
  let s = self.document.sections[0]
  let pages = Array::makei(self.pages(), i => {
    Json::object({
      "page": Json::number((i + 1).to_double()),
      "w": Json::number(s.width),
      "h": Json::number(s.height),
      "layers": Json::array([]),
    })
  })
  let writer = @core.DocumentWriter::new()
  writer.add_view(
    Json::object({
      "id": "pages",
      "kind": "flow",
      "pages": Json::array(pages),
      "continuous": Json::object({ "gap": 24 }),
    }),
  )
  writer.write_single()
}

///|
pub fn DocxPreview::page(self : DocxPreview, index : Int32) -> Bytes raise {
  guard index >= 0 && index < self.pages() else {
    raise DocxInvalid("invalid preview page index")
  }
  let physical = match self.indices {
    Some(indices) => indices[index]
    None => index
  }
  if !self.natural.is_empty() {
    return docx_render_document(
        self.document,
        self.title,
        self.data,
        "pages",
        None,
        measured_pages=1,
        preview_lines=Some(self.natural[physical]),
      ).bdf
  }
  let start = self.starts[physical]
  let end = self.starts[physical + 1]
  let blocks = self.document.blocks[start:end].to_owned()
  let paragraphs = []
  for block in blocks {
    if block is DocxParaBlock(paragraph) {
      paragraphs.push(paragraph)
    }
  }
  let local_document = { ..self.document, blocks, paragraphs, }
  docx_render_document(
    local_document,
    self.title,
    self.data,
    "pages",
    None,
    measured_pages=1,
  ).bdf
}

///|
pub fn DocxPreview::finish(self : DocxPreview) -> DocxResult raise {
  // Reuse the batch writer at finish so its resources and IDX retain their
  // canonical document order, including after repeated or reversed requests.
  docx_render_document(
    self.document,
    self.title,
    self.data,
    "pages",
    self.selection,
    measured_pages=self.physical_pages(),
  )
}

///|
/// Complete the default two-view document after the physical pages have painted.
pub fn DocxPreview::finish_both(self : DocxPreview) -> DocxResult raise {
  docx_render_document(
    self.document,
    self.title,
    self.data,
    "both",
    self.selection,
    measured_pages=self.physical_pages(),
  )
}

///|
priv struct DocxPreviewLine {
  para : Int32
  start : Int32
  end : Int32
  trailing : Bool
  height : Double
  first : Bool
  last : Bool
  previous : Char
  top : Double
}

///|
fn docx_natural_node(node : DocxXmlNode, parent : String) -> Bool {
  let name = node.name()
  if node.element.name.namespace_uri !=
    Some("http://schemas.openxmlformats.org/wordprocessingml/2006/main") {
    return false
  }
  let allowed = match parent {
    "" => name == "document"
    "document" => name == "body"
    "body" => name == "p" || name == "sectPr"
    "p" => name == "r" || name == "pPr"
    "r" => name == "t" || name == "rPr"
    "pPr" =>
      [
        "pStyle", "rPr", "spacing", "ind", "jc", "shd", "pBdr", "widowControl", "keepNext",
        "keepLines",
      ].contains(name)
    "pBdr" => ["top", "bottom", "left", "right", "between"].contains(name)
    "rPr" =>
      [
        "rStyle", "rFonts", "b", "bCs", "i", "iCs", "color", "sz", "szCs", "lang",
        "u", "spacing", "w",
      ].contains(name)
    "sectPr" => ["pgSz", "pgMar", "cols", "docGrid"].contains(name)
    _ => false
  }
  allowed && node.children.all(child => docx_natural_node(child, name))
}

///|
fn docx_natural_preview(
  pkg : @ooxml.OoxmlPackage,
  data : Bytes,
  title : String,
) -> DocxPreview? raise {
  guard pkg.relationship_of_type("", "/officeDocument") is Some(main) &&
    !main.external &&
    main.target == "word/document.xml" else {
    return None
  }
  // document_text may open related stories. Admit only formatting inputs
  // before resolving the body; unused document properties are harmless.
  for rel in pkg.relationships(main.target) {
    if rel.external ||
      ![
        "/styles", "/settings", "/theme", "/numbering", "/fontTable", "/webSettings",
      ].any(suffix => rel.kind.has_suffix(suffix)) {
      return None
    }
  }
  let document = docx_document_text(data)
  guard document.sections is [section] &&
    !section.vertical &&
    section.columns.length() == 1 &&
    document.blocks.length() == document.paragraphs.length() else {
    return None
  }
  let (_, width) = docx_section_column(section, 0)
  let pitch = docx_section_grid_pitch(section)
  let groups : Array[Array[DocxPreviewLine]] = []
  for i, p in document.paragraphs {
    let props = p.props
    if props.frame ||
      props.bidi ||
      props.page_break_before ||
      props.number_id != "" ||
      !p.items.all(item => {
        item.kind == "char" &&
        !item.small_caps &&
        item.props.vertical_align == "" &&
        item.link == ""
      }) {
      return None
    }
    let size = if p.mark.size > 0.0 { p.mark.size } else { 10.0 }
    let lines : Array[DocxPreviewLine] = []
    let mut previous = '\u{0}'
    fn record(
      start : Int32,
      end : Int32,
      trailing : Bool,
      height : Double,
    ) -> Unit {
      lines.push({
        para: i,
        start,
        end,
        trailing,
        height,
        first: lines.is_empty(),
        last: false,
        previous,
        top: 0.0,
      })
      if trailing {
        previous = ' '
      } else if end > start {
        for c in p.items[end - 1].text {
          previous = c
        }
      }
    }
    ignore(
      docx_layout_paragraph(
        p.items,
        props,
        width,
        pitch,
        size,
        false,
        measure=Some(record),
      ),
    )
    if lines.is_empty() {
      record(
        0,
        0,
        false,
        Double::max(1.0, docx_line_box_height(size * 1.2, props, pitch)),
      )
    }
    // The full paragraph emitter stops after this many placement steps.
    if lines.length() > 100000 {
      return None
    }
    let n = lines.length() - 1
    lines[n] = { ..lines[n], last: true, }
    groups.push(lines)
  }
  let pages : Array[Array[DocxPreviewLine]] = [[]]
  let mut y = section.top
  let bottom = section.height - section.bottom
  fn ensure(height : Double) -> Unit {
    if y + height > bottom + 0.01 && y > section.top + 0.01 {
      pages.push([])
      y = section.top
    }
  }
  for i, lines in groups {
    let props = document.paragraphs[i].props
    y += Double::max(0.0, docx_para_before(props))
    let mut total = 0.0
    for line in lines {
      total += line.height
    }
    let room = bottom - section.top
    if props.keep_next && total <= room {
      let next = if i + 1 < groups.length() {
        groups[i + 1][0].height
      } else {
        0.0
      }
      ensure(total + next)
    }
    let keep = if props.keep_lines {
      total
    } else if props.widow_control && lines.length() > 1 {
      lines[0].height + lines[1].height
    } else {
      0.0
    }
    if keep > 0.0 && keep <= room {
      ensure(keep)
    }
    for line in lines {
      ensure(line.height)
      pages[pages.length() - 1].push({ ..line, top: y, })
      y += line.height
    }
    y += Double::max(0.0, docx_para_after(props))
  }
  guard pages.length() >= 2 else { return None }
  let title = if title == "" {
    match pkg.core_properties().title {
      [first, ..] => first
      [] => ""
    }
  } else {
    title
  }
  Some({
    data,
    document,
    starts: [],
    natural: pages,
    title,
    selection: None,
    indices: None,
  })
}

///|
fn docx_preview_emit_line(
  flow : DocxFlow,
  source : DocxPreviewLine,
) -> Unit raise {
  if source.start == source.end {
    return
  }
  let p = flow.document.paragraphs[source.para]
  let props = if source.first {
    p.props
  } else {
    { ..p.props, first: 0.0, first_chars: 0.0, }
  }
  let size = if p.mark.size > 0.0 { p.mark.size } else { 10.0 }
  // Source bounds already include the wrap decision. Materialize just this line.
  let layout = docx_layout_paragraph(
    p.items[source.start:source.end].to_owned(),
    props,
    flow.width,
    flow.line_pitch,
    size,
    false,
    wrap=false,
  )
  let line = {
    ..layout.lines[0],
    height: source.height,
    trailing_space: source.trailing,
    border_top: source.first,
    border_bottom: source.last,
    justify: !source.last &&
    (props.alignment == "both" || props.alignment == "distribute"),
    distribute: !source.last && props.alignment == "distribute",
  }
  let (first, _) = docx_line_edges(line)
  docx_mark_line(flow.body, source.first, source.previous, first, props)
  docx_emit_para_line(
    flow.body,
    flow.writer,
    flow.docx_package,
    flow.document.part,
    line,
    flow.x0,
    source.top,
    flow.width,
    flow.body_fonts,
    flow.bookmark_pages,
    flow.view_pages,
    fn(typ, format) { docx_flow_field_value(flow, typ, format) },
    flow.warnings,
    flow.document.language,
    flow.language,
  )
}
