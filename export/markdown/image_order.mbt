///|
priv struct StandaloneMarkdownImage {
  node : Int32
  block : String
  mut placed : Bool
}

///|
// Every accepted direct FillText emits exactly one run. Validate the whole
// stream before using the existing node of the run following the image.
fn standalone_image_anchor(
  commands : Array[@render.Command],
  source : @render.TextContent,
) -> Int32? {
  let mut run_index = 0
  let mut image_run = -1
  for index, command in commands {
    match command {
      @render.FillText(text, x, y, advance) => {
        guard source.runs.get(run_index) is Some(run) &&
          run.ordinal == run_index && !run.alt_text &&
          run.text == text && run.x == x && run.y == y && run.advance == advance else {
          return None
        }
        run_index += 1
      }
      @render.Image(_, _, _, w, h) => {
        guard image_run < 0 && run_index > 0 && w > 0.0 && h > 0.0 &&
          commands.get(index - 2) is Some(@render.Mark(11, "")) &&
          commands.get(index - 1) is Some(@render.Mark(0, "")) &&
          commands.get(index + 1) is Some(@render.Mark(0, "")) else {
          return None
        }
        let mut next = index + 2
        while commands.get(next) is Some(@render.Font(_, _) | @render.FillColor(_)) {
          next += 1
        }
        guard commands.get(next) is Some(@render.FillText(text, _, _, _)) &&
          text.trim() != "" else {
          return None
        }
        image_run = run_index
      }
      @render.Mark(0 | 1 | 2 | 3 | 5 | 6 | 7 | 8 | 9 | 11 | 12, _)
      | @render.Font(_, _)
      | @render.FillColor(_)
      | @render.FillRect(_, _, _, _)
      | @render.Link(_, _, _, _, _) => ()
      _ => return None
    }
  }
  guard run_index == source.runs.length() &&
    source.runs.get(image_run) is Some(run) &&
    source.nodes.get(run.node) is Some(node) &&
    is_root_prose_paragraph(node) else {
    return None
  }
  for index in 0..<image_run {
    if source.runs[index].node == run.node {
      return None
    }
  }
  Some(run.node)
}

///|
priv struct ImageOrderState {
  mut actual_text : Bool
}

///|
fn figure_path_key(path : Array[Int32]) -> String {
  path.map(index => index.to_string()).join("/")
}

///|
priv struct RelatedFigureOrder {
  image_nodes : Array[Int32]
  visible : Array[Bool]
  occupied : Array[Bool]
  associated : Array[Bool]
}

///|
// Only exact, unique figure-command origins may move an image. Coordinates,
// text-run ordinals, hashes and figure-array offsets are not identities.
fn figure_image_nodes(
  content : @render.TextContent,
  origins : Array[@render.FigureOrigin],
  images : Array[ImagePlacement],
  nested : Bool,
) -> Array[Int32] {
  let roots : Map[String, Int32] = Map([])
  let ambiguous : Map[String, Bool] = Map([])
  for origin in origins {
    let key = figure_path_key(origin.path)
    if roots.contains(key) {
      ambiguous[key] = true
    }
    roots[key] = origin.node
  }
  images.map(image => {
    if image.origin is Some(path) {
      let key = figure_path_key(path)
      if !ambiguous.contains(key) &&
        roots.get(key) is Some(index) &&
        content.nodes.get(index) is Some(node) &&
        node.kind == "figure" &&
        (nested || node.parent == -1) {
        return index
      }
    }
    -1
  })
}

///|
fn related_figure_order(
  content : @render.TextContent,
  origins : Array[@render.FigureOrigin],
  images : Array[ImagePlacement],
  related : RelatedTables,
) -> RelatedFigureOrder? {
  if !content.nodes.any(node => {
      node.kind == "figure" &&
      node.data is Some(id) &&
      related.tables.contains(id)
    }) {
    return None
  }
  let roots = Array::make(content.nodes.length(), -1)
  let visible = Array::make(content.nodes.length(), false)
  let show_children = Array::make(content.nodes.length(), false)
  for index, node in content.nodes {
    if node.parent == -1 {
      if node.kind == "figure" || node.kind == "list" {
        roots[index] = index
        visible[index] = true
      }
    } else if roots[node.parent] >= 0 {
      let parent = content.nodes[node.parent]
      if (
          node.kind == "figure" &&
          (parent.kind == "figure" || parent.kind == "item")
        ) ||
        (node.kind == "item" && parent.kind == "list") {
        roots[index] = roots[node.parent]
        visible[index] = show_children[node.parent]
      }
    }
    show_children[index] = visible[index] &&
      (
        node.kind != "figure" ||
        markdown_trim_prose(node.alt.unwrap_or("")).is_empty()
      )
  }
  let image_nodes = figure_image_nodes(content, origins, images, true)
  let matched : Map[Int32, Bool] = Map([])
  for index, node in image_nodes {
    if node >= 0 && roots[node] >= 0 {
      matched[node] = true
    } else {
      image_nodes[index] = -1
    }
  }
  let occupied = related_figure_occupancy(content, matched)
  let associated = Array::make(content.nodes.length(), false)
  let mut any = false
  for index = content.nodes.length() - 1; index >= 0; index = index - 1 {
    if roots[index] >= 0 && occupied[index] {
      let node = content.nodes[index]
      if node.kind == "figure" &&
        node.data is Some(id) &&
        related.tables.contains(id) {
        associated[index] = true
        any = true
      }
      if associated[index] && node.parent >= 0 {
        associated[node.parent] = true
      }
    }
  }
  if any {
    for index, node in image_nodes {
      if node >= 0 {
        let root = roots[node]
        if content.nodes[root].kind == "list" && !associated[root] {
          image_nodes[index] = -1
        }
      }
    }
    Some({ image_nodes, visible, occupied, associated, })
  } else {
    None
  }
}

