///|
/// Formula layout rejects unsupported input instead of drawing substituted text.
pub suberror FormulaError {
  FormulaError(String)
}

///|
/// A caller-provided glyph in em units, with positive advance and a closed
/// contour outline in baseline-relative coordinates (positive Y is down).
pub(all) struct Glyph {
  advance : Double
  outline : @core.Path
}

///|
/// A self-contained BOBJ part, left baseline at (0, 0). Width is the logical
/// advance. Height and depth describe the unpadded drawn point envelope.
pub(all) struct FormulaObject {
  width : Double
  height : Double
  depth : Double
  bytes : Bytes
}

///|
priv struct Placement {
  path_ref : Int32
  outline : @core.Path
  advance : Double
}

///|
priv struct Layout {
  provider : (Char) -> Glyph?
  object : @core.ObjectBuilder
  paths : Map[(Char, Int32), Placement]
  glyphs : Map[Char, Glyph]
  entries : Array[(Int32, @core.Path, Double, Double)]
}

///|
fn Layout::place_glyph(
  self : Layout,
  symbol : Char,
  depth : Int32,
  scale : Double,
  x : Double,
  y : Double,
  bounds : InkBounds,
) -> Double raise FormulaError {
  let key = (symbol, depth)
  let placement = match self.paths.get(key) {
    Some(placement) => placement
    None => {
      let glyph = match self.glyphs.get(symbol) {
        Some(glyph) => glyph
        None => {
          guard (self.provider)(symbol) is Some(glyph) else {
            raise FormulaError("missing supplied glyph: " + symbol.to_string())
          }
          guard glyph.advance >= 0.001 && glyph.advance <= 4.0 else {
            raise FormulaError("invalid glyph advance")
          }
          validate_outline(glyph.outline)
          // Copy the outline before another caller invocation can mutate it.
          let glyph = {
            ..glyph,
            outline: {
              ..glyph.outline,
              coordinates: glyph.outline.coordinates.copy(),
            },
          }
          self.glyphs[symbol] = glyph
          glyph
        }
      }
      let outline = scaled_outline(glyph.outline, scale)
      let placement = {
        outline,
        path_ref: self.object.add_path(@core.Inline(outline)),
        advance: glyph.advance * scale,
      }
      self.paths[key] = placement
      placement
    }
  }
  self.entries.push((placement.path_ref, placement.outline, x, y))
  bounds.include_outline(
    placement.outline,
    Float::from_double(x),
    Float::from_double(y),
  )
  placement.advance
}

///|
fn Layout::scripts(
  self : Layout,
  atom : Atom,
  depth : Int32,
  scale : Double,
  x : Double,
  baseline : Double,
  bounds : InkBounds,
) -> Double raise FormulaError {
  let smaller = scale * 0.7
  let above = match atom.superscript {
    None => 0.0
    Some(group) =>
      self.sequence(group, depth + 1, smaller, x, baseline - scale * 0.6, bounds)
  }
  let below = match atom.subscript {
    None => 0.0
    Some(group) =>
      self.sequence(group, depth + 1, smaller, x, baseline + scale * 0.4, bounds)
  }
  Double::max(above, below)
}

///|
fn Layout::shift_entries(
  self : Layout,
  start : Int32,
  end : Int32,
  dx : Double,
  dy : Double,
  bounds : InkBounds,
) -> Unit {
  for i in start..<end {
    let (path_ref, outline, ex, ey) = self.entries[i]
    let nx = ex + dx
    let ny = ey + dy
    self.entries[i] = (path_ref, outline, nx, ny)
    bounds.include_outline(
      outline,
      Float::from_double(nx),
      Float::from_double(ny),
    )
  }
}

