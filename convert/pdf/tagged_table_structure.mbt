///|
// Independent caps for the optional Table/Cell structure. The existing
// heading/list eligibility and their budgets are not changed.
priv struct PdfTablePlan {
  targets : Map[Int64, PdfListTarget]
  decoration : Map[Int64, Bool]
  cells : Array[String]
}

///|
fn PdfFile::table_element(
  self : PdfFile,
  tree : PdfHeadingTree,
  reference : PdfObject,
  parent : PdfObject,
  page : PdfObject,
  inherited : Bool,
  roles : Array[Bytes],
  budget : PdfHeadingBudget,
) -> (PdfObject, Bytes, Bool)? {
  guard budget.spend(1) &&
    reference is PdfRef(_, _) &&
    self.heading_deref(reference) is Some(element) &&
    pdf_dict_get(element, b"Type") == Some(PdfName(b"StructElem")) &&
    pdf_dict_get(element, b"P") == Some(parent) &&
    pdf_dict_get(element, b"S") is Some(PdfName(role)) &&
    roles.contains(role) &&
    pdf_dict_get(tree.role_map, role) is None &&
    pdf_dict_get(element, b"C") is None else {
    return None
  }
  let owns = match pdf_dict_get(element, b"Pg") {
    Some(owner) if owner == page => true
    Some(_) => return None
    None => inherited
  }
  Some((element, role, owns))
}

///|
fn PdfFile::table_children(
  self : PdfFile,
  elem : PdfObject,
  budget : PdfHeadingBudget,
) -> Array[PdfObject]? {
  guard self.list_children(elem, budget) is Some(list) &&
    list.length() > 0 &&
    list.length() <= 32 else {
    return None
  }
  // PDF object values are not hash keys. References and MCIDs share this
  // small bounded sibling list, preserving identity instead of dict equality.
  for i, kid in list {
    guard (kid is PdfRef(_, _) || kid is PdfInt(_)) else { return None }
    for j in 0..<i {
      if list[j] == kid {
        return None
      }
    }
  }
  Some(list)
}

///|
fn pdf_table_id(value : PdfObject) -> Bytes? {
  match value {
    PdfString(id) | PdfHex(id) if id.length() > 0 && id.length() <= 128 =>
      Some(id)
    _ => None
  }
}

///|
fn PdfFile::table_cell_headers(
  self : PdfFile,
  element : PdfObject,
  header : Bool,
  budget : PdfHeadingBudget,
) -> Bytes?? {
  let mut scope = false
  let mut column : Bytes? = None
  let used : Map[Bytes, Bool] = Map([])
  let declarations = match pdf_dict_get(element, b"A") {
    Some(source) =>
      match self.heading_deref(source) {
        Some(PdfArray(list)) if list.length() <= 4 => list
        Some(PdfDict(_)) => [source]
        _ => return None
      }
    None => []
  }
  for d in declarations {
    guard self.heading_deref(d) is Some(PdfDict(entries) as attrs) &&
      entries.length() <= 5 &&
      budget.spend(entries.length()) &&
      pdf_dict_get(attrs, b"O") == Some(PdfName(b"Table")) else {
      return None
    }
    for attr in entries {
      let (key, value) = attr
      if key == b"O" {
        continue
      }
      guard !used.contains(key) else { return None }
      used[key] = true
      match (key, value) {
        (b"Scope", PdfName(b"Column")) if header => scope = true
        (b"RowSpan", PdfInt(1L)) | (b"ColSpan", PdfInt(1L)) => ()
        (b"Headers", PdfArray([id])) if !header =>
          if pdf_table_id(id) is Some(raw) {
            column = Some(raw)
          } else {
            return None
          }
        _ => return None
      }
    }
  }
  if header && !scope {
    return None
  }
  Some(column)
}