///|
fn ordered_figure_blocks(
  content : @render.TextContent,
  origins : Array[@render.FigureOrigin],
  images : Array[ImagePlacement],
  markdown : Array[String],
  options : MarkdownOptions,
  related~ : RelatedTables? = None,
  figure_order~ : RelatedFigureOrder? = None,
  text_only_figures~ : Bool = false,
  standalone_node~ : Int32? = None,
  figure_alt_source~ : (@render.TextContent, Map[Int32, Bool])? = None,
  outside_figures~ : Int = 0,
  list_edges~ : MarkdownLayerListEdges? = None,
  embedded_bold~ : MarkdownEmbeddedBold? = None,
) -> Array[String] {
  let grouped : Map[Int32, Array[String]] = Map([])
  let moved : Map[Int32, Bool] = Map([])
  let emitted_alt : Map[Int32, Bool] = Map([])
  let image_nodes = match figure_order {
    Some(order) => order.image_nodes
    None => figure_image_nodes(content, origins, images, false)
  }
  // Preserve content_blocks' legacy guess-text fallback when structured output
  // is empty but text exists (for example, text inside a figure).
  let text_index = MarkdownTextIndex::new(content)
  let structured = structured_blocks(text_index, options)
  let can_order = !structured.is_empty() || content.runs.is_empty()
  for index, node_index in image_nodes {
    if node_index < 0 {
      continue
    }
    if figure_order is Some(order) && !order.visible[node_index] {
      moved[index] = true
      continue
    }
    if figure_order is Some(_) ||
      (
        can_order &&
        text_index.children(node_index).is_empty() &&
        text_index.runs_for(node_index).is_empty()
      ) {
      let entries = grouped.get(node_index).unwrap_or([])
      let mut entry = markdown[index]
      if figure_order is Some(_) && entry != "" {
        let prefix = "![" + image_alt(images[index].alt) + "]"
        if entry.has_prefix(prefix) {
          let alt = if emitted_alt.contains(node_index) {
            ""
          } else {
            markdown_escape(
              markdown_trim_prose(content.nodes[node_index].alt.unwrap_or("")).to_owned(),
            )
          }
          entry = "![" + alt + "]" + entry[prefix.length():].to_owned()
          emitted_alt[node_index] = true
        }
      }
      entries.push(entry)
      grouped[node_index] = entries
      moved[index] = true
    }
  }
  if figure_order is Some(order) && related is Some(csv) {
    related_figure_blocks(csv, text_index, order, grouped, options, can_order)
  }
  let ordinary_page = moved.is_empty() && figure_order is None
  let recover_paragraphs = ordinary_page && text_only_figures &&
    images.is_empty() && !structured.is_empty()
  // Use only the unchanged probe to adopt structured output. Media ownership
  // comes from the original extract, before running text is removed.
  if !structured.is_empty() && figure_order is None &&
    figure_alt_source is Some((source, image_containers)) {
    append_image_free_figure_alternatives(
      source, origins, image_nodes, image_containers, grouped, outside_figures~,
    )
  }
  let standalone = if ordinary_page && grouped.is_empty() &&
    can_order && images.length() == 1 && images[0].alt == "" &&
    markdown[0] != "" && standalone_node is Some(node) {
    Some({ node, block: markdown[0], placed: false })
  } else {
    None
  }
  let blocks = if ordinary_page && grouped.is_empty() {
    content_blocks(
      text_index,
      options,
      list_edges~,
      embedded_bold~,
      text_only_figures=recover_paragraphs, standalone~,
    )
  } else {
    structured_blocks(
      text_index, options, overrides=grouped, list_edges~, embedded_bold~,
      text_only_figures=recover_paragraphs,
    )
  }
  if standalone is Some(image) && image.placed {
    moved[0] = true
  }
  for index, entry in markdown {
    if !moved.contains(index) && entry != "" {
      blocks.push(entry)
      if list_edges is Some(edges) {
        edges.last = None
      }
    }
  }
  blocks
}
