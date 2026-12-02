///|
// Table metadata is admitted as a whole, using the layout already computed
// for drawing. Never add marks to a split table, another story, or Scroll.
priv struct DocxTableMarkEmission {
  payloads : Array[Array[String]]
  ranges : Array[(Int32, Int32)]
  mut opened : Bool
}

///|
fn docx_table_mark(
  output : DocxTableMarkEmission,
  body : @core.ObjectBuilder,
  kind : Byte,
  text : String,
) -> Unit {
  let start = body.ops.length()
  body.mark(kind, text)
  output.ranges.push((start, body.ops.length()))
}

///|
fn docx_table_cell_coordinate(col : Int32, row : Int32) -> String {
  ('A'.to_int() + col).unsafe_to_char().to_string() + (row + 1).to_string()
}

///|
// All actual runs must have attributable text drawing. Determine the first
// significant text line without treating empty cells as synthetic text.
fn docx_table_text_line(line : DocxParaLine) -> Bool {
  line.items.any(fn(item) {
    item.kind == "text" && !item.text.trim().is_empty()
  })
}

///|
fn docx_table_cell_mark_source(cell : DocxTableCell) -> Bool {
  for block in cell.blocks {
    guard block is DocxParaBlock(p) &&
      !p.props.page_break_before &&
      p.props.number_id == "" else {
      return false
    }
    for item in p.items {
      guard ["text", "char", "break", "tab"].contains(item.kind) else {
        return false
      }
    }
  }
  true
}

///|
fn docx_table_cell_mark_lines(
  cell : DocxTableCellLayout,
  height : Double,
) -> Int32? {
  let content_height = cell.height - cell.mar_top - cell.mar_bottom
  let slack = height - cell.height
  guard content_height.is_finite() &&
    content_height >= 0.0 &&
    slack.is_finite() &&
    slack >= -0.000001 &&
    cell.mar_top.is_finite() &&
    cell.mar_top >= 0.0 &&
    cell.mar_bottom.is_finite() &&
    cell.mar_bottom >= 0.0 else {
    return None
  }
  let v_shift = match cell.valign {
    "center" => slack / 2.0
    "bottom" => slack
    "top" => 0.0
    _ => return None
  }
  let mut count = 0
  for block in cell.blocks {
    guard block is DocxCellLines(lines, _) else { return None }
    for positioned in lines {
      let line = positioned.line
      // Match the existing origin and additional cell top margin, without
      // changing how cell geometry is computed or emitted.
      let top = cell.mar_top + v_shift + cell.mar_top + positioned.y
      guard line.images.is_empty() &&
        line.break_before == "" &&
        line.height.is_finite() &&
        line.height > 0.0 &&
        top.is_finite() &&
        top >= 0.0 &&
        top + line.height <= height + 0.000001 else {
        return None
      }
      for item in line.items {
        guard item.kind == "text" || item.kind == "tab" else { return None }
      }
      if docx_table_text_line(line) {
        count += 1
      }
      if count > 64 {
        return None
      }
    }
  }
  Some(count)
}

