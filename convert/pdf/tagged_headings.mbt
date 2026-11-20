///|
priv struct PdfHeading {
  id : Int64
  level : String
} derive(Eq)

///|
priv struct PdfHeadingTree {
  root : PdfObject
  role_map : PdfObject
  rows : Map[Int64, PdfObject]
}

///|
priv struct PdfHeadingBudget {
  mut remaining : Int32
}

///|
fn PdfFile::heading_deref(self : PdfFile, value : PdfObject) -> PdfObject? {
  match value {
    PdfRef(number, generation) => {
      match self.entries.get(number) {
        Some(XRefOffset(_, current)) if current == generation => ()
        Some(XRefCompressed(_, _)) if generation == 0L => ()
        _ => return None
      }
      Some(self.load(number, 0).value) catch { _ => None }
    }
    _ => Some(value)
  }
}

///|
fn PdfFile::heading_tree(self : PdfFile, catalog : PdfObject) -> PdfHeadingTree? {
  guard pdf_dict_get(catalog, b"StructTreeRoot") is Some(PdfRef(_, _) as root) &&
    self.heading_deref(root) is Some(root_dict) &&
    pdf_dict_get(root_dict, b"Type") == Some(PdfName(b"StructTreeRoot")) &&
    pdf_dict_get(root_dict, b"ParentTree") is Some(parent_tree) &&
    self.heading_deref(parent_tree) is Some(tree) &&
    pdf_dict_get(tree, b"Kids") is None &&
    pdf_dict_get(tree, b"Nums") is Some(nums) &&
    self.heading_deref(nums) is Some(PdfArray(entries)) else { return None }
  if entries.length() > 131072 || entries.length() % 2 != 0 {
    return None
  }
  let role_map = match pdf_dict_get(root_dict, b"RoleMap") {
    None => PdfDict([])
    Some(value) =>
      match self.heading_deref(value) {
        Some(PdfDict(_) as dict) => dict
        _ => return None
      }
  }
  let rows : Map[Int64, PdfObject] = {}
  for i = 0; i < entries.length(); i = i + 2 {
    guard entries[i] is PdfInt(key) && key >= 0L && !rows.contains(key) else {
      return None
    }
    rows[key] = entries[i + 1]
  }
  Some({ root, role_map, rows })
}

///|
fn pdf_heading_level(role : Bytes) -> String? {
  match role {
    b"H1" => Some("1")
    b"H2" => Some("2")
    b"H3" => Some("3")
    b"H4" => Some("4")
    b"H5" => Some("5")
    b"H6" => Some("6")
    _ => None
  }
}

///|
fn PdfFile::heading_in_parent_row(
  self : PdfFile,
  tree : PdfHeadingTree,
  page : PdfObject,
  leaf : PdfObject,
  mcid : Int64,
  budget : PdfHeadingBudget,
) -> PdfHeading? {
  let seen : Map[Int64, Bool] = {}
  let mut ref = leaf
  let mut child = PdfInt(mcid)
  let mut heading : PdfHeading? = None
  let mut owns_page = false
  for _ in 0..<64 {
    if budget.remaining <= 0 {
      return None
    }
    budget.remaining -= 1
    guard ref is PdfRef(id, _) && !seen.contains(id) &&
      self.heading_deref(ref) is Some(element) &&
      pdf_dict_get(element, b"K") is Some(kids) &&
      self.heading_deref(kids) is Some(children) else { return None }
    // Keep the reference for a single indirect child, and inspect only the
    // contents of an indirect array. Object identity is significant here.
    let owns_child = match children {
      PdfArray(list) => {
        if list.length() > budget.remaining {
          budget.remaining = 0
          return None
        }
        budget.remaining -= list.length()
        let mut matches = 0
        for value in list {
          if value == child {
            matches += 1
          }
        }
        matches == 1
      }
      _ => kids == child
    }
    if !owns_child {
      return None
    }
    if ref == tree.root {
      return if owns_page { heading } else { None }
    }
    seen[id] = true
    if pdf_dict_get(element, b"Pg") is Some(owner) {
      if owner != page {
        return None
      }
      owns_page = true
    }
    guard pdf_dict_get(element, b"Type") == Some(PdfName(b"StructElem")) &&
      pdf_dict_get(element, b"S") is Some(PdfName(role)) &&
      pdf_dict_get(element, b"P") is Some(parent) else { return None }
    if pdf_heading_level(role) is Some(level) {
      if heading is Some(_) || pdf_dict_get(tree.role_map, role) is Some(_) {
        return None
      }
      heading = Some({ id, level })
    } else if ![b"NonStruct", b"Span", b"Document", b"Part", b"Sect", b"Div"].contains(role) ||
      pdf_dict_get(tree.role_map, role) is Some(_) {
      return None
    }
    child = ref
    ref = parent
  }
  None
}

