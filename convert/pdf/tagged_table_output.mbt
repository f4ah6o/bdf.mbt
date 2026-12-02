///|
priv struct PdfTableMark {
  offset : Int32
  kind : Byte
  payload : String
}

///|
priv struct PdfTableScan {
  plan : PdfTablePlan
  boundaries : PdfListScan
  decoration_scopes : Array[Bool]
  decoration_seen : Map[Int64, Bool]
  mut steps : Int32
  mut runs : Int32
}

///|
fn PdfTableScan::new(plan : PdfTablePlan) -> PdfTableScan {
  {
    plan,
    boundaries: PdfListScan::new(plan.targets),
    decoration_scopes: [],
    decoration_seen: {},
    steps: 0,
    runs: 0,
  }
}

///|
fn PdfTableScan::decorating(self : PdfTableScan) -> Bool {
  self.decoration_scopes.last().unwrap_or(false)
}

///|
fn PdfTableScan::begin(
  self : PdfTableScan,
  tag : ContentValue,
  property : ContentValue?,
  hidden : Bool,
  inherited_actual : Bool,
  actual : Bool,
) -> Unit {
  if self.boundaries.invalid {
    return
  }
  let mut deco = self.decorating()
  if property is Some(value) && pdf_heading_mcid(value) is Ok(Some(mcid)) {
    if self.plan.decoration.contains(mcid) {
      if self.decoration_seen.contains(mcid) ||
        self.boundaries.current() is Some(_) ||
        deco ||
        hidden ||
        inherited_actual ||
        actual {
        self.boundaries.invalid = true
        return
      }
      self.decoration_seen[mcid] = true
      deco = true
    } else if deco {
      // A decorative scope may contain plain Artifact wrappers, not
      // another declared semantic leaf.
      self.boundaries.invalid = true
      return
    }
  }
  if self.decoration_scopes.length() >= 32 || (deco && actual) {
    self.boundaries.invalid = true
    return
  }
  self.decoration_scopes.push(deco)
  self.boundaries.begin(tag, property, hidden, inherited_actual)
}

///|
fn PdfTableScan::end(self : PdfTableScan) -> Unit {
  if self.boundaries.invalid {
    return
  }
  if self.decoration_scopes.pop() is None ||
    self.boundaries.scopes.pop() is None {
    self.boundaries.invalid = true
  }
}

///|
fn PdfTableScan::step(self : PdfTableScan, operator : Bytes) -> Unit {
  if self.boundaries.invalid {
    return
  }
  self.steps += 1
  if self.steps > 131072 ||
    (
      self.decorating() &&
      [b"Tj", b"TJ", b"'", b"\"", b"Do", b"BI"].contains(operator)
    ) {
    self.boundaries.invalid = true
  }
}

///|
fn PdfTableScan::glyph(
  self : PdfTableScan,
  target : PdfListTarget?,
  has_run : Bool,
) -> Unit {
  if !self.boundaries.invalid {
    self.boundaries.glyph(target, has_run)
  }
}

///|
fn PdfTableScan::observe(
  self : PdfTableScan,
  painted : Bool,
  end_offset : Int32,
  start_offset : Int32,
) -> Unit {
  if self.boundaries.invalid {
    return
  }
  self.runs += 1
  if self.runs > 1024 {
    self.boundaries.invalid = true
    return
  }
  let current = self.boundaries.run
  if !painted {
    self.boundaries.reject(current)
  }
  self.boundaries.output.observe(current, end_offset, start_offset)
}

///|
fn PdfTableScan::finish(
  self : PdfTableScan,
  offset : Int32,
) -> Array[PdfTableMark] {
  if self.boundaries.invalid ||
    !self.decoration_scopes.is_empty() ||
    self.decoration_seen.length() != self.plan.decoration.length() {
    return []
  }
  let raw = self.boundaries.finish(offset)
  if raw.length() != self.plan.cells.length() + 2 || raw.length() > 66 {
    return []
  }
  let marks : Array[PdfTableMark] = []
  let mut cell = 0
  let mut previous = 0
  for i, item in raw {
    if item.offset < previous || item.offset > offset {
      return []
    }
    previous = item.offset
    let (kind, payload) = if i == 0 && item.kind == @core.MARK_LIST {
      (@core.MARK_TABLE, "")
    } else if i + 1 == raw.length() && item.kind == @core.MARK_END {
      (@core.MARK_END, "")
    } else if item.kind == @core.MARK_LIST_ITEM &&
      cell < self.plan.cells.length() {
      let value = self.plan.cells[cell]
      cell += 1
      (@core.MARK_CELL, value)
    } else {
      return []
    }
    marks.push({ offset: item.offset, kind, payload, })
  }
  if cell != self.plan.cells.length() {
    []
  } else {
    marks
  }
}

