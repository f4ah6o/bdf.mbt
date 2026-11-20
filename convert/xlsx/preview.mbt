///|
/// Only package relationships are inspected here. Resolving a chart may parse
/// another worksheet's values, even before that worksheet is drawn.
fn xlsx_preview_relationships(
  pkg : @ooxml.OoxmlPackage,
  source : String,
  rels : String,
  accept : (String, String, Bool) -> Bool,
) -> Bool raise {
  guard pkg.files.get(rels.to_lower()) is Some(entry) && entry.name == rels else {
    return false
  }
  let text = @utf8.decode(pkg.read(rels)[:], ignore_bom=true)
  let reader = @xml.Reader::from_string(text)
  let ids : Map[String, Bool] = {}
  let mut depth = 0
  let mut rooted = false
  let mut declaration = false
  while true {
    let event = reader.read_event()
    match event.kind {
      Decl(..) if !rooted && !declaration => declaration = true
      Text(s) if s.trim().is_empty() => ()
      Start(el) | Empty(el) => {
        if depth == 0 {
          guard !rooted &&
            el.name == "Relationships" &&
            el.attributes.length() == 1 &&
            el.attributes[0].name == "xmlns" &&
            el.attributes[0].value ==
            "http://schemas.openxmlformats.org/package/2006/relationships" else {
            return false
          }
          rooted = true
        } else {
          guard depth == 1 && el.name == "Relationship" else { return false }
          let fields : Map[String, String] = {}
          for attr in el.attributes {
            guard ["Id", "Type", "Target", "TargetMode"].contains(attr.name) &&
              !fields.contains(attr.name) else {
              return false
            }
            fields[attr.name] = attr.value
          }
          let id = fields.get("Id").unwrap_or("")
          let kind = fields.get("Type").unwrap_or("")
          let target = fields.get("Target").unwrap_or("")
          let mode = fields.get("TargetMode").unwrap_or("")
          let external = mode == "External"
          guard id != "" &&
            !ids.contains(id) &&
            (external || mode == "") &&
            accept(kind, target, external) else {
            return false
          }
          guard pkg.target(source, id) is Some(rel) &&
            rel.kind == kind &&
            rel.external == external &&
            rel.target ==
            (if external || source == "" { target } else { "xl/" + target }) else {
            return false
          }
          ids[id] = true
        }
        if event.kind is Start(_) {
          depth += 1
        }
      }
      End(name) if (depth == 1 && name == "Relationships") ||
        (depth == 2 && name == "Relationship") => depth -= 1
      Eof =>
        return rooted &&
          depth == 0 &&
          ids.length() == pkg.relationships(source).length()
      _ => return false
    }
  } nobreak {
    false
  }
}

///|
fn xlsx_preview_sheet_target(target : String, chart : Bool) -> Bool {
  let prefix = if chart { "chartsheets/sheet" } else { "worksheets/sheet" }
  guard target.has_prefix(prefix) &&
    target.has_suffix(".xml") &&
    target.length() > prefix.length() + 4 else {
    return false
  }
  let number = target[prefix.length():target.length() - 4]
  for c in number {
    if c < '0' || c > '9' {
      return false
    }
  }
  !number.has_prefix("0")
}