///|
fn Layout::sequence(
  self : Layout,
  atoms : Array[Atom],
  depth : Int32,
  scale : Double,
  start_x : Double,
  baseline : Double,
  bounds : InkBounds,
) -> Double raise FormulaError {
  let mut x = start_x
  for a in atoms {
    match a.kind {
      Symbol(ch, is_binary_op) => {
        let operator_space = if is_binary_op { scale * 0.125 } else { 0.0 }
        x += operator_space
        x += self.place_glyph(ch, depth, scale, x, baseline, bounds)
        x += self.scripts(a, depth, scale, x, baseline, bounds) + operator_space
      }
      Group(inner) => {
        x += self.place_glyph('(', depth, scale, x, baseline, bounds)
        x += self.sequence(inner, depth, scale, x, baseline, bounds)
        x += self.place_glyph(')', depth, scale, x, baseline, bounds)
        x += self.scripts(a, depth, scale, x, baseline, bounds)
      }
      Frac(num, den) => {
        let frac_depth = depth + 1
        let frac_scale = scale * 0.7
        let num_start = self.entries.length()
        let num_bounds = new_bounds()
        let num_w = self.sequence(
          num,
          frac_depth,
          frac_scale,
          0.0,
          0.0,
          num_bounds,
        )
        let den_start = self.entries.length()
        let den_bounds = new_bounds()
        let den_w = self.sequence(
          den,
          frac_depth,
          frac_scale,
          0.0,
          0.0,
          den_bounds,
        )
        let den_end = self.entries.length()
        let margin = scale * 0.06
        let pad = scale * 0.08
        let content_w = Double::max(num_w, den_w)
        let bar_w = content_w + pad * 2.0
        let rule_h = scale * 0.05
        let axis_y = baseline - scale * 0.25
        let rule_top = axis_y - rule_h / 2.0
        let rule_bottom = axis_y + rule_h / 2.0
        let gap = scale * 0.12
        let num_dx = x + margin + pad + (content_w - num_w) / 2.0
        let num_dy = rule_top - gap - num_bounds.max_y
        let den_dx = x + margin + pad + (content_w - den_w) / 2.0
        let den_dy = rule_bottom + gap - den_bounds.min_y
        self.shift_entries(num_start, den_start, num_dx, num_dy, bounds)
        self.shift_entries(den_start, den_end, den_dx, den_dy, bounds)
        let bw = Float::from_double(bar_w).to_double()
        let rh = Float::from_double(rule_h).to_double()
        let bar_path : @core.Path = {
          verbs: b"\x00\x01\x01\x01\x04",
          coordinates: [0.0, 0.0, bw, 0.0, bw, rh, 0.0, rh],
        }
        let bar_ref = self.object.add_path(@core.Inline(bar_path))
        let bar_x = x + margin
        self.entries.push((bar_ref, bar_path, bar_x, rule_top))
        bounds.include_outline(
          bar_path,
          Float::from_double(bar_x),
          Float::from_double(rule_top),
        )
        x += bar_w + margin * 2.0
        x += self.scripts(a, depth, scale, x, baseline, bounds)
      }
    }
  }
  x - start_x
}

///|
/// Lay out the restricted TeX expression as a path-only object. Supply
/// all glyphs explicitly. No text instructions, font resources, or host I/O.
/// Size is in BDF units and must be in [1, 256].
pub fn layout_object(
  input : String,
  size : Double,
  glyph : (Char) -> Glyph?,
) -> FormulaObject raise {
  guard size >= 1.0 && size <= 256.0 else {
    raise FormulaError("formula size must be between 1 and 256")
  }
  let atoms = parse(input)
  let object = @core.ObjectBuilder::new()
  let bounds = new_bounds()
  let layout : Layout = {
    provider: glyph,
    object,
    paths: Map([]),
    glyphs: Map([]),
    entries: [],
  }
  let width = layout.sequence(atoms, 0, size, 0.0, 0.0, bounds)
  let run : Array[@core.ObjectGlyph] = layout.entries.map(entry => {
    let (path, _, ex, ey) = entry
    { path, x: Float::from_double(ex), y: Float::from_double(ey), }
  })
  object.fill_color(0x000000ffU)
  object.fill_path_run(0, run)
  let (x, y, w, h) = bounds.wire_bbox()
  object.set_bbox(x, y, w, h)
  {
    bytes: object.encode(),
    width,
    height: Double::max(0.0, -bounds.min_y),
    depth: Double::max(0.0, bounds.max_y),
  }
}