///|
fn pdf_table_tag_object(
  resources : @core.ObjectResources,
  table : Array[PdfTableMark],
  list : Array[PdfListMark],
) -> @core.ObjectResources {
  let object = resources.object
  let strings = object.strings.copy()
  let ops = @buffer.Buffer()
  let mut offset = 0
  let mut i = 0
  let mut j = 0
  // Preserve the established list ordering. At an adjacent boundary, close
  // the preceding structure before opening the next.
  while i < table.length() || j < list.length() {
    let from_table = j == list.length() ||
      (
        i < table.length() &&
        (
          table[i].offset < list[j].offset ||
          (table[i].offset == list[j].offset && table[i].kind == @core.MARK_END)
        )
      )
    let (at, kind, payload) = if from_table {
      let value = table[i]
      i += 1
      (value.offset, value.kind, value.payload)
    } else {
      let value = list[j]
      j += 1
      (value.offset, value.kind, "")
    }
    let index = match strings.search(payload) {
      Some(prev) => prev
      None => {
        let idx = strings.length()
        strings.push(payload)
        idx
      }
    }
    ops.write_bytesview(object.ops[offset:at])
    ops.write_byte(0x71)
    ops.write_byte(kind)
    ops.write_leb128(index.reinterpret_as_uint())
    offset = at
  }
  ops.write_bytesview(object.ops[offset:])
  { ..resources, object: { ..object, strings, ops: ops.to_bytes(), }, }
}

///|
fn pdf_table_node(
  nodes : Array[@render.TextNode],
  node : Int32,
  kind : String,
) -> Int32 {
  let mut n = node
  while n >= 0 {
    if nodes[n].kind == kind {
      return n
    }
    n = nodes[n].parent
  }
  -1
}

///|
fn pdf_table_index_matches(
  baseline : @core.ObjectResources,
  candidate : @core.ObjectResources,
  marks : Array[PdfTableMark],
  objects : Map[String, @core.ObjectResources],
  old : ArrayView[@core.IndexRun],
  page : Int32,
) -> Bool {
  if old.length() > 1024 || !pdf_table_visible(candidate, marks.length() - 2) {
    return false
  }
  let before = @render.extract_text_with_budget(
    baseline,
    fn(hash) { objects.get(hash) },
    @render.TextExtractionBudget::new(),
  ) catch {
    _ => return false
  }
  let after = @render.extract_text_with_budget(
    candidate,
    fn(hash) { objects.get(hash) },
    @render.TextExtractionBudget::new(),
  ) catch {
    _ => return false
  }
  guard before.runs.length() == after.runs.length() &&
    after.runs.length() == old.length() &&
    old.length() <= 1024 else {
    return false
  }
  let cells = after.nodes.filter(node => node.kind == "cell")
  let tables = after.nodes.filter(node => node.kind == "table")
  guard tables.length() == 1 && cells.length() == marks.length() - 2 else {
    return false
  }
  for i, cell in cells {
    guard @render.parse_cell_ref(marks[i + 1].payload) is Some(mark) &&
      cell.row == Some(mark.row) && cell.col == Some(mark.col) &&
      cell.rows == Some(1) && cell.cols == Some(1) &&
      cell.scope == mark.scope else {
      return false
    }
  }
  let populated : Map[Int32, Bool] = Map([])
  for i, run in after.runs {
    let b = before.runs[i]
    let src = old[i]
    if src.a != page ||
      src.b != 0 ||
      src.ordinal != run.ordinal ||
      src.text != run.text ||
      b.ordinal != run.ordinal ||
      b.text != run.text ||
      b.x != run.x ||
      b.y != run.y ||
      b.align != run.align ||
      b.lang != run.lang ||
      b.alt_text != run.alt_text ||
      b.size != run.size ||
      b.advance != run.advance ||
      b.matrix != run.matrix {
      return false
    }
    let node = pdf_table_node(after.nodes, run.node, "cell")
    // Existing list or heading nodes must not be captured by a new cell.
    if node >= 0 {
      if pdf_table_node(before.nodes, b.node, "list") >= 0 ||
        pdf_table_node(before.nodes, b.node, "heading") >= 0 ||
        pdf_table_node(after.nodes, node, "table") < 0 {
        return false
      }
      if !run.text.trim().is_empty() {
        populated[node] = true
      }
    }
  }
  populated.length() == cells.length()
}

