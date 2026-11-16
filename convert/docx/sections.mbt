///|
// Section geometry, columns, text grid, and story references for document layout.
priv struct DocxSection {
  mut width : Double
  mut height : Double
  mut top : Double
  mut bottom : Double
  mut left : Double
  mut right : Double
  mut header : Double
  mut footer : Double
  mut top_exact : Bool
  mut bottom_exact : Bool
  mut section_type : String
  mut title_page : Bool
  mut page_start : Int64
  mut page_format : String
  mut grid_type : String
  mut line_pitch : Double
  mut char_space : Double
  mut vertical : Bool
  mut column_sep : Bool
  mut column_count : Int32
  mut column_space : Double
  mut equal_width : Bool
  raw_columns : Array[(String, String)]
  columns : Array[(Double, Double)]
  headers : Array[(String, String)]
  footers : Array[(String, String)]
  borders : Array[DocxBorder?]
  mut border_from_text : Bool
  mut border_first : Bool
  mut border_not_first : Bool
} derive(Debug, Eq)

///|
priv struct DocxBorder {
  style : String
  width : Double
  space : Double
  color : String
  theme_color : String
  theme_tint : String
  theme_shade : String
} derive(Debug, Eq)

///|
priv suberror DocxError {
  InvalidDocx(String)
}

///|
fn docx_attribute(
  element : @xml.NamespaceElement,
  name : String,
  default : String,
) -> String {
  for attr in element.attributes {
    if attr.name.local_name == name &&
      (match attr.name.namespace_uri {
        Some(uri) => !uri.has_suffix("relationships")
        None => true
      }) {
      return attr.value
    }
  }
  default
}

///|
fn docx_has_attribute(element : @xml.NamespaceElement, name : String) -> Bool {
  for attr in element.attributes {
    if attr.name.local_name == name &&
      (match attr.name.namespace_uri {
        Some(uri) => !uri.has_suffix("relationships")
        None => true
      }) {
      return true
    }
  }
  false
}

///|
fn docx_measure(value : String, default : Double) -> Double {
  let value = value.trim().to_owned()
  for
    (suffix, factor) in [
      ("pt", 1.0),
      ("in", 72.0),
      ("cm", 72.0 / 2.54),
      ("mm", 72.0 / 25.4),
      ("pc", 12.0),
      ("pi", 12.0),
    ] {
    if value.has_suffix(suffix) {
      let num = value[:value.length() - suffix.length()]
      return (@string.parse_double(num) * factor) catch { _ => default }
    }
  }
  (@string.parse_double(value) / 20.0) catch {
    _ => default
  }
}

///|
fn docx_new_section(previous : DocxSection?) -> DocxSection {
  let (width, height) = match previous {
    Some(section) => (section.width, section.height)
    None => (612.0, 792.0)
  }
  {
    width,
    height,
    top: 72.0,
    bottom: 72.0,
    left: 72.0,
    right: 72.0,
    header: 36.0,
    footer: 36.0,
    top_exact: false,
    bottom_exact: false,
    section_type: "nextPage",
    title_page: false,
    page_start: -1L,
    page_format: "decimal",
    grid_type: "",
    line_pitch: 0.0,
    char_space: 0.0,
    vertical: false,
    column_sep: false,
    column_count: 1,
    column_space: 36.0,
    equal_width: true,
    raw_columns: [],
    columns: [],
    headers: [],
    footers: [],
    borders: [None, None, None, None],
    border_from_text: false,
    border_first: false,
    border_not_first: false,
  }
}

///|
fn DocxSection::finish(self : DocxSection) -> Unit {
  if self.top < 0.0 {
    self.top = -self.top
    self.top_exact = true
  }
  if self.bottom < 0.0 {
    self.bottom = -self.bottom
    self.bottom_exact = true
  }
  self.width = Double::max(72.0, self.width)
  self.height = Double::max(72.0, self.height)
  let length = if self.vertical {
    Double::max(self.height - self.top - self.bottom, 36.0)
  } else {
    Double::max(self.width - self.left - self.right, 36.0)
  }
  self.columns.clear()
  if !self.raw_columns.is_empty() && !self.equal_width {
    let default_width = length / self.raw_columns.length().to_double()
    let mut x = 0.0
    for (width, space) in self.raw_columns {
      let w = docx_measure(width, default_width)
      self.columns.push((x, w))
      x += w + docx_measure(space, 0.0)
    }
  } else if self.column_count > 1 && self.column_count <= 45 {
    let count = self.column_count.to_double()
    let w = (length - (count - 1.0) * self.column_space) / count
    if w > 18.0 {
      for i in 0..<self.column_count {
        self.columns.push((i.to_double() * (w + self.column_space), w))
      }
    }
  }
  if self.columns.is_empty() {
    self.columns.push((0.0, length))
  }
}

