///|
priv struct MarkdownSheetData {
  index : MarkdownTextIndex
  figures : Array[(Int32, String)]
}

///|
fn sheet_data_figures(content : @render.TextContent) -> Array[(Int32, String)] {
  guard content.nodes.any(node => {
    node.parent == -1 && node.kind == "figure" && node.data is Some(_)
  }) else {
    return []
  }
  let owners = FixedArray::make(content.nodes.length(), -1)
  for index, node in content.nodes {
    if node.parent == -1 && node.kind == "figure" && node.data is Some(_) {
      owners[index] = index
    } else if node.kind != "figure" && node.parent >= 0 && node.parent < index {
      owners[index] = owners[node.parent]
    }
  }
  let occupied = FixedArray::make(content.nodes.length(), false)
  for run in content.runs {
    if !run.alt_text && run.node >= 0 && run.node < content.nodes.length() {
      let owner = owners[run.node]
      if owner >= 0 && !markdown_trim_prose(run.text).is_empty() {
        occupied[owner] = true
      }
    }
  }
  [
    for index, node in content.nodes if occupied[index] && node.data is Some(id) => {
      (index, id)
    }
  ]
}

///|
fn MarkdownSheetData::render_blocks(
  self : MarkdownSheetData,
  blocks : Array[String],
  view : @core.View,
  options : MarkdownOptions,
  related : RelatedTables?,
  overrides : Map[Int32, Array[String]],
  caption : SheetDataCaption?,
  picture : (Int32, ImagePlacement)?,
  emit_picture : ((ImagePlacement) -> String)?,
) -> Array[String] {
  if !self.figures.is_empty() && related is Some(writer) {
    // Parsed manifests enforce unique IDs, but callers can assemble a Document.
    let unique : Map[String, Bool] = Map([])
    for table in writer.document.manifest.tables {
      unique[table.id] = !unique.contains(table.id)
    }
    for (position, id) in self.figures {
      if unique.get(id) == Some(true) &&
        writer.tables.get(id) is Some(table) &&
        table.view == view.id &&
        table.page == 0L {
        let table_blocks = writer.blocks(id)
        if !table_blocks.is_empty() {
          overrides[position] = if caption is Some(label) &&
            label.position == position && label.id == id {
            [label.literal, ..table_blocks]
          } else {
            table_blocks
          }
        }
      }
    }
  }
  // Publish an image only after the accepted sheet's existing DATA evaluation.
  if picture is Some((position, image)) && emit_picture is Some(emit) &&
    !overrides.contains(position) {
    let block = emit(image)
    if block != "" {
      overrides[position] = [block]
    }
  }
  if overrides.is_empty() {
    blocks
  } else {
    // Reuse the existing structure order and recompute list adjacency with
    // the tables that actually emitted text. Empty results stay invisible.
    structured_blocks(self.index, options, overrides~)
  }
}
