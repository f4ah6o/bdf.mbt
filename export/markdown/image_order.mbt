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
  let grouped : Map[Int32, Array[String]] = {}
  let moved : Map[Int32, Bool] = {}
  let matched_images : Map[Int32, Bool] = Map([])
  // Preserve content_blocks' legacy guess-text fallback when structured output
  // is empty but text exists (for example, text inside a figure).
  let structured = structured_blocks(content, options)
  let can_order = !structured.is_empty() || content.runs.is_empty()
  for index, image in images {
    if image.origin is Some(path) {
      let key = figure_path_key(path)
      if !ambiguous.contains(key) &&
        roots.get(key) is Some(node_index) &&
        content.nodes.get(node_index) is Some(node) &&
        node.kind == "figure" &&
        node.parent == -1 {
        if related is Some(_) {
          matched_images[node_index] = true
        }
        if (can_order || (related is Some(_) && node.data is Some(_))) &&
          node_children(content.nodes, node_index).is_empty() &&
          runs_for(content, node_index).is_empty() {
          let entries = grouped.get(node_index).unwrap_or([])
          entries.push(markdown[index])
          grouped[node_index] = entries
          moved[index] = true
        }
      }
    }
  }
  let with_related = match related {
    Some(csv) =>
      related_figure_blocks(csv, content, matched_images, grouped, options)
    None => false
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