///|
fn docx_table_mark_plan(
  flow : DocxFlow,
  layout : DocxTableLayout,
) -> DocxTableMarkEmission? {
  let table = layout.table
  let rows = table.rows.length()
  let cols = table.grid.length()
  guard flow.page_open &&
    !flow.vertical &&
    table.semantic_grid_source_valid &&
    rows > 0 &&
    rows <= 16 &&
    cols > 0 &&
    cols <= 16 &&
    layout.rows.length() == rows &&
    layout.col_x.length() == cols + 1 &&
    layout.notes.is_empty() &&
    flow.y.is_finite() &&
    flow.x0.is_finite() &&
    flow.width.is_finite() &&
    layout.left.is_finite() &&
    layout.total_width.is_finite() &&
    layout.left >= 0.0 &&
    layout.left + layout.total_width <= flow.width + 0.000001 else {
    return None
  }
  for c in 0..<cols {
    guard layout.col_x[c].is_finite() &&
      layout.col_x[c + 1].is_finite() &&
      layout.col_x[c] < layout.col_x[c + 1] else {
      return None
    }
  }
  let mut bottom = flow.y
  for row in layout.rows {
    guard row.height.is_finite() && row.height > 0.0 else { return None }
    bottom += row.height
  }
  let limit = docx_flow_limit(flow)
  guard limit.is_finite() && bottom.is_finite() && bottom + 1.0 <= limit else {
    return None
  }

  // Each live vertical merge occupies exactly its declared columns, with
  // identical continuation widths and one contiguous role throughout.
  let live : Array[(Int32, Int32, Int32)?] = Array::make(cols, None)
  let payloads : Array[Array[String]] = []
  let mut header_ended = false
  let mut count = 2
  for r, row in table.rows {
    guard row.grid_before == 0 &&
      row.cells.length() <= cols &&
      row.cells.length() == layout.rows[r].cells.length() &&
      !(row.header && header_ended) else {
      return None
    }
    if !row.header {
      header_ended = true
    }
    let marks : Array[String] = []
    let mut col = 0
    for c, cell in row.cells {
      guard cell.col == col && cell.span > 0 && cell.span <= cols - col else {
        return None
      }
      let end = col + cell.span
      let painted_cell = layout.rows[r].cells[c]
      guard painted_cell.w.is_finite() &&
        painted_cell.w > 0.0 &&
        painted_cell.x.is_finite() else {
        return None
      }
      if cell.vmerge == "continue" {
        guard cell.row_span == 1 &&
          live[col] is Some((left, right, last)) &&
          left == col &&
          right == end &&
          r <= last else {
          return None
        }
        // Would-be hidden continuation content must not leak into semantic
        // output, nor certify an otherwise ambiguous source cell.
        for block in cell.blocks {
          guard block is DocxParaBlock(p) && p.items.is_empty() else {
            return None
          }
        }
        for i in col..<end {
          guard live[i] == Some((left, right, last)) else { return None }
          if r == last {
            live[i] = None
          }
        }
        marks.push("")
      } else {
        guard cell.row_span >= 1 &&
          cell.row_span <= rows - r &&
          (
            (cell.vmerge == "" && cell.row_span == 1) ||
            (cell.vmerge == "restart" && cell.row_span > 1)
          ) else {
          return None
        }
        let last = r + cell.row_span - 1
        for i in col..<end {
          guard live[i] is None else { return None }
          if last > r {
            live[i] = Some((col, end, last))
          }
        }
        guard docx_table_cell_mark_source(cell) else { return None }
        let mut height = 0.0
        for i in r..<=last {
          guard table.rows[i].header == row.header else { return None }
          height += layout.rows[i].height
        }
        guard docx_table_cell_mark_lines(painted_cell, height) is Some(lines) else {
          return None
        }
        if lines == 0 {
          marks.push("")
        } else {
          let start = docx_table_cell_coordinate(col, r)
          let bound = if cell.span > 1 || cell.row_span > 1 {
            ":" + docx_table_cell_coordinate(end - 1, last)
          } else {
            ""
          }
          let role = if row.header { " col" } else { "" }
          marks.push(start + bound + role)
          count += lines + 1
          guard count + flow.table_mark_ranges.length() <= 4096 else {
            return None
          }
        }
      }
      col = end
    }
    guard col == cols else { return None }
    payloads.push(marks)
  }
  guard count > 2 else { return None }
  Some({ payloads, ranges: flow.table_mark_ranges, opened: false, })
}

///|
// Only DOCX's embedded search index uses the original reading boundaries.
// The metadata marks themselves remain present in the stored BDF object so
// consumers such as Markdown can use the table structure.
fn docx_index_without_table_marks(
  resources : @core.ObjectResources,
  ranges : Array[(Int32, Int32)],
) -> @core.ObjectResources {
  if ranges.is_empty() {
    return resources
  }
  let ops = resources.object.ops
  let unmarked = @buffer.Buffer()
  let mut start = 0
  for range in ranges {
    unmarked.write_bytesview(ops[start:range.0])
    start = range.1
  }
  unmarked.write_bytesview(ops[start:])
  { ..resources, object: { ..resources.object, ops: unmarked.to_bytes(), }, }
}
