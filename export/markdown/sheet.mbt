///|
priv struct MarkdownSheetCell {
  row : Int32
  col : Int32
  cols : Int32
  scope : String?
  text : String
}

///|
fn markdown_sheet_cell_owner(
  content : @render.TextContent,
  run : @render.TextRun,
) -> Bool {
  let mut node = run.node
  let mut steps = 0
  let mut cell = false
  while node >= 0 &&
        node < content.nodes.length() &&
        steps < content.nodes.length() {
    let item = content.nodes[node]
    if item.kind == "table" {
      return false
    }
    if item.kind == "cell" && item.row is Some(_) && item.col is Some(_) {
      cell = true
    }
    node = item.parent
    steps += 1
  }
  cell && node < 0
}

///|
fn markdown_sheet_grid(cells : Array[MarkdownSheetCell]) -> String? {
  if cells.is_empty() {
    return None
  }
  let rows : Array[Int32] = []
  let present_rows : Map[Int32, Bool] = Map([])
  let positions : Map[(Int32, Int32), String] = Map([])
  let mut first_col = 2147483647
  let mut last_col = 0L
  for cell in cells {
    if !present_rows.contains(cell.row) {
      rows.push(cell.row)
      present_rows[cell.row] = true
    }
    let pos = (cell.row, cell.col)
    if !positions.contains(pos) {
      positions[pos] = cell.text
    }
    first_col = Int32::min(first_col, cell.col)
    last_col = Int64::max(last_col, cell.col.to_int64() + cell.cols.to_int64())
  }
  rows.sort()
  let width = last_col - first_col.to_int64()
  // Bound output from sparse, untrusted cell coordinates.
  if width <= 0L ||
    width > 16384L ||
    width * rows.length().to_int64() > 2000000L {
    return None
  }
  let count = width.to_int()
  let mut header = false
  for cell in cells {
    if cell.row == rows[0] && cell.scope == Some("col") {
      header = true
    }
  }
  let output = StringBuilder()
  if !header {
    write_table_header_separator(output, count, empty_header=true)
  }
  for row_index, row in rows {
    output.write_string("|")
    for offset in 0..<count {
      output.write_string(" ")
      output.write_string(
        positions.get((row, first_col + offset)).unwrap_or(""),
      )
      output.write_string(" |")
    }
    output.write_string("\n")
    if row_index == 0 && header {
      write_table_header_separator(output, count)
    }
  }
  Some(output.to_string().trim_end().to_owned())
}

///|
priv suberror SheetTileReadError {
  SheetTileReadError(String)
}

///|
priv struct MarkdownSheetTextOwner {
  root : Int32
  table_cell : Bool
}

///|
priv struct MarkdownSheetTextPosition {
  tile : Int32
  root : Int32
  standalone_prose : Bool
}

///|
priv struct MarkdownSheetTextOrder {
  mut previous : MarkdownSheetTextPosition?
  mut empty_separator : Bool
}

///|
// Both structured and guessed output must account for the original text
// before a gridless table can replace the legacy index. Table cells use
// their own value and line-break rules.
fn sheet_table_text_is_covered(
  content : @render.TextContent,
  tile : Int32,
  order : MarkdownSheetTextOrder,
) -> Bool {
  let owners : Array[MarkdownSheetTextOwner?] = Array::make(
    content.nodes.length(), None,
  )
  for index, node in content.nodes {
    if node.parent == -1 {
      owners[index] = match node.kind {
        "paragraph" | "heading" | "table" | "list" =>
          Some({ root: index, table_cell: false })
        _ => None
      }
    } else if node.parent >= 0 && node.parent < index &&
      owners[node.parent] is Some(owner) {
      owners[index] = match content.nodes[node.parent].kind {
        "table" if node.kind == "cell" =>
          Some({ ..owner, table_cell: content.nodes[owner.root].kind == "table" })
        "table" if node.kind == "caption" => Some(owner)
        "list" if node.kind == "item" => Some(owner)
        "table" | "list" => None
        _ if node.kind != "figure" => Some(owner)
        _ => None
      }
    }
  }
  let mut previous_root = -1
  let mut previous_node = -1
  for index, run in content.runs {
    if run.text.is_empty() {
      // The legacy index starts every nonempty tile's run sequence with a
      // break, even if its first run has no text. An empty tile with no
      // runs contributes nothing. Keep the separator until visible text.
      let separator = if index == 0 { 2 } else { run.separator }
      let cell = owners.get(run.node) is Some(Some({ table_cell: true, .. }))
      if order.previous is Some(_) && separator != 0 && !cell {
        order.empty_separator = true
      }
      continue
    }
    guard owners.get(run.node) is Some(Some(owner)) && owner.root >= previous_root else {
      return false
    }
    let root = content.nodes[owner.root]
    let standalone_prose = is_root_prose_paragraph(root) ||
      (root.kind == "heading" && root.quote == 0)
    if order.empty_separator && order.previous is Some(previous) {
      // Separate ordinary roots render as distinct blocks. A caption or
      // list renderer can instead combine text from several leaf nodes.
      // Do not select it when a separator may be absorbed by that block.
      guard previous.standalone_prose && standalone_prose &&
        (previous.tile != tile || previous.root != owner.root) else {
        return false
      }
    }
    order.previous = Some({ tile, root: owner.root, standalone_prose })
    order.empty_separator = false
    if !owner.table_cell && (
        markdown_trim_prose(run.text).length() != run.text.length() ||
        run.text.contains("\r") || run.text.contains("\n") ||
        (owner.root == previous_root && run.node < previous_node) ||
        (run.node == previous_node && run.separator != 0 && run.separator != 1)
      ) {
      return false
    }
    previous_root = owner.root
    previous_node = run.node
  }
  true
}

