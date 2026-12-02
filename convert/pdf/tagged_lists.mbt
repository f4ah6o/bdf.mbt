///|
#derive(Eq)
priv struct PdfListTarget {
  list : Int64
  item : Int32
  count : Int32
}

///|
priv struct PdfListMark {
  list : Int64
  offset : Int32
  kind : Byte
}

///|
fn PdfFile::list_children(
  self : PdfFile,
  element : PdfObject,
  budget : PdfHeadingBudget,
) -> Array[PdfObject]? {
  guard pdf_dict_get(element, b"K") is Some(value) &&
    self.heading_deref(value) is Some(kids) else {
    return None
  }
  match kids {
    PdfArray(values) =>
      if budget.spend(values.length()) {
        Some(values)
      } else {
        None
      }
    _ => if budget.spend(1) { Some([value]) } else { None }
  }
}

///|
fn PdfFile::list_item_mcid(
  self : PdfFile,
  tree : PdfHeadingTree,
  reference : PdfObject,
  parent : PdfObject,
  page : PdfObject,
  inherited : Bool,
  item : Bool,
  row : Array[PdfObject],
  budget : PdfHeadingBudget,
  depth : Int32,
) -> Int64? {
  guard depth > 0 &&
    budget.spend(1) &&
    reference is PdfRef(_, _) &&
    self.heading_deref(reference) is Some(element) &&
    pdf_dict_get(element, b"Type") == Some(PdfName(b"StructElem")) &&
    pdf_dict_get(element, b"P") == Some(parent) &&
    pdf_dict_get(element, b"S") is Some(PdfName(role)) &&
    (if item {
      role == b"LI" &&
      pdf_dict_get(element, b"A") is None &&
      pdf_dict_get(element, b"C") is None
    } else {
      role == b"NonStruct" || role == b"Span"
    }) &&
    pdf_dict_get(tree.role_map, role) is None else {
    return None
  }
  let owns_page = match pdf_dict_get(element, b"Pg") {
    Some(owner) if owner == page => true
    Some(_) => return None
    None => inherited
  }
  guard self.list_children(element, budget) is Some([child]) else {
    return None
  }
  match child {
    PdfInt(mcid) if mcid >= 0L && mcid < row.length().to_int64() =>
      if owns_page && row[mcid.to_int()] == reference {
        Some(mcid)
      } else {
        None
      }
    PdfRef(_, _) =>
      self.list_item_mcid(
        tree,
        child,
        reference,
        page,
        owns_page,
        false,
        row,
        budget,
        depth - 1,
      )
    _ => None
  }
}

///|
// Traverse only the transparent ancestors supported by tagged headings.
// Validate each entire L against one page's existing ParentTree row.
fn PdfFile::list_row(
  self : PdfFile,
  tree : PdfHeadingTree,
  root : PdfObject,
  page : PdfObject,
  row : Array[PdfObject],
  budget : PdfHeadingBudget,
) -> Map[Int64, PdfListTarget] {
  let targets : Map[Int64, PdfListTarget] = Map([])
  fn walk(
    reference : PdfObject,
    parent : PdfObject?,
    inherited : Bool,
    depth : Int32,
  ) -> Unit {
    guard depth > 0 &&
      budget.spend(1) &&
      reference is PdfRef(id, _) &&
      self.heading_deref(reference) is Some(element) else {
      return
    }
    let owns_page = match pdf_dict_get(element, b"Pg") {
      Some(owner) if owner == page => true
      Some(_) => return
      None => inherited
    }
    let role = if parent is Some(value) {
      guard pdf_dict_get(element, b"Type") == Some(PdfName(b"StructElem")) &&
        pdf_dict_get(element, b"P") == Some(value) &&
        pdf_dict_get(element, b"S") is Some(PdfName(role)) &&
        pdf_dict_get(tree.role_map, role) is None else {
        return
      }
      role
    } else {
      b""
    }
    if role == b"L" {
      // The initial subset uses the default list style and no attributes.
      guard pdf_dict_get(element, b"A") is None &&
        pdf_dict_get(element, b"C") is None &&
        self.list_children(element, budget) is Some(items) &&
        !items.is_empty() else {
        return
      }
      let members : Map[Int64, Int32] = Map([])
      for i, item in items {
        guard self.list_item_mcid(
            tree,
            item,
            reference,
            page,
            owns_page,
            true,
            row,
            budget,
            depth - 1,
          )
          is Some(mcid) &&
          !members.contains(mcid) &&
          !targets.contains(mcid) else {
          return
        }
        members[mcid] = i
      }
      for mcid, item in members {
        targets[mcid] = { list: id, item, count: items.length(), }
      }
    } else if [
        b"", b"NonStruct", b"Span", b"Document", b"Part", b"Sect", b"Div",
      ].contains(role) &&
      self.list_children(element, budget) is Some(children) {
      let seen : Map[Int64, Bool] = Map([])
      for child in children {
        if child is PdfRef(child_id, _) && seen.contains(child_id) {
          return
        }
        if child is PdfRef(child_id, _) {
          seen[child_id] = true
        }
      }
      for child in children {
        if budget.interrupted {
          return
        }
        walk(child, Some(reference), owns_page, depth - 1)
      }
    }
  }
  walk(root, None, false, 64)
  targets
}