///|
fn PdfFile::table_cell_mcid(
  self : PdfFile,
  tree : PdfHeadingTree,
  reference : PdfObject,
  parent : PdfObject,
  page : PdfObject,
  row : Array[PdfObject],
  inherited : Bool,
  budget : PdfHeadingBudget,
  depth : Int32,
) -> Int64? {
  guard depth > 0 &&
    self.table_element(
      tree,
      reference,
      parent,
      page,
      inherited,
      [b"NonStruct", b"Span"],
      budget,
    )
    is Some((element, _, owns)) &&
    self.table_children(element, budget) is Some([kid]) else {
    return None
  }
  match kid {
    PdfInt(mcid) if mcid >= 0L && mcid < row.length().to_int64() =>
      if owns && row[mcid.to_int()] == reference {
        Some(mcid)
      } else {
        None
      }
    PdfRef(_, _) =>
      self.table_cell_mcid(tree, kid, reference, page, row, owns, budget, depth - 1)
    _ => None
  }
}

///|
fn pdf_table_decoration(
  plan : PdfTablePlan,
  row : Array[PdfObject],
  reference : PdfObject,
  mcid : Int64,
  owns : Bool,
) -> Bool {
  guard owns &&
    mcid >= 0L &&
    mcid < row.length().to_int64() &&
    row[mcid.to_int()] == reference &&
    plan.decoration.length() < 32 &&
    !plan.decoration.contains(mcid) &&
    !plan.targets.contains(mcid) else {
    return false
  }
  plan.decoration[mcid] = true
  true
}

///|
fn PdfFile::table_grid(
  self : PdfFile,
  tree : PdfHeadingTree,
  table_ref : PdfObject,
  table : PdfObject,
  page : PdfObject,
  row : Array[PdfObject],
  owns : Bool,
  budget : PdfHeadingBudget,
  depth : Int32,
) -> PdfTablePlan? {
  guard depth > 0 &&
    table_ref is PdfRef(id, _) &&
    pdf_dict_get(table, b"A") is None &&
    self.table_children(table, budget) is Some(items) else {
    return None
  }
  let plan : PdfTablePlan = { targets: {}, decoration: {}, cells: [], }
  let spoken : Array[Int64] = []
  let header_ids : Array[Bytes?] = []
  let mut cols = 0
  let mut rows = 0
  let mut decorations = 0
  for item in items {
    if item is PdfInt(mcid) {
      decorations += 1
      guard decorations <= 4 &&
        pdf_table_decoration(plan, row, table_ref, mcid, owns) else {
        return None
      }
      continue
    }
    guard rows < 8 &&
      self.table_element(tree, item, table_ref, page, owns, [b"TR"], budget)
      is Some((tr, _, row_owns)) &&
      pdf_dict_get(tr, b"A") is None &&
      self.table_children(tr, budget) is Some(cells) &&
      cells.length() <= 8 else {
      return None
    }
    if rows == 0 {
      cols = cells.length()
    }
    guard cells.length() == cols else { return None }
    for col, reference in cells {
      let header = rows == 0
      let role = if header { b"TH" } else { b"TD" }
      guard self.table_element(tree, reference, item, page, row_owns, [role], budget)
        is Some((cell, _, cell_owns)) &&
        self.table_cell_headers(cell, header, budget) is Some(headers) &&
        self.table_children(cell, budget) is Some(kids) else {
        return None
      }
      if header {
        let identifier = match pdf_dict_get(cell, b"ID") {
          Some(value) => {
            guard pdf_table_id(value) is Some(name) &&
              !header_ids.contains(Some(name)) else {
              return None
            }
            Some(name)
          }
          None => None
        }
        header_ids.push(identifier)
      } else if headers is Some(_) && headers != header_ids[col] {
        return None
      }
      let mut text : Int64? = None
      let mut cell_decoration = 0
      for kid in kids {
        if kid is PdfInt(mcid) {
          cell_decoration += 1
          guard cell_decoration <= 4 &&
            pdf_table_decoration(plan, row, reference, mcid, cell_owns) else {
            return None
          }
        } else {
          guard text is None &&
            self.table_cell_mcid(
              tree,
              kid,
              reference,
              page,
              row,
              cell_owns,
              budget,
              depth - 2,
            )
            is Some(mcid) &&
            !spoken.contains(mcid) &&
            !plan.decoration.contains(mcid) else {
            return None
          }
          text = Some(mcid)
        }
      }
      guard text is Some(mcid) else { return None }
      spoken.push(mcid)
      let address = ('A'.to_int() + col).unsafe_to_char().to_string() +
        (rows + 1).to_string()
      plan.cells.push(if header { address + " col" } else { address })
    }
    rows += 1
  }
  guard rows >= 2 else { return None }
  for i, mcid in spoken {
    guard !plan.decoration.contains(mcid) else { return None }
    plan.targets[mcid] = { list: id, item: i, count: spoken.length(), }
  }
  Some(plan)
}