///|
// An index can carry text the drawing path does not expose. Preserve the
// legacy selection when the recorded sequence cannot be verified exactly.
fn sheet_index_matches_drawing(
  document : @core.Document,
  index : String?,
  drawn : Array[@core.IndexRun],
) -> Bool {
  guard index is Some(hash) else { return true }
  let cached = @core.decode_text_index(document.part(hash)) catch {
    _ => return false
  }
  cached == drawn
}

///|
fn markdown_sheet_blocks(
  document : @core.Document,
  view : @core.View,
  options : MarkdownOptions,
  resolve : (String) -> @core.ObjectResources? raise,
  related : RelatedTables?,
  emit_picture~ : ((ImagePlacement) -> String)? = None,
) -> Array[String]? raise {
  let tiles = if !view.tiles.is_empty() {
    [
      for tile in view.tiles => tile
    ]
  } else {
    match view.tiles_ref {
      Some(hash) => @core.decode_tile_index(document.part(hash))
      None => []
    }
  }
  tiles.sort_by((a, b) => {
    if a.y == b.y {
      a.x.compare(b.x)
    } else {
      a.y.compare(b.y)
    }
  })
  let size = if view.tile_size > 0.0 { view.tile_size } else { 2048.0 }
  let cells : Array[MarkdownSheetCell] = []
  let positions : Map[(Int32, Int32), Int32] = Map([])
  let complete_positions : Map[(Int32, Int32), Bool] = Map([])
  let other : Array[String] = []
  let track_list_edges = tiles.length() > 1
  let mut previous_tile_list : (Int, MarkdownListEdge)? = None
  let mut has_positioned_table = false
  let table_text_covered = Ref::Ref(true)
  let text_order : MarkdownSheetTextOrder = {
    previous: None,
    empty_separator: false,
  }
  let drawn_index : Array[@core.IndexRun] = []
  let table_rendered = Ref::Ref(false)
  let budget = @render.TextExtractionBudget::new()
  let plan_sheet_data = related is Some(writer) &&
    !writer.files_only &&
    view.tiles.length() == 1 &&
    view.tiles_ref is None
  let plan_sheet_alt = view.tiles.length() == 1 && view.tiles_ref is None
  let mut sheet_alt : SheetFigureAlt? = None
  let mut sheet_data : MarkdownSheetData? = None
  for tile_index, tile in tiles {
    let resources = match resolve(tile.object) {
      Some(value) => value
      None => raise SheetTileReadError(tile.object)
    }
    let (content, image_containers) = if plan_sheet_alt &&
      resources.object.ops.length() <= 32768 {
      let proof = SheetImageProof::new()
      let (source, origins, containers) = @render.extract_text_with_bounded_media_origins(
        resources, hash => {
          let child = resolve(hash)
          if child is Some(value) {
            proof.remember(hash, value)
          }
          child
        },
      )
      if origins is Some(complete) {
        sheet_alt = Some({ resources, source, origins: complete, containers, proof })
      }
      (source, containers)
    } else {
      @render.extract_text_with_image_containers(resources, resolve, budget)
    }
    let kept : Array[@render.TextRun] = []
    for run in content.runs {
      if run.x >= 0.0 && run.x < size && run.y >= 0.0 && run.y < size {
        kept.push(run)
      }
    }
    let clipped = { ..content, runs: kept, }
    let entries = @render.table_cell_values(clipped)
    let complete_values : Map[(Int32, Int32), String] = Map([])
    if !clipped.links.is_empty() {
      for entry in entries {
        if entry.complete {
          let cell = entry.cell
          complete_values[(cell.row, cell.col)] = cell.text
        }
      }
    }
    let links = markdown_table_links(clipped, -1, options, complete_values~)
    // Compare complete values with the legacy drawing projection before reusing
    // its links. A wrapped, clipped or truncated label must not replace the value.
    let legacy_nodes = [
      for node in clipped.nodes => if node.kind == "cell" {
        { ..node, data: None, }
      } else {
        node
      }
    ]
    let legacy_texts : Map[(Int32, Int32), String] = Map([])
    for cell in @render.table_cells({ ..clipped, nodes: legacy_nodes, }) {
      legacy_texts[(cell.row, cell.col)] = cell.text
    }
    for entry in entries {
      let cell = entry.cell
      let pos = (cell.row, cell.col)
      let linked = if !entry.complete || legacy_texts.get(pos) == Some(cell.text) {
        links.get(pos)
      } else {
        None
      }
      let item : MarkdownSheetCell = {
        row: cell.row,
        col: cell.col,
        cols: cell.cols,
        scope: cell.scope,
        text: markdown_format_cell_value(cell.text, linked, preserve_value=entry.complete),
      }
      match positions.get(pos) {
        None => {
          positions[pos] = cells.length()
          complete_positions[pos] = entry.complete
          cells.push(item)
        }
        Some(index) =>
          // A clipped legacy cell still has a structural node but no runs.
          // Do not let that empty placeholder hide the value owned by a later
          // tile. Authoritative complete values (including empty strings) and
          // the first nonempty legacy value retain their existing precedence.
          if !complete_positions.get(pos).unwrap_or(false) &&
            (entry.complete || (cells[index].text == "" && item.text != "")) {
            cells[index] = item
            complete_positions[pos] = entry.complete
          }
      }
    }
    let unscoped : Array[@render.TextRun] = []
    for run in kept {
      if !markdown_sheet_cell_owner(clipped, run) {
        unscoped.push(run)
      }
    }
    if !unscoped.is_empty() || clipped.nodes.any(node => node.kind == "table") {
      let outside = populated_table_cells(
        { ..clipped, runs: unscoped, }, image_containers,
      )
      has_positioned_table = has_positioned_table || outside.nodes.any(node =>
        node.kind == "cell" && node.row is Some(_) && node.col is Some(_) &&
        node.parent >= 0 && outside.nodes[node.parent].kind == "table")
      let list_edges : MarkdownLayerListEdges = { first: None, last: None, }
      let index = MarkdownTextIndex::new(outside)
      let structured_selected = if plan_sheet_data || sheet_alt is Some(_) {
        Some(Ref::Ref(false))
      } else {
        None
      }
      let tile_blocks = content_blocks(
        index,
        options,
        list_edges=if track_list_edges { Some(list_edges) } else { None },
        table_rendered=Some(table_rendered),
        prose_preserved=if cells.is_empty() && !has_positioned_table {
          Some(table_text_covered)
        } else {
          None
        },
        structured_selected~,
      )
      // A sheet grid can coexist with guessed non-cell prose. Rebuilding
      // that prose from the marks would replace text from the guess path.
      if structured_selected is Some(selected) && selected.val {
        let figures = if plan_sheet_data { sheet_data_figures(outside) } else { [] }
        if !figures.is_empty() || sheet_alt is Some(_) {
          sheet_data = Some({ index, figures, })
        }
      }
      previous_tile_list = append_markdown_block_group(
        other, tile_blocks, list_edges, previous_tile_list,
      )
    }
    if table_text_covered.val && cells.is_empty() && !has_positioned_table {
      table_text_covered.val = sheet_table_text_is_covered(clipped, tile_index, text_order)
      if table_text_covered.val && view.text_index is Some(_) {
        for i, run in kept {
          drawn_index.push({
            a: tile.x,
            b: tile.y,
            ordinal: run.ordinal,
            separator: if i == 0 { 2 } else { run.separator },
            text: run.text,
          })
        }
      }
    }
    if !table_text_covered.val || !cells.is_empty() || has_positioned_table {
      drawn_index.clear()
    }
  }
  let grid = markdown_sheet_grid(cells)
  let accepted = match grid {
    None if !cells.is_empty() =>
      raise MarkdownError("sheet table exceeds output limits")
    None if has_positioned_table && !other.is_empty() => Some(other)
    None if table_rendered.val && table_text_covered.val &&
      sheet_index_matches_drawing(document, view.text_index, drawn_index) =>
      Some(other)
    None => None
    Some(_) => Some(other)
  }
  guard accepted is Some(blocks) else { return None }
  let blocks = if sheet_data is Some(plan) {
    let (overrides, caption, picture) = if grid is Some(_) && sheet_alt is Some(alt) {
      alt.blocks(document, size, plan.figures, want_picture=emit_picture is Some(_)) catch {
        _ => (Map([]), None, None)
      }
    } else {
      (Map([]), None, None)
    }
    plan.render_blocks(
      blocks, view, options, related, overrides, caption, picture, emit_picture,
    )
  } else {
    blocks
  }
  Some(if grid is Some(table) { [table, ..blocks] } else { blocks })
}