///|
fn PdfFile::page_heading_rows(
  self : PdfFile,
  catalog : PdfObject,
  pages : Array[PdfPageLeaf],
) -> Map[Int64, Map[Int64, PdfHeading]] {
  let result : Map[Int64, Map[Int64, PdfHeading]] = {}
  guard self.heading_tree(catalog) is Some(tree) else { return result }
  let budget : PdfHeadingBudget = { remaining: 262144 }
  let owners : Map[Int64, Int32] = {}
  let heading_pages : Map[Int64, Int64] = {}
  let shared_headings : Map[Int64, Bool] = {}
  for page in pages {
    if pdf_dict_get(page.dict, b"StructParents") is Some(PdfInt(key)) {
      owners[key] = owners.get(key).unwrap_or(0) + 1
    }
  }
  for page in pages {
    guard page.reference is Some(PdfRef(number, _) as ref) &&
      self.heading_deref(ref) is Some(PdfDict(_)) &&
      pdf_dict_get(page.dict, b"StructParents") is Some(PdfInt(key)) &&
      owners.get(key) == Some(1) &&
      tree.rows.get(key) is Some(row) &&
      self.heading_deref(row) is Some(PdfArray(entries)) &&
      entries.length() <= 65536 else { continue }
    let headings : Map[Int64, PdfHeading] = {}
    for index, entry in entries {
      let mcid = index.to_int64()
      if budget.remaining <= 0 {
        return {}
      }
      if self.heading_in_parent_row(tree, ref, entry, mcid, budget) is Some(heading) {
        headings[mcid] = heading
        if heading_pages.get(heading.id) is Some(previous) {
          if previous != number {
            shared_headings[heading.id] = true
          }
        } else {
          heading_pages[heading.id] = number
        }
      }
    }
    if !headings.is_empty() {
      result[number] = headings
    }
  }
  // Page objects cannot share a single heading node. Omit each heading
  // assigned to different pages before emitting any of its fragments.
  if !shared_headings.is_empty() {
    result.retain(fn(_, headings) {
      headings.retain(fn(_, heading) { !shared_headings.contains(heading.id) })
      !headings.is_empty()
    })
  }
  result
}

///|
fn pdf_heading_mcid(value : ContentValue) -> Result[Int64?, Unit] {
  guard value is Dictionary(entries) else { return Err(()) }
  let mut result = None
  for (key, value) in entries {
    if key == b"MCID" {
      guard result is None && value is Integer(id) && id >= 0L else {
        return Err(())
      }
      result = Some(id)
    }
  }
  Ok(result)
}

///|
// Use the same tokenization as page execution. An inline image or a named
// property needs context outside this bounded preflight, so keep the page
// on its existing path in those cases.
fn pdf_heading_preflight(
  content : Bytes,
  candidates : Map[Int64, PdfHeading],
) -> Map[Int64, PdfHeading] {
  if candidates.is_empty() || content.length() > 8388608 {
    return {}
  }
  let lexer : ContentLexer = { data: content, pos: 0 }
  let args : Array[ContentValue] = []
  let seen : Map[Int64, Bool] = {}
  let admitted : Map[Int64, PdfHeading] = {}
  let rejected : Map[Int64, Bool] = {}
  let mut depth = 0
  while true {
    match lexer.next(0) {
      End => {
        if depth != 0 {
          return {}
        }
        let result : Map[Int64, PdfHeading] = {}
        for id, heading in admitted {
          if !rejected.contains(heading.id) {
            result[id] = heading
          }
        }
        return result
      }
      Operand(value) => {
        args.push(value)
        if args.length() > 64 {
          return {}
        }
      }
      Operator(op) => {
        match op {
          b"BI" => return {}
          b"BDC" => {
            if args.length() != 2 || !(args[0] is Name(_)) {
              return {}
            }
            match pdf_heading_mcid(args[1]) {
              Err(_) => return {}
              Ok(Some(id)) =>
                if candidates.get(id) is Some(heading) {
                  if seen.contains(id) {
                    rejected[heading.id] = true
                  } else {
                    seen[id] = true
                    admitted[id] = heading
                  }
                }
              Ok(None) => ()
            }
            depth += 1
          }
          b"BMC" => {
            if args.length() != 1 || !(args[0] is Name(_)) {
              return {}
            }
            depth += 1
          }
          b"EMC" => {
            if depth == 0 {
              return {}
            }
            depth -= 1
          }
          _ => ()
        }
        args.clear()
      }
    }
  }
  {}
}

///|
fn PdfGraphics::begin_heading_scope(
  self : PdfGraphics,
  tag : ContentValue,
  property : ContentValue?,
) -> Unit {
  if self.form_depth > 0 || self.headings.is_empty() {
    return
  }
  let (outer, artifact) = self.heading_scopes.last().unwrap_or((None, false))
  let artifact = artifact || tag is Name(b"Artifact")
  let heading = if artifact {
    None
  } else if property is Some(value) && pdf_heading_mcid(value) is Ok(Some(id)) {
    self.headings.get(id)
  } else {
    outer
  }
  self.heading_scopes.push((heading, artifact))
}

///|
fn PdfGraphics::emit_heading(self : PdfGraphics, heading : PdfHeading?) -> Unit {
  if heading == self.emitted_heading {
    return
  }
  match heading {
    Some(value) => {
      if self.started_headings.contains(value.id) {
        self.split_headings[value.id] = true
      }
      self.started_headings[value.id] = true
      self.object.mark(@core.MARK_HEADING, value.level)
    }
    None => self.object.mark(@core.MARK_PARAGRAPH, "")
  }
  self.emitted_heading = heading
}
