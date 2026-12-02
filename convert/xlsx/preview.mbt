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
  let directory = match source.rev_find("/") {
    Some(index) => source[:index + 1].to_owned()
    None => ""
  }
  let text = @utf8.decode(pkg.read(rels)[:], ignore_bom=true)
  let reader = @xml.Reader::from_string(text)
  let ids : Map[String, Bool] = Map([])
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
          let fields : Map[String, String] = Map([])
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
          let mode = fields.get("TargetMode").unwrap_or("Internal")
          let external = mode == "External"
          guard id != "" &&
            !ids.contains(id) &&
            (external || mode == "Internal") &&
            accept(kind, target, external) else {
            return false
          }
          guard pkg.target(source, id) is Some(rel) &&
            rel.kind == kind &&
            rel.external == external &&
            rel.target ==
            (if external {
              target
            } else {
              @ooxml.resolve_ooxml_part(directory, target)
            }) else {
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
  let path = if target.has_prefix("/xl/") {
    target[4:].to_owned()
  } else {
    target
  }
  xlsx_preview_numbered_part(path, prefix, ".xml")
}

///|
fn xlsx_preview_numbered_part(
  target : String,
  prefix : String,
  suffix : String,
) -> Bool {
  guard target.has_prefix(prefix) &&
    target.has_suffix(suffix) &&
    target.length() > prefix.length() + suffix.length() else {
    return false
  }
  let number = target[prefix.length():target.length() - suffix.length()]
  for c in number {
    if c < '0' || c > '9' {
      return false
    }
  }
  !number.has_prefix("0")
}

///|
fn xlsx_preview_eligible_package(pkg : @ooxml.OoxmlPackage) -> Bool raise {
  let names : Map[String, Bool] = Map([])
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
  let types : Map[String, String] = Map([])
  let seen : Map[String, Bool] = Map([])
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
          guard key.has_prefix("/") &&
            pkg.files.get(key[1:].to_owned().to_lower()) is Some(entry) &&
            "/" + entry.name == key else {
            return None
          }
          types[key] = kind
        } else if key == "vml" {
          types["vml"] = kind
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
  xlsx_validate_link_url(url) catch {
    _ => return false
  }
  guard url.length() > prefix else { return false }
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
/// Qualify a single sheet from its relationship declarations only. Track
/// ownership across sheets so a later note cannot alias an earlier one.
fn xlsx_preview_sheet_rels(
  pkg : @ooxml.OoxmlPackage,
  sheet : XlsxSheetRef,
  types : Map[String, String],
  owners : Map[String, Bool],
  allowed_rels : Map[String, Bool],
) -> Bool raise {
  let pieces = sheet.part.split("/").to_array()
  guard pieces.length() == 3 else { return false }
  let path = "xl/" +
    pieces[1].to_owned() +
    "/_rels/" +
    pieces[2].to_owned() +
    ".rels"
  allowed_rels[path] = true
  guard pkg.files.contains(path.to_lower()) else { return true }
  let kinds : Map[String, Bool] = Map([])
  let office = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/"
  let ok = xlsx_preview_relationships(pkg, sheet.part, path, (
    kind,
    target,
    external,
  ) => {
    if external {
      return xlsx_external_link(kind, target, external)
    }
    guard !sheet.chart && !kinds.contains(kind) else { return false }
    let part = if target.has_prefix("/xl/") {
      target[1:].to_owned()
    } else if target.has_prefix("../") {
      "xl/" + target[3:].to_owned()
    } else {
      return false
    }
    let valid = if kind == office + "comments" {
      xlsx_preview_numbered_part(part, "xl/comments/comment", ".xml") &&
      types.get("/" + part) ==
      Some(
        "application/vnd.openxmlformats-officedocument.spreadsheetml.comments+xml",
      )
    } else if kind == office + "vmlDrawing" {
      xlsx_preview_numbered_part(part, "xl/drawings/commentsDrawing", ".vml") &&
      types.get("/" + part).unwrap_or(types.get("vml").unwrap_or("")) ==
      "application/vnd.openxmlformats-officedocument.vmlDrawing"
    } else {
      false
    }
    guard valid &&
      !owners.contains(part) &&
      pkg.files.get(part.to_lower()) is Some(entry) &&
      entry.name == part else {
      return false
    }
    kinds[kind] = true
    owners[part] = true
    true
  })
  ok &&
  (
    !kinds.contains(office + "vmlDrawing") ||
    kinds.contains(office + "comments")
  )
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
  let note_parts : Array[String] = []
  for entry in pkg.archive.entries {
    let name = entry.name.to_lower()
    if name.has_suffix(".vml") ||
      (name.has_prefix("xl/comments/") && name.has_suffix(".xml")) ||
      types.get("/" + entry.name) ==
      Some(
        "application/vnd.openxmlformats-officedocument.spreadsheetml.comments+xml",
      ) {
      note_parts.push(entry.name)
    }
  }
  let seen : Map[String, Bool] = Map([])
  let owners : Map[String, Bool] = Map([])
  let allowed_rels : Map[String, Bool] = {
    "_rels/.rels": true,
    "xl/_rels/workbook.xml.rels": true,
  }
  // On a workbook with notes, hidden sheets can also own a companion.
  let check_sheets = if note_parts.is_empty() {
    selected
  } else {
    workbook.sheets
  }
  for sheet in check_sheets {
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
    if !(xlsx_preview_sheet_rels(pkg, sheet, types, owners, allowed_rels) catch {
        _ => false
      }) {
      return None
    }
  }
  if !note_parts.is_empty() {
    // A companion's own relationships and unclaimed note parts both require batch handling.
    if note_parts.any(part => !owners.contains(part)) {
      return None
    }
    for entry in pkg.archive.entries {
      if entry.name.to_lower().has_suffix(".rels") &&
        !allowed_rels.contains(entry.name) {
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
  for reference in self.selected {
    let view : Map[String, Json] = {
      "id": Json::string("sheet" + (reference.index + 1).to_string()),
      "title": Json::string(reference.name),
      "kind": Json::string(if reference.chart { "fixed" } else { "sheet" }),
    }
    if reference.chart {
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
