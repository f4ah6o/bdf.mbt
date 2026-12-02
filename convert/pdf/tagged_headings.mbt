///|
priv struct PdfHeading {
  id : Int64
  level : String
  order : Array[Int]
}

///|
// These values identify the same heading even when they represent different
// MCIDs. Their paths are compared separately when processing glyphs.
impl Eq for PdfHeading with fn equal(left, right) {
  left.id == right.id
}

///|
priv struct PdfHeadingTree {
  root : PdfObject
  role_map : PdfObject
  rows : Map[Int64, PdfObject]
}

///|
priv struct PdfHeadingBudget {
  mut remaining : Int32
  mut interrupted : Bool
}

///|
fn PdfHeadingBudget::spend(self : PdfHeadingBudget, count : Int) -> Bool {
  if count > self.remaining {
    self.interrupted = true
    return false
  }
  self.remaining -= count
  true
}

///|
#derive(Eq, Hash)
priv enum PdfHeadingChild {
  HeadingMcid(Int64)
  HeadingElement(Int64)
}

///|
priv struct PdfHeadingEdge {
  parent : Int64
  child : PdfHeadingChild
  arity : Int
}

///|
priv struct PdfHeadingCoverage {
  heading : Int64
  arity : Int
  children : Map[PdfHeadingChild, Bool]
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
fn PdfFile::heading_tree(
  self : PdfFile,
  catalog : PdfObject,
  max_rows~ : Int = 65536,
) -> PdfHeadingTree? {
  guard pdf_dict_get(catalog, b"StructTreeRoot") is Some(PdfRef(_, _) as root) &&
    self.heading_deref(root) is Some(root_dict) &&
    pdf_dict_get(root_dict, b"Type") == Some(PdfName(b"StructTreeRoot")) &&
    pdf_dict_get(root_dict, b"ParentTree") is Some(parent_tree) &&
    self.heading_deref(parent_tree) is Some(tree) &&
    pdf_dict_get(tree, b"Kids") is None &&
    pdf_dict_get(tree, b"Nums") is Some(nums) &&
    self.heading_deref(nums) is Some(PdfArray(entries)) else { return None }
  if entries.length() > max_rows * 2 || entries.length() % 2 != 0 {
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
  let rows : Map[Int64, PdfObject] = Map([])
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
) -> (PdfHeading, Array[PdfHeadingEdge])? {
  let seen : Map[Int64, Bool] = Map([])
  let mut reference = leaf
  let mut child = PdfInt(mcid)
  let mut heading : PdfHeading? = None
  let mut owns_page = false
  let edges : Array[PdfHeadingEdge] = []
  let order : Array[Int] = []
  for _ in 0..<64 {
    guard budget.spend(1) else { return None }
    guard reference is PdfRef(id, _) && !seen.contains(id) &&
      self.heading_deref(reference) is Some(element) &&
      pdf_dict_get(element, b"K") is Some(kids) &&
      self.heading_deref(kids) is Some(children) else { return None }
    // Keep the reference for a single indirect child, and inspect only the
    // contents of an indirect array. Object identity is significant here.
    let (owns_child, arity, position) = match children {
      PdfArray(list) => {
        guard budget.spend(list.length()) else { return None }
        let mut matches = 0
        let mut position = 0
        for index, value in list {
          if value == child {
            matches += 1
            position = index
          }
        }
        (matches == 1, list.length(), position)
      }
      _ => (kids == child, 1, 0)
    }
    if !owns_child {
      return None
    }
    if reference == tree.root {
      return if owns_page && heading is Some(value) {
        Some((value, edges))
      } else {
        None
      }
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
    // Keep only edges under the heading, including the heading's own K.
    // Once a path is validated to the root, every saved edge is proven.
    if heading is None {
      let key = match child {
        PdfInt(value) => HeadingMcid(value)
        PdfRef(value, _) => HeadingElement(value)
        _ => return None
      }
      edges.push({ parent: id, child: key, arity })
      order.push(position)
    }
    if pdf_heading_level(role) is Some(level) {
      if heading is Some(_) || pdf_dict_get(tree.role_map, role) is Some(_) {
        return None
      }
      heading = Some({ id, level, order: order.rev() })
    } else if ![b"NonStruct", b"Span", b"Document", b"Part", b"Sect", b"Div"].contains(role) ||
      pdf_dict_get(tree.role_map, role) is Some(_) {
      return None
    }
    child = reference
    reference = parent
  }
  None
}

///|
fn PdfFile::page_heading_rows(
  self : PdfFile,
  catalog : PdfObject,
  pages : Array[PdfPageLeaf],
) -> Map[Int64, Map[Int64, PdfHeading]] {
  let result : Map[Int64, Map[Int64, PdfHeading]] = Map([])
  guard self.heading_tree(catalog) is Some(tree) else { return result }
  let budget : PdfHeadingBudget = { remaining: 262144, interrupted: false }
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
      tree.rows.get(key) is Some(row) &&
      self.heading_deref(row) is Some(PdfArray(entries)) &&
      entries.length() <= 65536 else { continue }
    let headings : Map[Int64, PdfHeading] = Map([])
    let coverage : Map[Int64, PdfHeadingCoverage] = Map([])
    for index, entry in entries {
      let mcid = index.to_int64()
      let found = self.heading_in_parent_row(tree, reference, entry, mcid, budget)
      if budget.interrupted {
        return {}
      }
      if found is Some((heading, edges)) {
        headings[mcid] = heading
        for edge in edges {
          let node = match coverage.get(edge.parent) {
            Some(value) => value
            None => {
              let value = { heading: heading.id, arity: edge.arity, children: {} }
              coverage[edge.parent] = value
              value
            }
          }
          node.children[edge.child] = true
        }
      }
    }
    // Every declared child must lead to a verified MCID on this page.
    // Cross-page, unsupported, missing and cyclic branches lack coverage.
    let incomplete : Map[Int64, Bool] = Map([])
    for _, node in coverage {
      if node.children.length() != node.arity {
        incomplete[node.heading] = true
      }
    }
    headings.retain(fn(_, heading) { !incomplete.contains(heading.id) })
    if !headings.is_empty() {
      result[number] = headings
    }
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
  let seen : Map[Int64, Bool] = Map([])
  let admitted : Map[Int64, PdfHeading] = Map([])
  let rejected : Map[Int64, Bool] = Map([])
  let mut depth = 0
  while true {
    match lexer.next(0) {
      End => {
        if depth != 0 {
          return {}
        }
        for id, heading in candidates {
          if !seen.contains(id) {
            rejected[heading.id] = true
          }
        }
        let result : Map[Int64, PdfHeading] = Map([])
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
fn pdf_heading_before(left : Array[Int], right : Array[Int]) -> Bool {
  for i in 0..<Int::min(left.length(), right.length()) {
    if left[i] != right[i] {
      return left[i] < right[i]
    }
  }
  left.length() < right.length()
}

///|
fn PdfGraphics::record_heading_order(
  self : PdfGraphics,
  heading : PdfHeading,
) -> Unit {
  if self.last_heading_order.get(heading.id) is Some(previous) &&
    pdf_heading_before(heading.order, previous) {
    self.rejected_headings[heading.id] = true
  }
  self.last_heading_order[heading.id] = heading.order
}

///|
fn PdfGraphics::emit_heading(self : PdfGraphics, heading : PdfHeading?) -> Unit {
  if heading == self.emitted_heading {
    return
  }
  match heading {
    Some(value) => {
      if self.started_headings.contains(value.id) {
        self.rejected_headings[value.id] = true
      }
      self.started_headings[value.id] = true
      self.object.mark(@core.MARK_HEADING, value.level)
    }
    None => self.object.mark(@core.MARK_PARAGRAPH, "")
  }
  self.emitted_heading = heading
}