///|
fn xlsx_preview_eligible_package(pkg : @ooxml.OoxmlPackage) -> Bool raise {
  let names : Map[String, Bool] = {}
  for entry in pkg.archive.entries {
    let name = entry.name
    if name.has_prefix("/") ||
      name.contains("\\") ||
      name.contains("//") ||
      name.contains("%") ||
      name.split("/").any(piece => piece == "." || piece == "..") ||
      names.contains(name.to_lower()) {
      return false
    }
    names[name.to_lower()] = true
  }
  let office = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/"
  let root_ok = xlsx_preview_relationships(pkg, "", "_rels/.rels", (
    kind,
    target,
    external,
  ) => {
    !external &&
    (
      (kind == office + "officeDocument" && target == "xl/workbook.xml") ||
      (kind == office + "extended-properties" && target == "docProps/app.xml") ||
      (
        kind ==
        "http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" &&
        target == "docProps/core.xml"
      )
    )
  })
  if !root_ok {
    return false
  }
  xlsx_preview_relationships(
    pkg,
    "xl/workbook.xml",
    "xl/_rels/workbook.xml.rels",
    (kind, target, external) => {
      !external &&
      (
        (
          kind == office + "worksheet" &&
          xlsx_preview_sheet_target(target, false)
        ) ||
        (
          kind == office + "chartsheet" &&
          xlsx_preview_sheet_target(target, true)
        ) ||
        (kind == office + "theme" && target == "theme/theme1.xml") ||
        (kind == office + "styles" && target == "styles.xml") ||
        (kind == office + "sharedStrings" && target == "sharedStrings.xml")
      )
    },
  )
}

///|
/// A duplicate Override is ambiguous even when both entries use the same type.
fn xlsx_preview_types(pkg : @ooxml.OoxmlPackage) -> Map[String, String]? raise {
  guard pkg.files.get("[content_types].xml") is Some(entry) &&
    entry.name == "[Content_Types].xml" else {
    return None
  }
  let types : Map[String, String] = {}
  let seen : Map[String, Bool] = {}
  let reader = @xml.Reader::from_string(
    @utf8.decode(pkg.read(entry.name)[:], ignore_bom=true),
  )
  let mut depth = 0
  let mut root = false
  let mut child = ""
  let mut declaration = false
  while true {
    match reader.read_event().kind {
      Decl(..) if !root && !declaration => declaration = true
      Text(value) if value.trim().is_empty() => ()
      Start(el) if !root &&
        depth == 0 &&
        el.name == "Types" &&
        el.attributes.length() == 1 &&
        el.get("xmlns") ==
        Some("http://schemas.openxmlformats.org/package/2006/content-types") => {
        root = true
        depth = 1
      }
      Start(el) | Empty(el) as event if depth == 1 => {
        guard (el.name == "Override" || el.name == "Default") &&
          el.attributes.length() == 2 &&
          el.get("ContentType") is Some(kind) &&
          kind != "" else {
          return None
        }
        guard el.get(
            if el.name == "Default" {
              "Extension"
            } else {
              "PartName"
            },
          )
          is Some(key) &&
          !seen.contains(key.to_lower()) else {
          return None
        }
        seen[key.to_lower()] = true
        if el.name == "Override" {
          types[key] = kind
        }
        if event is Start(_) {
          depth = 2
          child = el.name
        }
      }
      End(name) if depth == 2 && name == child => depth = 1
      End("Types") if depth == 1 => depth = 0
      Eof if root && depth == 0 => return Some(types)
      _ => return None
    }
  } nobreak {
    None
  }
}

