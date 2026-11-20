///|
priv struct PdfLinkTargets {
  pages : Map[(Int64, Int64), Int32]
  names : Map[Bytes, PdfObject]
}

///|
fn PdfFile::link_reference_current(
  self : PdfFile,
  number : Int64,
  generation : Int64,
) -> Bool {
  match self.entries.get(number) {
    Some(XRefOffset(_, current)) => generation == current
    Some(XRefCompressed(_, _)) => generation == 0L
    _ => false
  }
}

///|
fn PdfFile::link_deref(
  self : PdfFile,
  object : PdfObject?,
) -> PdfObject? {
  let mut current = object
  for _ in 0..<4 {
    match current {
      Some(PdfRef(number, generation)) => {
        if !self.link_reference_current(number, generation) {
          return None
        }
        current = Some(self.load(number, 0).value) catch { _ => return None }
      }
      _ => return current
    }
  }
  match current {
    Some(PdfRef(_, _)) => None
    _ => current
  }
}

///|
fn PdfLinkTargets::new(
  file : PdfFile,
  catalog : PdfObject,
  pages : Array[PdfPageLeaf],
) -> PdfLinkTargets {
  let references : Map[(Int64, Int64), Int32] = Map([])
  for i, page in pages {
    if page.reference is Some(PdfRef(number, generation)) &&
      file.link_reference_current(number, generation) {
      let key = (number, generation)
      references[key] = if references.contains(key) { 0 } else { i + 1 }
    }
  }
  let names : Map[Bytes, PdfObject] = Map([])
  if file.link_deref(pdf_dict_get(catalog, b"Dests")) is Some(PdfDict(entries)) {
    for (name, value) in entries {
      names[name] = value
    }
  }
  { pages: references, names }
}

///|
fn pdf_link_destination_array(values : Array[PdfObject]) -> Bool {
  let expected = match values.get(1) {
    Some(PdfName(b"Fit")) | Some(PdfName(b"FitB")) => 2
    Some(PdfName(b"FitH"))
    | Some(PdfName(b"FitV"))
    | Some(PdfName(b"FitBH"))
    | Some(PdfName(b"FitBV")) => 3
    Some(PdfName(b"XYZ")) => 5
    Some(PdfName(b"FitR")) => 6
    _ => return false
  }
  if values.length() != expected {
    return false
  }
  for i in 2..<expected {
    match values[i] {
      PdfInt(_) | PdfReal(_) | PdfNull => ()
      _ => return false
    }
  }
  true
}

///|
fn PdfLinkTargets::resolve(
  self : PdfLinkTargets,
  file : PdfFile,
  destination : PdfObject?,
) -> String {
  let mut current = destination
  for _ in 0..<4 {
    match file.link_deref(current) {
      Some(PdfName(name)) | Some(PdfString(name)) | Some(PdfHex(name)) =>
        current = self.names.get(name)
      Some(PdfDict(_) as dict) => current = pdf_dict_get(dict, b"D")
      Some(PdfArray(values)) => {
        if pdf_link_destination_array(values) &&
          values[0] is PdfRef(number, generation) &&
          self.pages.get((number, generation)) is Some(page) && page > 0 {
          return "#page=\{page}"
        }
        return ""
      }
      _ => return ""
    }
  }
  ""
}

///|
fn pdf_annotation_internal_url(
  file : PdfFile,
  dict : PdfObject,
  targets : PdfLinkTargets,
) -> String {
  match pdf_dict_get(dict, b"A") {
    None => targets.resolve(file, pdf_dict_get(dict, b"Dest"))
    Some(_) as action =>
      match file.link_deref(action) {
        Some(PdfDict(_) as resolved) =>
          if file.link_deref(pdf_dict_get(resolved, b"S")) is Some(PdfName(b"GoTo")) {
            targets.resolve(file, pdf_dict_get(resolved, b"D"))
          } else {
            ""
          }
        _ => ""
      }
  }
}