///|
fn PdfListPaintState::contains_table_run(
  self : PdfListPaintState,
  x : Double,
  y : Double,
  advance : Double,
) -> Bool {
  let (a, _, _, d, _, _) = self.matrix
  guard self.alphabetic_left &&
    self.size > 0.0 &&
    advance > 0.0 &&
    a > 0.0 &&
    d > 0.0 &&
    self.clip is Some((left, top, right, bottom)) else {
    return false
  }
  // Bound the emitted alphabetic run, not just its baseline origin. The
  // renderer's .8/.2 ascent/descent layout box is widened for overhang.
  // Geometry that straddles the effective page or clip is not admitted.
  let pad = self.size * 0.25
  guard pdf_list_rect(
      self.matrix,
      x - pad,
      y - self.size * 0.8 - pad,
      advance + 2.0 * pad,
      self.size + 2.0 * pad,
    ) is Some((x0, y0, x1, y1)) else {
    return false
  }
  left <= x0 && top <= y0 && x1 <= right && y1 <= bottom
}

///|
fn pdf_table_visible(
  candidate : @core.ObjectResources,
  cell_count : Int32,
) -> Bool {
  // The source observer is separately bounded. Also cap decoding of the
  // expanded BDF command stream and the auxiliary save/restore stack.
  if candidate.object.ops.length() > 4194304 { return false }
  let commands = @render.compile_object(candidate.object) catch {
    _ => return false
  }
  if commands.length() > 262144 { return false }
  let (x, y, w, h) = candidate.object.bbox
  let identity = (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
  let mut state : PdfListPaintState = {
    matrix: identity,
    clip: pdf_list_rect(identity, x, y, w, h),
    size: 0.0,
    alphabetic_left: true,
  }
  let mut alpha = 1.0
  let mut fill = 0x000000ffU
  let mut blend = 0
  let stack : Array[(PdfListPaintState, Double, UInt32, Int32)] = []
  let mut group_depth = 0
  let mut started = false
  let mut active = false
  let mut visible = false
  let mut cells = 0
  for command in commands {
    match command {
      Save => {
        if stack.length() >= 1024 { return false }
        stack.push((state, alpha, fill, blend))
      }
      Restore =>
        if stack.pop() is Some((s, a, f, b)) {
          state = s
          alpha = a
          fill = f
          blend = b
        } else {
          return false
        }
      Transform(a, b, c, d, e, f) =>
        state = {
          ..state,
          matrix: pdf_bdf_transform(
            state.matrix,
            (
              Float::from_double(a), Float::from_double(b), Float::from_double(c),
              Float::from_double(d), Float::from_double(e), Float::from_double(f),
            ),
          ),
        }
      Translate(x, y) =>
        state = {
          ..state,
          matrix: pdf_bdf_transform(
            state.matrix,
            (
              1.0F, 0.0F, 0.0F, 1.0F, Float::from_double(x), Float::from_double(y),
            ),
          ),
        }
      Scale(x, y) =>
        state = {
          ..state,
          matrix: pdf_bdf_transform(
            state.matrix,
            (Float::from_double(x), 0.0F, 0.0F, Float::from_double(y), 0.0F, 0.0F),
          ),
        }
      ClipRect(x, y, w, h) =>
        state = state.intersect(pdf_list_rect(state.matrix, x, y, w, h))
      ClipPath(index, _) => {
        let rect = match candidate.paths.get(index) {
          Some(Inline(path)) if path.verbs == b"\x05" &&
            path.coordinates is [x, y, w, h] =>
            pdf_list_rect(state.matrix, x, y, w, h)
          _ => None
        }
        state = state.intersect(rect)
      }
      GroupBegin(_, _, _, _, _, _) | MaskBegin(_, _, _) => group_depth += 1
      GroupEnd | MaskEnd => {
        group_depth -= 1
        if group_depth < 0 { return false }
      }
      Font(_, size) => state = { ..state, size, }
      TextStyle(align, baseline, _, tracking) =>
        state = { ..state, alphabetic_left: align == 0 && baseline == 0 && tracking == 0.0, }
      Alpha(value) => alpha = value
      FillColor(value) => fill = value.reinterpret_as_uint()
      FillPaint(_) => fill = 0U
      Blend(value) => blend = value
      Mark(9, _) => {
        if started || group_depth != 0 { return false }
        started = true
        active = true
      }
      Mark(2, _) if active => {
        if cells > 0 && !visible { return false }
        cells += 1
        visible = false
      }
      Mark(11, _) if active => {
        if cells != cell_count || !visible || group_depth != 0 { return false }
        active = false
      }
      FillText(text, x, y, advance) if active && text.trim() != "" => {
        if cells == 0 ||
          group_depth != 0 ||
          !(alpha > 0.0 && alpha <= 1.0) ||
          (fill & 255U) == 0U ||
          blend != 0 ||
          !state.contains_table_run(x, y, advance) {
          return false
        }
        visible = true
      }
      StrokeText(_, _, _, _) | Use(_) | UseAt(_, _, _) if active => return false
      _ => ()
    }
  }
  started && !active && cells == cell_count && stack.is_empty() && group_depth == 0
}
