///|
priv struct ImageOrderState {
  mut actual_text : Bool
}

///|
fn figure_path_key(path : Array[Int32]) -> String {
  path.map(index => index.to_string()).join("/")
}

///|
// Only exact, unique origins of standalone root figures may move an image.
// No coordinates, text-run ordinals, hashes, or figure-array offsets are identities.
fn ordered_figure_blocks(
  content : @render.TextContent,
  origins : Array[@render.FigureOrigin],
  images : Array[ImagePlacement],
  markdown : Array[String],
  options : MarkdownOptions,
  related~ : RelatedTables? = None,
) -> Array[String] {
  let roots : Map[String, Int32] = {}
  let ambiguous : Map[String, Bool] = {}
  for origin in origins {
    let key = figure_path_key(origin.path)
    if roots.contains(key) {
      ambiguous[key] = true
    }
    roots[key] = origin.node
  }
  let grouped : Map[Int32, Array[String]] = Map([])
  let moved : Map[Int32, Bool] = Map([])
  let image_roots : Array[(Int32, Int32)] = []
  let matched_images : Map[Int32, Bool] = Map([])
  for index, image in images {
    if image.origin is Some(path) {
      let key = figure_path_key(path)
      if !ambiguous.contains(key) &&
        roots.get(key) is Some(node_index) &&
        content.nodes.get(node_index) is Some(node) &&
        node.kind == "figure" &&
        node.parent == -1 {
        image_roots.push((node_index, index))
        matched_images[node_index] = true
      }
    }
  }
  let occupied = if related is Some(_) {
    related_figure_occupancy(content, matched_images)
  } else {
    []
  }
  let associated = match related {
    Some(csv) => related_figure_chains(csv, content, occupied)
    None => []
  }
  let mut with_related = false
  for index in 0..<associated.length() {
    if associated[index] && content.nodes[index].parent == -1 {
      with_related = true
      break
    }
  }
  // Preserve content_blocks' legacy guess-text fallback when structured output
  // is empty but text exists (for example, text inside a figure).
  let structured = structured_blocks(content, options)
  let can_order = !structured.is_empty() || content.runs.is_empty()
  for (node_index, index) in image_roots {
    if with_related ||
      (
        can_order &&
        node_children(content.nodes, node_index).is_empty() &&
        runs_for(content, node_index).is_empty()
      ) {
      let entries = grouped.get(node_index).unwrap_or([])
      let mut entry = markdown[index]
      if with_related && entry != "" {
        let prefix = "![" + image_alt(images[index].alt) + "]"
        if entry.has_prefix(prefix) {
          let alt = if entries.any(existing => existing != "") {
            ""
          } else {
            markdown_escape(
              content.nodes[node_index].alt.unwrap_or("").trim().to_string(),
            )
          }
          entry = "![" + alt + "]" + entry[prefix.length():].to_owned()
        }
      }
      entries.push(entry)
      grouped[node_index] = entries
      moved[index] = true
    }
  }
  if with_related && related is Some(csv) {
    related_figure_blocks(
      csv, content, occupied, associated, grouped, options, can_order,
    )
  }
  let blocks = if moved.is_empty() && !with_related {
    content_blocks(content, options)
  } else {
    structured_blocks(content, options, figures=grouped)
  }
  for index, entry in markdown {
    if !moved.contains(index) && entry != "" {
      blocks.push(entry)
    }
  }
  blocks
}