///|
fn docx_section_element(
  section : DocxSection,
  element : @xml.NamespaceElement,
) -> Unit {
  match element.name.local_name {
    "pgSz" => {
      section.width = docx_measure(
        docx_attribute(element, "w", ""),
        section.width,
      )
      section.height = docx_measure(
        docx_attribute(element, "h", ""),
        section.height,
      )
    }
    "pgMar" => {
      section.top = docx_measure(docx_attribute(element, "top", ""), 72.0)
      section.bottom = docx_measure(docx_attribute(element, "bottom", ""), 72.0)
      section.left = docx_measure(docx_attribute(element, "left", ""), 72.0) +
        docx_measure(docx_attribute(element, "gutter", ""), 0.0)
      section.right = docx_measure(docx_attribute(element, "right", ""), 72.0)
      section.header = docx_measure(docx_attribute(element, "header", ""), 36.0)
      section.footer = docx_measure(docx_attribute(element, "footer", ""), 36.0)
    }
    "type" => section.section_type = docx_attribute(element, "val", "nextPage")
    "titlePg" => section.title_page = docx_bool(element, "val", true)
    "pgNumType" => {
      let start = docx_attribute(element, "start", "")
      if docx_has_attribute(element, "start") {
        section.page_start = docx_number(start, 1.0).to_int64()
      }
      section.page_format = docx_attribute(element, "fmt", "decimal")
    }
    "docGrid" => {
      section.grid_type = docx_attribute(element, "type", "default")
      section.line_pitch = docx_measure(
        docx_attribute(element, "linePitch", ""),
        0.0,
      )
      section.char_space = docx_number(
          docx_attribute(element, "charSpace", ""),
          0.0,
        ) /
        4096.0
    }
    "textDirection" => {
      let value = docx_attribute(element, "val", "")
      section.vertical = value == "tbRl" || value == "tbRlV" || value == "tbLrV"
    }
    "pgBorders" => {
      section.border_from_text = docx_attribute(element, "offsetFrom", "text") ==
        "text"
      let display = docx_attribute(element, "display", "allPages")
      section.border_first = display == "firstPage"
      section.border_not_first = display == "notFirstPage"
    }
    "cols" => {
      section.column_count = docx_number(
        docx_attribute(element, "num", ""),
        1.0,
      ).to_int()
      section.column_space = docx_measure(
        docx_attribute(element, "space", ""),
        36.0,
      )
      section.column_sep = docx_bool(element, "sep", false)
      section.equal_width = docx_bool(element, "equalWidth", true)
    }
    _ => ()
  }
}

///|
fn docx_number(value : String, default : Double) -> Double {
  @string.parse_double(value.trim()) catch {
    _ => default
  }
}

///|
fn docx_bool(
  element : @xml.NamespaceElement,
  key : String,
  default : Bool,
) -> Bool {
  match docx_attribute(element, key, "").trim() {
    "1" | "true" | "on" => true
    "0" | "false" | "off" => false
    _ => default
  }
}

///|
fn docx_add_story_reference(
  section : DocxSection,
  docx_package : @ooxml.OoxmlPackage,
  part : String,
  element : @xml.NamespaceElement,
  header : Bool,
) -> Unit {
  let mut id = ""
  for attr in element.attributes {
    if attr.name.local_name == "id" &&
      (match attr.name.namespace_uri {
        Some(uri) => uri.has_suffix("relationships")
        None => false
      }) {
      id = attr.value
      break
    }
  }
  match docx_package.target(part, id) {
    Some(rel) => {
      let kind = docx_attribute(element, "type", "default")
      let stories = if header { section.headers } else { section.footers }
      for i in 0..<stories.length() {
        if stories[i].0 == kind {
          stories[i] = (kind, rel.target)
          return
        }
      }
      stories.push((kind, rel.target))
    }
    None => ()
  }
}

///|
fn docx_page_border(element : @xml.NamespaceElement) -> DocxBorder {
  let style = docx_attribute(element, "val", "")
  let raw_width = docx_number(docx_attribute(element, "sz", ""), 4.0)
    .to_int64()
    .to_double() /
    8.0
  let width = if style == "nil" || style == "none" {
    raw_width
  } else {
    Double::max(raw_width, 0.25)
  }
  {
    style,
    width,
    space: docx_number(docx_attribute(element, "space", ""), 0.0)
    .to_int64()
    .to_double(),
    color: docx_attribute(element, "color", "auto"),
    theme_color: docx_attribute(element, "themeColor", ""),
    theme_tint: docx_attribute(element, "themeTint", ""),
    theme_shade: docx_attribute(element, "themeShade", ""),
  }
}