///|
fn PdfFile::table_page_plan(
  self : PdfFile,
  tree : PdfHeadingTree,
  page : PdfObject,
  row : Array[PdfObject],
) -> PdfTablePlan? {
  let budget : PdfHeadingBudget = { remaining: 4096, interrupted: false, }
  let mut plan : PdfTablePlan? = None
  let mut ambiguous = false
  let mut declared = false
  fn walk(
    reference : PdfObject,
    parent : PdfObject?,
    inherited : Bool,
    depth : Int32,
  ) -> Unit {
    if depth <= 0 || !budget.spend(1) {
      budget.interrupted = true
      return
    }
    let accepted = if parent is Some(value) {
      self.table_element(
        tree,
        reference,
        value,
        page,
        inherited,
        [b"NonStruct", b"Span", b"Document", b"Part", b"Sect", b"Div", b"Table"],
        budget,
      )
    } else if self.heading_deref(reference) is Some(root) {
      Some((root, b"", false))
    } else {
      None
    }
    guard accepted is Some((elem, role, owns)) else { return }
    if role == b"Table" {
      // V1 recognizes only a table with an authoritative page owner.
      if !owns { return }
      if declared { ambiguous = true; return }
      declared = true
      plan = self.table_grid(tree, reference, elem, page, row, owns, budget, depth)
      return
    }
    guard self.table_children(elem, budget) is Some(children) else { return }
    for child in children {
      if child is PdfRef(_, _) && !budget.interrupted && !ambiguous {
        walk(child, Some(reference), owns, depth - 1)
      }
    }
  }
  walk(tree.root, None, false, 16)
  if ambiguous || budget.interrupted {
    None
  } else {
    plan
  }
}

///|
fn PdfFile::table_page_plans(
  self : PdfFile,
  catalog : PdfObject,
  pages : Array[PdfPageLeaf],
) -> Map[Int64, PdfTablePlan] {
  let result : Map[Int64, PdfTablePlan] = Map([])
  guard pages.length() <= 32 &&
    self.heading_tree(catalog, max_rows=128) is Some(tree) else {
    return result
  }
  let owners : Map[Int64, Int32] = Map([])
  for page in pages {
    if pdf_dict_get(page.dict, b"StructParents") is Some(PdfInt(key)) {
      owners[key] = owners.get(key).unwrap_or(0) + 1
    }
  }
  for page in pages {
    guard page.reference is Some(PdfRef(number, _) as reference) &&
      self.heading_deref(reference) is Some(PdfDict(_)) &&
      pdf_dict_get(page.dict, b"StructParents") is Some(PdfInt(key)) &&
      owners.get(key) == Some(1) &&
      tree.rows.get(key) is Some(value) &&
      self.heading_deref(value) is Some(PdfArray(row)) &&
      row.length() <= 512 &&
      self.table_page_plan(tree, reference, row) is Some(plan) else {
      continue
    }
    result[number] = plan
  }
  result
}
