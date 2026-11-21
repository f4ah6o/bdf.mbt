///|
/// Formula V1 rejects unsupported input instead of drawing substituted text.
pub suberror FormulaError {
  FormulaError(String)
}

///|
/// A caller-provided glyph in em units, with positive advance and a closed
/// polygon outline in baseline-relative coordinates (positive Y is down).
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
  run : Array[@core.ObjectGlyph]
  bounds : InkBounds
}

///|
fn Layout::place_glyph(
  self : Layout,
  symbol : Char,
  depth : Int32,
  scale : Double,
  x : Double,
  y : Double,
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
  let x = Float::from_double(x)
  let y = Float::from_double(y)
  self.run.push({ path: placement.path_ref, x, y, })
  self.bounds.include_outline(placement.outline, x, y)
  placement.advance
}

///|
fn Layout::sequence(
  self : Layout,
  atoms : Array[Atom],
  depth : Int32,
  scale : Double,
  start_x : Double,
  baseline : Double,
) -> Double raise FormulaError {
  let mut x = start_x
  for a in atoms {
    let operator_space = if a.symbol == '+' { scale * 0.125 } else { 0.0 }
    x += operator_space
    x += self.place_glyph(a.symbol, depth, scale, x, baseline)
    let smaller = scale * 0.7
    let above = match a.superscript {
      None => 0.0
      Some(group) =>
        self.sequence(group, depth + 1, smaller, x, baseline - scale * 0.6)
    }
    let below = match a.subscript {
      None => 0.0
      Some(group) =>
        self.sequence(group, depth + 1, smaller, x, baseline + scale * 0.4)
    }
    x += Double::max(above, below) + operator_space
  }
  x - start_x
}

///|
/// Lay out the restricted ASCII expression as a path-only object. Supply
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
    run: [],
    bounds,
  }
  let width = layout.sequence(atoms, 0, size, 0.0, 0.0)
  object.fill_color(0x000000ffU)
  object.fill_path_run(0, layout.run)
  let (x, y, w, h) = bounds.wire_bbox()
  object.set_bbox(x, y, w, h)
  {
    bytes: object.encode(),
    width,
    height: Double::max(0.0, -bounds.min_y),
    depth: Double::max(0.0, bounds.max_y),
  }
}