///|
fn docx_sections(data : Bytes) -> (String, Array[DocxSection]) raise {
  let docx_package = @ooxml.open_ooxml(data)
  let part = match docx_package.relationship_of_type("", "/officeDocument") {
    Some(rel) => rel.target
    None => "word/document.xml"
  }
  let xml = docx_package.read(part)
  let text = @utf8.decode_lossy(xml[:], ignore_bom=true)
  if text.contains("<!ENTITY") {
    raise InvalidDocx("OOXML part declares entities")
  }
  let reader = @xml.NamespaceReader::from_string(text)
  let path : Array[String] = []
  let sections : Array[DocxSection] = []
  let mut section : DocxSection? = None
  let mut section_depth = -1
  let mut final_found = false
  let seen : Map[String, Bool] = Map([])
  let mut column_depth = -1
  let mut read_columns = false
  let mut border_depth = -1
  let mut read_borders = false
  let border_sides : Map[String, Bool] = Map([])
  while true {
    let event = reader.read_event()
    match event.kind {
      Start(element) | Empty(element) => {
        let name = element.name.local_name
        let depth = path.length()
        let is_final = depth == 2 &&
          path[1] == "body" &&
          name == "sectPr" &&
          !final_found
        let is_para = depth == 4 &&
          path[1] == "body" &&
          path[2] == "p" &&
          path[3] == "pPr" &&
          name == "sectPr"
        if is_final || is_para {
          seen.clear()
          column_depth = -1
          read_columns = false
          border_depth = -1
          read_borders = false
          border_sides.clear()
          let previous = if sections.is_empty() {
            None
          } else {
            Some(sections[sections.length() - 1])
          }
          let current = docx_new_section(previous)
          if is_final {
            final_found = true
          }
          if event.kind is Empty(_) {
            current.finish()
            sections.push(current)
          } else {
            section = Some(current)
            section_depth = depth + 1
          }
        } else if depth == section_depth {
          if name == "headerReference" || name == "footerReference" {
            match section {
              Some(current) =>
                docx_add_story_reference(
                  current,
                  docx_package,
                  part,
                  element,
                  name == "headerReference",
                )
              None => ()
            }
          }
          let take = !seen.contains(name)
          if take {
            seen[name] = true
          }
          if name == "cols" {
            read_columns = take
            column_depth = if event.kind is Start(_) { depth + 1 } else { -1 }
          }
          if name == "pgBorders" {
            read_borders = take
            border_depth = if event.kind is Start(_) { depth + 1 } else { -1 }
          }
          if take {
            match section {
              Some(current) => docx_section_element(current, element)
              None => ()
            }
          }
        } else if depth == border_depth && read_borders {
          let index = match name {
            "top" => 0
            "left" => 1
            "bottom" => 2
            "right" => 3
            _ => -1
          }
          if index >= 0 && !border_sides.contains(name) {
            border_sides[name] = true
            match section {
              Some(current) =>
                current.borders[index] = Some(docx_page_border(element))
              None => ()
            }
          }
        } else if depth == column_depth && name == "col" && read_columns {
          match section {
            Some(current) =>
              current.raw_columns.push(
                (
                  docx_attribute(element, "w", ""),
                  docx_attribute(element, "space", ""),
                ),
              )
            None => ()
          }
        }
        if event.kind is Start(_) {
          path.push(name)
        }
      }
      End(_) => {
        if path.length() == border_depth {
          border_depth = -1
          read_borders = false
        }
        if path.length() == column_depth {
          column_depth = -1
          read_columns = false
        }
        if path.length() == section_depth {
          match section {
            Some(current) => {
              current.finish()
              sections.push(current)
            }
            None => ()
          }
          section = None
          section_depth = -1
        }
        ignore(path.pop())
      }
      Eof => break
      _ => ()
    }
  }
  if !final_found {
    let previous = if sections.is_empty() {
      None
    } else {
      Some(sections[sections.length() - 1])
    }
    let current = docx_new_section(previous)
    current.finish()
    sections.push(current)
  }
  (part, sections)
}

///|
/// Header and footer references carry over from the previous section when a
/// section names none of its own.
fn docx_inherit_section_stories(sections : Array[DocxSection]) -> Unit {
  for i in 1..<sections.length() {
    let previous = sections[i - 1]
    let current = sections[i]
    for story in previous.headers {
      let mut found = false
      for existing in current.headers {
        if existing.0 == story.0 {
          found = true
        }
      }
      if !found {
        current.headers.push(story)
      }
    }
    for story in previous.footers {
      let mut found = false
      for existing in current.footers {
        if existing.0 == story.0 {
          found = true
        }
      }
      if !found {
        current.footers.push(story)
      }
    }
  }
}
