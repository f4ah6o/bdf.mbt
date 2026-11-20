///|
priv struct SheetDataCaption {
  position : Int32
  id : String
  origin : Array[Int32]
  literal : String
  mut seen : Bool
  mut ambiguous : Bool
}

///|
priv struct SheetImageProof {
  children : Map[String, @core.ObjectResources]
  mut retained_bytes : Int
  mut visits : Int
  mut remaining_bytes : Int
  mut rejected : Bool
  mut caption : SheetDataCaption?
}

///|
fn SheetImageProof::new() -> SheetImageProof {
  { children: Map([]), retained_bytes: 0, visits: 16,
    remaining_bytes: 32768, rejected: false, caption: None }
}

///|
fn SheetImageProof::remember(
  self : SheetImageProof,
  hash : String,
  child : @core.ObjectResources,
) -> Unit {
  if self.rejected || self.children.contains(hash) {
    return
  }
  let bytes = child.object.ops.length()
  if self.children.length() >= 15 || bytes > 32768 - self.retained_bytes {
    self.rejected = true
    return
  }
  self.children[hash] = child
  self.retained_bytes += bytes
}

///|
fn SheetImageProof::charge(
  self : SheetImageProof,
  resources : @core.ObjectResources,
) -> Bool {
  let bytes = resources.object.ops.length()
  if self.rejected || self.visits == 0 || bytes > self.remaining_bytes {
    self.rejected = true
    return false
  }
  self.visits -= 1
  self.remaining_bytes -= bytes
  true
}

///|
priv struct SheetFigureAlt {
  resources : @core.ObjectResources
  source : @render.TextContent
  origins : Array[@render.FigureOrigin]
  containers : Map[Int32, Bool]
  proof : SheetImageProof
}

///|
fn sheet_figure_in_tile(node : @render.TextNode, size : Double) -> Bool {
  node.kind == "figure" && node.parent == -1 && node.quote == 0 &&
  !node.code && node.alt is Some(alt) && alt != "" &&
  node.bounds is Some(bounds) && bounds.width > 0.0 && bounds.height > 0.0 &&
  bounds.x >= 0.0 && bounds.y >= 0.0 &&
  bounds.x + bounds.width <= size && bounds.y + bounds.height <= size
}

///|
fn sheet_data_caption(
  source : @render.TextContent,
  origins : Array[@render.FigureOrigin],
  figures : Array[(Int32, String)],
  size : Double,
) -> SheetDataCaption? {
  guard figures.length() == 1 else { return None }
  let (position, id) = figures[0]
  guard source.nodes.get(position) is Some(node) &&
    node.data == Some(id) && sheet_figure_in_tile(node, size) &&
    node.alt is Some(payload) && !payload.contains("://") &&
    !payload.to_lower().contains("www.") && !payload.contains("@") &&
    markdown_figure_alt_literal(payload) is Some(literal) else {
    return None
  }
  let paths : Map[String, Bool] = Map([])
  let nodes : Map[Int32, Bool] = Map([])
  let mut origin = None
  for entry in origins {
    let path = figure_path_key(entry.path)
    if paths.contains(path) || nodes.contains(entry.node) {
      return None
    }
    paths[path] = true
    nodes[entry.node] = true
    if entry.node == position {
      origin = Some(entry.path)
    }
  }
  origin.map(origin => { position, id, origin, literal, seen: false, ambiguous: false })
}

///|
fn SheetFigureAlt::picture(
  self : SheetFigureAlt,
  size : Double,
  images : Array[ImagePlacement],
  owners : Array[Int32],
) -> (Int32, ImagePlacement)? {
  guard images is [image] && owners is [owner] &&
    self.source.nodes.get(owner) is Some(node) &&
    node.kind == "figure" && node.parent == -1 && node.quote == 0 &&
    !node.code && node.data is None &&
    node.alt is Some(alt) && alt == image.alt && alt.trim() != "" &&
    alt.iter().all(ch => ch.is_ascii_alphabetic() || ch.is_ascii_digit() || ch == ' ') &&
    !size.is_inf() &&
    image.x0 >= 0.0 && image.y0 >= 0.0 && image.x1 <= size && image.y1 <= size &&
    image.x1 > image.x0 && image.y1 > image.y0 else {
    return None
  }
  // The owner lookup already matched the placement's exact origin. Reject
  // multiple origin records for that node as well as content in the figure.
  let origin_count = self.origins.fold(init=0, (count, entry) =>
    if entry.node == owner { count + 1 } else { count },
  )
  guard origin_count == 1 &&
    !self.source.nodes.any(child => child.parent == owner) &&
    !self.source.runs.any(run => run.node == owner) else {
    return None
  }
  Some((owner, image))
}

///|
fn SheetFigureAlt::blocks(
  self : SheetFigureAlt,
  document : @core.Document,
  size : Double,
  data_figures : Array[(Int32, String)],
  want_picture~ : Bool,
) -> (Map[Int32, Array[String]], SheetDataCaption?, (Int32, ImagePlacement)?) raise {
  let blocks : Map[Int32, Array[String]] = Map([])
  let caption = sheet_data_caption(self.source, self.origins, data_figures, size)
  // The first slice leaves list tightness and quote/code grouping to the
  // original path. Only a sheet with independently rendered root blocks
  // can acquire a new block here.
  guard !self.proof.rejected &&
    (caption is Some(_) || self.source.nodes.any(node =>
      node.data is None && sheet_figure_in_tile(node, size))) &&
    !self.source.nodes.any(node => node.parent == -1 &&
      (node.kind == "list" || node.quote > 0 || node.code)) else {
    return (blocks, None, None)
  }
  self.proof.caption = caption
  let images : Array[ImagePlacement] = []
  let state = { actual_text: false }
  let warnings = collect_images(
    document, self.resources, (1.0, 0.0, 0.0, 1.0, 0.0, 0.0), 0, images,
    nested_figures=true, order_state=state, sheet_proof=Some(self.proof),
  )
  guard !self.proof.rejected && !state.actual_text && warnings.is_empty() else {
    return (blocks, None, None)
  }
  let owners = figure_image_nodes(self.source, self.origins, images, false)
  let matched : Map[Int32, Bool] = Map([])
  for owner in owners {
    if owner < 0 || !self.containers.contains(owner) {
      return (blocks, None, None)
    }
    matched[owner] = true
  }
  guard matched.length() == self.containers.length() else { return (blocks, None, None) }
  let alternatives : Map[Int32, Array[String]] = Map([])
  append_image_free_figure_alternatives(
    self.source, self.origins, owners, self.containers, alternatives,
  )
  for index, node in self.source.nodes {
    if node.data is None && sheet_figure_in_tile(node, size) &&
      alternatives.get(index) is Some(alt) {
      blocks[index] = alt
    }
  }
  let caption = caption.filter(item =>
    item.seen && !item.ambiguous && !matched.contains(item.position),
  )
  let picture = if want_picture { self.picture(size, images, owners) } else { None }
  (blocks, caption, picture)
}