///|
fn PdfFile::page_list_rows(
  self : PdfFile,
  catalog : PdfObject,
  pages : Array[PdfPageLeaf],
) -> Map[Int64, Map[Int64, PdfListTarget]] {
  let result : Map[Int64, Map[Int64, PdfListTarget]] = Map([])
  guard self.heading_tree(catalog) is Some(tree) else { return result }
  let owners : Map[Int64, Int32] = Map([])
  let budget : PdfHeadingBudget = { remaining: 262144, interrupted: false, }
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
      entries.length() <= 65536 else {
      continue
    }
    let targets = self.list_row(tree, tree.root, reference, entries, budget)
    if budget.interrupted {
      return {}
    }
    if !targets.is_empty() {
      result[number] = targets
    }
  }
  result
}

///|
priv struct PdfListOutput {
  marks : Array[PdfListMark]
  rejected : Map[Int64, Bool]
  completed : Map[Int64, Bool]
  mut active : PdfListTarget?
}

///|
fn PdfListOutput::new() -> PdfListOutput {
  { marks: [], rejected: {}, completed: {}, active: None, }
}

///|
fn PdfListOutput::close(self : PdfListOutput, offset : Int32) -> Unit {
  if self.active is Some(target) {
    if target.item + 1 == target.count {
      self.completed[target.list] = true
    } else {
      self.rejected[target.list] = true
    }
    self.marks.push({ list: target.list, offset, kind: @core.MARK_END, })
    self.active = None
  }
}

///|
fn PdfListOutput::observe(
  self : PdfListOutput,
  target : PdfListTarget?,
  end_offset : Int32,
  start_offset : Int32,
) -> Unit {
  if target == self.active {
    return
  }
  match (self.active, target) {
    (Some(previous), Some(next)) if previous.list == next.list =>
      if next.item != previous.item + 1 {
        self.rejected[next.list] = true
      }
    _ => {
      self.close(end_offset)
      if target is Some(next) {
        if next.item != 0 || self.completed.contains(next.list) {
          self.rejected[next.list] = true
        }
        self.marks.push({
          list: next.list,
          offset: start_offset,
          kind: @core.MARK_LIST,
        })
      }
    }
  }
  if target is Some(next) {
    self.marks.push({
      list: next.list,
      offset: start_offset,
      kind: @core.MARK_LIST_ITEM,
    })
  }
  self.active = target
}

///|
fn PdfListOutput::finish(
  self : PdfListOutput,
  offset : Int32,
) -> Array[PdfListMark] {
  self.close(offset)
  self.marks.filter(mark => {
    self.completed.contains(mark.list) && !self.rejected.contains(mark.list)
  })
}

///|
priv struct PdfListScan {
  targets : Map[Int64, PdfListTarget]
  scopes : Array[(PdfListTarget?, Bool)]
  encountered : Map[Int64, Bool]
  output : PdfListOutput
  mut run : PdfListTarget?
  mut invalid : Bool
}

///|
fn PdfListScan::new(targets : Map[Int64, PdfListTarget]) -> PdfListScan {
  {
    targets,
    scopes: [],
    encountered: {},
    output: PdfListOutput::new(),
    run: None,
    invalid: false,
  }
}

///|
fn PdfListScan::current(self : PdfListScan) -> PdfListTarget? {
  self.scopes.last().bind(scope => scope.0)
}

///|
fn PdfListScan::reject(self : PdfListScan, target : PdfListTarget?) -> Unit {
  if target is Some(value) {
    self.output.rejected[value.list] = true
  }
}

