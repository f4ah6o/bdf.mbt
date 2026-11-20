///|
pub struct DocxPreview {
  priv data : Bytes
  priv document : DocxTextDocument
  priv starts : Array[Int32]
  priv title : String
}

///|
fn docx_preview_node(node : DocxXmlNode, parent : String) -> Bool {
  let ns = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
  if node.element.name.namespace_uri != Some(ns) {
    return false
  }
  let name = node.name()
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
  let seen : Map[String, Bool] = {}
  for child in node.children {
    let key = child.name()
    if key != "p" && key != "r" && seen.contains(key) {
      return false
    }
    seen[key] = true
    if !docx_preview_node(child, name) {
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
) -> DocxPreview? raise {
  let pkg = @ooxml.open_ooxml(data)
  let entries = pkg.archive.entries
  guard entries.length() == 3 &&
    pkg.has("[Content_Types].xml") &&
    pkg.has("_rels/.rels") &&
    pkg.has("word/document.xml") else {
    return None
  }
  guard pkg.relationships("") is [rel] &&
    !rel.external &&
    rel.kind.has_suffix("/officeDocument") &&
    rel.target == "word/document.xml" else {
    return None
  }
  let xml = pkg.read("word/document.xml")
  let root = docx_text_xml(@utf8.decode(xml[:], ignore_bom=true))
  guard docx_preview_node(root, "") else { return None }
  // Only the three basic package parts are present; parsing here cannot resolve
  // images, fonts or stories from other parts.
  let document = docx_document_text(data)
  guard document.sections is [section] &&
    document.paragraphs.length() == document.blocks.length() else {
    return None
  }
  let width = section.width - section.left - section.right
  let height = section.height - section.top - section.bottom
  let starts = [0]
  let mut used = 0.0
  for i, block in document.blocks {
    guard block is DocxParaBlock(p) && !p.items.is_empty() else { return None }
    if p.props.page_break_before {
      if i == 0 {
        return None
      }
      starts.push(i)
      used = 0.0
    }
    guard docx_preview_single_line_height(
        p,
        width,
        docx_section_grid_pitch(section),
      )
      is Some(line_height) else {
      return None
    }
    used += docx_para_before(p.props) + line_height + docx_para_after(p.props)
    if used >= height {
      return None
    }
  }
  guard starts.length() >= 2 else { return None }
  starts.push(document.blocks.length())
  Some({ data, document, starts, title, })
}

///|
pub fn DocxPreview::pages(self : DocxPreview) -> Int32 {
  self.starts.length() - 1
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
  let start = self.starts[index]
  let end = self.starts[index + 1]
  let blocks = self.document.blocks[start:end].to_array()
  let paragraphs = self.document.paragraphs[start:end].to_array()
  let local = { ..self.document, blocks, paragraphs, }
  docx_render_document(
    local,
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
    None,
    measured_pages=self.pages(),
  )
}