///|
fn xlsx_external_link(kind : String, url : String, external : Bool) -> Bool {
  guard external &&
    kind ==
    "http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" else {
    return false
  }
  let prefix = if url.has_prefix("https://") {
    8
  } else if url.has_prefix("http://") {
    7
  } else {
    return false
  }
  guard url.length() > prefix &&
    url.iter().all(c => c > ' ' && c < '\u{7f}' && c != '\\') else {
    return false
  }
  let host = url[prefix:].split("/").next().unwrap_or("")
  for label in host.split(".") {
    guard !label.is_empty() &&
      label.length() <= 63 &&
      !label.has_prefix("-") &&
      !label.has_suffix("-") &&
      label
      .iter()
      .all(c => {
        (c >= 'a' && c <= 'z') ||
        (c >= 'A' && c <= 'Z') ||
        (c >= '0' && c <= '9') ||
        c == '-'
      }) else {
      return false
    }
  }
  host.length() <= 253 &&
  host.iter().any(c => (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'))
}

///|
pub fn open_sheet_preview(
  data : Bytes,
  include_hidden~ : Bool,
  font_data~ : Bytes?,
  paper~ : String,
) -> XlsxSession? raise {
  let pkg = @ooxml.open_ooxml(data) catch { _ => return None }
  if !(xlsx_preview_eligible_package(pkg) catch { _ => false }) {
    return None
  }
  guard (xlsx_preview_types(pkg) catch { _ => None }) is Some(types) &&
    pkg.files.get("xl/workbook.xml") is Some(book) &&
    book.name == "xl/workbook.xml" &&
    pkg.relationship_of_type("", "/officeDocument") is Some(main) &&
    main.target == book.name &&
    types.get("/xl/workbook.xml") ==
    Some(
      "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml",
    ) else {
    return None
  }
  let workbook = read_xlsx_workbook(data)
  let selected = xlsx_selected_sheets(workbook.sheets, "", include_hidden)
  if selected.length() < 2 || selected[0].chart {
    return None
  }
  let seen : Map[String, Bool] = {}
  for sheet in selected {
    guard pkg.files.get(sheet.part.to_lower()) is Some(entry) &&
      entry.name == sheet.part &&
      types.get("/" + sheet.part) ==
      Some(
        "application/vnd.openxmlformats-officedocument.spreadsheetml." +
        (if sheet.chart { "chartsheet" } else { "worksheet" }) +
        "+xml",
      ) &&
      !seen.contains(sheet.part) else {
      return None
    }
    seen[sheet.part] = true
    let pieces = sheet.part.split("/").to_array()
    let path = "xl/" +
      pieces[1].to_owned() +
      "/_rels/" +
      pieces[2].to_owned() +
      ".rels"
    if pkg.files.get(path.to_lower()) is Some(entry) {
      if entry.name != path ||
        !(xlsx_preview_relationships(pkg, sheet.part, path, xlsx_external_link) catch {
          _ => false
        }) {
        return None
      }
    }
  }
  Some(
    xlsx_plain_session(
      data,
      prepared=Some(workbook),
      include_hidden~,
      font_data~,
      paper~,
    ),
  )
}

///|
pub struct XlsxSession {
  priv selected : Array[XlsxSheetRef]
  priv paint : (XlsxSheetRef) -> Unit raise
  priv snapshot : (Int32) -> Bytes raise
  priv complete : () -> XlsxPlainResult raise
  priv mut processed : Int32
}

///|
pub fn XlsxSession::pages(self : XlsxSession) -> Int32 {
  self.selected.length()
}

///|
pub fn XlsxSession::outline(self : XlsxSession) -> Bytes raise {
  let outline = @core.DocumentWriter::new()
  for ref in self.selected {
    let view : Map[String, Json] = {
      "id": Json::string("sheet" + (ref.index + 1).to_string()),
      "title": Json::string(ref.name),
      "kind": Json::string(if ref.chart { "fixed" } else { "sheet" }),
    }
    if ref.chart {
      view["pages"] = Json::array([])
    } else {
      view["rows"] = Json::array([])
      view["cols"] = Json::array([])
      view["tile"] = Json::number(2048)
    }
    outline.add_view(Json::object(view))
  }
  outline.write_single()
}

///|
fn XlsxSession::advance(self : XlsxSession, end : Int32) -> Unit raise {
  guard self.processed >= 0 else {
    raise InvalidXlsxInput("closed XLSX session")
  }
  while self.processed < end {
    (self.paint)(self.selected[self.processed])
    self.processed += 1
  }
}

///|
pub fn XlsxSession::page(self : XlsxSession, index : Int32) -> Bytes raise {
  guard index >= 0 && index < self.pages() else {
    raise InvalidXlsxInput("invalid XLSX sheet index")
  }
  // A failed sheet may already have registered parts in the document writer.
  errdefer {
    self.processed = -1
  }
  self.advance(index + 1)
  (self.snapshot)(index)
}

///|
pub fn XlsxSession::finish(self : XlsxSession) -> XlsxPlainResult raise {
  defer {
    self.processed = -1
  }
  self.advance(self.pages())
  (self.complete)()
}