///|
fn PdfListScan::begin(
  self : PdfListScan,
  tag : ContentValue,
  property : ContentValue?,
  hidden : Bool,
  inherited_actual : Bool,
) -> Unit {
  let (outer, ancestor_artifact) = self.scopes.last().unwrap_or((None, false))
  let artifact = ancestor_artifact || tag is Name(b"Artifact")
  let mut target = outer
  if property is Some(value) {
    match pdf_heading_mcid(value) {
      Ok(Some(mcid)) => {
        target = self.targets.get(mcid)
        if target is Some(_item) {
          if self.encountered.contains(mcid) ||
            outer is Some(_) ||
            inherited_actual {
            self.reject(target)
          }
          self.encountered[mcid] = true
        }
        if outer is Some(_) {
          self.reject(outer)
        }
      }
      Ok(None) => ()
      Err(_) => self.invalid = true
    }
  }
  if hidden || artifact {
    self.reject(target)
    target = None
  }
  self.scopes.push((target, artifact))
}

///|
fn PdfListScan::glyph(
  self : PdfListScan,
  target : PdfListTarget?,
  has_run : Bool,
) -> Unit {
  if !has_run {
    self.run = target
  } else if target != self.run {
    self.reject(target)
    self.reject(self.run)
    self.run = None
  }
}

///|
fn PdfListScan::finish(
  self : PdfListScan,
  offset : Int32,
) -> Array[PdfListMark] {
  if self.invalid || !self.scopes.is_empty() {
    return []
  }
  for mcid, target in self.targets {
    if !self.encountered.contains(mcid) {
      self.reject(Some(target))
    }
  }
  self.output.finish(offset)
}

///|
// Keep the original operation bytes and string indices. The only appended
// string, when missing, is the empty payload of LIST, LI and END.
fn pdf_list_tag_object(
  resources : @core.ObjectResources,
  marks : Array[PdfListMark],
) -> @core.ObjectResources {
  let object = resources.object
  let strings = object.strings.copy()
  let payload = match strings.search("") {
    Some(index) => index
    None => {
      let index = strings.length()
      strings.push("")
      index
    }
  }
  let ops = @buffer.Buffer()
  let mut offset = 0
  for mark in marks {
    ops.write_bytesview(object.ops[offset:mark.offset])
    ops.write_byte(0x71) // MARK
    ops.write_byte(mark.kind)
    ops.write_leb128(payload.reinterpret_as_uint())
    offset = mark.offset
  }
  ops.write_bytesview(object.ops[offset:])
  { ..resources, object: { ..object, strings, ops: ops.to_bytes(), }, }
}

///|
fn pdf_list_item_node(nodes : Array[@render.TextNode], node : Int32) -> Int32 {
  let mut index = node
  while index >= 0 {
    let item = nodes[index]
    if item.kind == "item" {
      return index
    }
    index = item.parent
  }
  -1
}

///|
fn pdf_list_index_matches(
  baseline : @core.ObjectResources,
  resources : @core.ObjectResources,
  marks : Array[PdfListMark],
  objects : Map[String, @core.ObjectResources],
  old : ArrayView[@core.IndexRun],
  page : Int32,
  heading_page : Bool,
) -> Bool {
  let content = @render.extract_text_with_budget(
    resources,
    fn(hash) { objects.get(hash) },
    @render.TextExtractionBudget::new(),
  ) catch {
    _ => return false
  }
  let original = @render.extract_text_with_budget(
    baseline,
    fn(hash) { objects.get(hash) },
    @render.TextExtractionBudget::new(),
  ) catch {
    _ => return false
  }
  guard content.runs.length() == old.length() &&
    original.runs.length() == old.length() else {
    return false
  }
  let lists = content.nodes.filter(node => node.kind == "list").length()
  let items = content.nodes.filter(node => node.kind == "item").length()
  guard lists == marks.filter(mark => mark.kind == @core.MARK_LIST).length() &&
    items == marks.filter(mark => mark.kind == @core.MARK_LIST_ITEM).length() else {
    return false
  }
  let populated : Map[Int32, Bool] = Map([])
  let mut previous_item = -1
  for i, run in content.runs {
    let source = old[i]
    let before = original.runs[i]
    if source.a != page ||
      source.b != 0 ||
      source.ordinal != run.ordinal ||
      source.text != run.text ||
      before.text != run.text ||
      before.x != run.x ||
      before.y != run.y ||
      before.size != run.size ||
      before.advance != run.advance ||
      before.matrix != run.matrix {
      return false
    }
    let item = pdf_list_item_node(content.nodes, run.node)
    if item >= 0 && run.text.trim() != "" {
      populated[item] = true
    }
    let added_boundary = item != previous_item &&
      (item >= 0 || previous_item >= 0)
    let separator = pdf_index_separator(content.runs, i, heading_page)
    if separator != source.separator && !(added_boundary && run.separator == 2) {
      return false
    }
    previous_item = item
  }
  populated.length() == items
}
