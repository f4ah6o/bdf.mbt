///|
priv struct SheetImageProof {
  children : Map[String, @core.ObjectResources]
  mut retained_bytes : Int
  mut visits : Int
  mut remaining_bytes : Int
  mut rejected : Bool
}

///|
fn SheetImageProof::new() -> SheetImageProof {
  { children: Map([]), retained_bytes: 0, visits: 16,
    remaining_bytes: 32768, rejected: false }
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
fn sheet_figure_alt_in_tile(node : @render.TextNode, size : Double) -> Bool {
  node.kind == "figure" && node.parent == -1 && node.quote == 0 &&
  !node.code && node.data is None && node.alt is Some(alt) && alt != "" &&
  node.bounds is Some(bounds) && bounds.width > 0.0 && bounds.height > 0.0 &&
  bounds.x >= 0.0 && bounds.y >= 0.0 &&
  bounds.x + bounds.width <= size && bounds.y + bounds.height <= size
}

///|
fn SheetFigureAlt::blocks(
  self : SheetFigureAlt,
  document : @core.Document,
  size : Double,
) -> Map[Int32, Array[String]] raise {
  let blocks : Map[Int32, Array[String]] = Map([])
  // The first slice leaves list tightness and quote/code grouping to the
  // original path. Only a sheet with independently rendered root blocks
  // can acquire a new block here.
  guard !self.proof.rejected && self.source.nodes.any(node => sheet_figure_alt_in_tile(node, size)) &&
    !self.source.nodes.any(node => node.parent == -1 &&
      (node.kind == "list" || node.quote > 0 || node.code)) else {
    return blocks
  }
  let images : Array[ImagePlacement] = []
  let state = { actual_text: false }
  let warnings = collect_images(
    document, self.resources, (1.0, 0.0, 0.0, 1.0, 0.0, 0.0), 0, images,
    nested_figures=true, order_state=state, sheet_proof=Some(self.proof),
  )
  guard !self.proof.rejected && !state.actual_text && warnings.is_empty() else {
    return blocks
  }
  let owners = figure_image_nodes(self.source, self.origins, images, false)
  let matched : Map[Int32, Bool] = Map([])
  for owner in owners {
    if owner < 0 || !self.containers.contains(owner) {
      return blocks
    }
    matched[owner] = true
  }
  guard matched.length() == self.containers.length() else { return blocks }
  let alternatives : Map[Int32, Array[String]] = Map([])
  append_image_free_figure_alternatives(
    self.source, self.origins, owners, self.containers, alternatives,
  )
  for index, node in self.source.nodes {
    if sheet_figure_alt_in_tile(node, size) && alternatives.get(index) is Some(alt) {
      blocks[index] = alt
    }
  }
  blocks
}
