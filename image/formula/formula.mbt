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
fn Layout::resolve_glyph(
  self : Layout,
  symbol : Char,
) -> Glyph raise FormulaError {
  match self.glyphs.get(symbol) {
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
}

///|
fn Layout::resolve_placement(
  self : Layout,
  symbol : Char,
  cache_depth : Int32,
  scale : Double,
) -> Placement raise FormulaError {
  let key = (symbol, cache_depth)
  match self.paths.get(key) {
    Some(placement) => placement
    None => {
      let glyph = self.resolve_glyph(symbol)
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
}

///|
fn Layout::place_glyph_at_slot(
  self : Layout,
  symbol : Char,
  depth : Int32,
  scale : Double,
  x : Double,
  y : Double,
  bounds : InkBounds,
  slot : Int32,
) -> Double raise FormulaError {
  let placement = self.resolve_placement(symbol, depth, scale)
  self.entries[slot] = (placement.path_ref, placement.outline, x, y)
  bounds.include_outline(
    placement.outline,
    Float::from_double(x),
    Float::from_double(y),
  )
  placement.advance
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
  let placement = self.resolve_placement(symbol, depth, scale)
  self.entries.push((placement.path_ref, placement.outline, x, y))
  bounds.include_outline(
    placement.outline,
    Float::from_double(x),
    Float::from_double(y),
  )
  placement.advance
}

///|
fn Layout::stretched_delimiter(
  self : Layout,
  symbol : Char,
  scale : Double,
  inner_bounds : InkBounds,
  baseline : Double,
) -> (Int32, @core.Path, Double, Double) raise FormulaError {
  let glyph = self.resolve_glyph(symbol)
  let (gy_min, gy_max) = outline_y_bounds(glyph.outline)
  let glyph_h = Double::max(0.1, gy_max - gy_min)
  let target_h = (inner_bounds.max_y - inner_bounds.min_y) + scale * 0.16
  let scale_y = Double::min(scale * 4.0, Double::max(scale, target_h / glyph_h))
  let scale_x = scale * (1.0 + 0.15 * (scale_y / scale - 1.0))
  let outline = scaled_outline_xy(glyph.outline, scale_x, scale_y)
  let path_ref = self.object.add_path(@core.Inline(outline))
  let inner_mid = (inner_bounds.min_y + inner_bounds.max_y) / 2.0
  let dy = baseline + inner_mid - ((gy_min + gy_max) / 2.0) * scale_y
  (path_ref, outline, glyph.advance * scale_x, dy)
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
      Group(open_ch, close_ch, inner, explicit_stretch) => {
        let open_slot = self.entries.length()
        self.entries.push((0, { verbs: b"", coordinates: [] }, 0.0, 0.0))
        let inner_start = self.entries.length()
        let inner_bounds = new_bounds()
        let inner_w = self.sequence(inner, depth, scale, 0.0, 0.0, inner_bounds)
        let inner_end = self.entries.length()
        let inner_span = inner_bounds.max_y - inner_bounds.min_y
        let needs_stretch = if explicit_stretch {
          let (oy0, oy1) = outline_y_bounds(self.resolve_glyph(open_ch).outline)
          let (cy0, cy1) = outline_y_bounds(
            self.resolve_glyph(close_ch).outline,
          )
          let base_span = Double::min(oy1 - oy0, cy1 - cy0) * scale
          let base_top = Double::min(oy0, cy0) * scale
          let base_bot = Double::max(oy1, cy1) * scale
          inner_span > base_span * 1.05 ||
          inner_bounds.min_y < base_top ||
          inner_bounds.max_y > base_bot
        } else {
          inner_span > scale * 1.3 ||
          -inner_bounds.min_y > scale * 1.1 ||
          inner_bounds.max_y > scale * 0.45
        }
        if !needs_stretch {
          let open_w = self.place_glyph_at_slot(
            open_ch, depth, scale, x, baseline, bounds, open_slot,
          )
          self.shift_entries(
            inner_start,
            inner_end,
            x + open_w,
            baseline,
            bounds,
          )
          let close_w = self.place_glyph(
            close_ch,
            depth,
            scale,
            x + open_w + inner_w,
            baseline,
            bounds,
          )
          x += open_w + inner_w + close_w
        } else {
          let (open_ref, open_outline, open_w, open_y) = self.stretched_delimiter(
            open_ch, scale, inner_bounds, baseline,
          )
          self.entries[open_slot] = (open_ref, open_outline, x, open_y)
          bounds.include_outline(
            open_outline,
            Float::from_double(x),
            Float::from_double(open_y),
          )
          self.shift_entries(
            inner_start,
            inner_end,
            x + open_w,
            baseline,
            bounds,
          )
          let (close_ref, close_outline, close_w, close_y) = self.stretched_delimiter(
            close_ch, scale, inner_bounds, baseline,
          )
          let close_x = x + open_w + inner_w
          self.entries.push((close_ref, close_outline, close_x, close_y))
          bounds.include_outline(
            close_outline,
            Float::from_double(close_x),
            Float::from_double(close_y),
          )
          x = close_x + close_w
        }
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
      Sqrt(index_opt, radicand) => {
        let rad_start = self.entries.length()
        let rad_bounds = new_bounds()
        let rad_w = self.sequence(
          radicand, depth, scale, 0.0, 0.0, rad_bounds,
        )
        let rad_end = self.entries.length()
        let mut idx_w = 0.0
        let idx_start = self.entries.length()
        let idx_bounds = new_bounds()
        if index_opt is Some(index_atoms) {
          idx_w = self.sequence(
            index_atoms,
            depth + 1,
            scale * 0.55,
            0.0,
            0.0,
            idx_bounds,
          )
        }
        let idx_end = self.entries.length()
        let rad_top = Double::min(rad_bounds.min_y, -scale * 0.55)
        let rad_bottom = Double::max(rad_bounds.max_y, 0.0)
        let t = scale * 0.055
        let bar_top = rad_top - scale * 0.14 - t
        let bar_bottom = bar_top + t
        let y_bot = rad_bottom + scale * 0.04
        let y_hook = bar_top + (y_bot - bar_top) * 0.55
        let surd_w = scale * 0.55
        let rad_pad_left = scale * 0.08
        let rad_pad_right = scale * 0.08
        let x0 = 0.0
        let x1 = surd_w * 0.22
        let x2 = surd_w * 0.48
        let x3 = surd_w
        let x4 = surd_w + rad_pad_left + rad_w + rad_pad_right
        let r = (v : Double) => Float::from_double(v).to_double()
        let surd_path : @core.Path = {
          verbs: b"\x00\x01\x01\x01\x01\x01\x01\x01\x01\x04",
          coordinates: [
            r(x0),
            r(y_hook + t * 0.5),
            r(x1 + t * 0.4),
            r(y_hook - t * 0.4),
            r(x2),
            r(y_bot - t * 1.4),
            r(x3 - t * 0.5),
            r(bar_top),
            r(x4),
            r(bar_top),
            r(x4),
            r(bar_bottom),
            r(x3 + t * 0.35),
            r(bar_bottom),
            r(x2 + t * 0.3),
            r(y_bot),
            r(x1 - t * 0.3),
            r(y_hook + t * 0.4),
          ],
        }
        let surd_x = x + Double::max(0.0, idx_w - surd_w * 0.42)
        if index_opt is Some(_) {
          let idx_dx = surd_x + surd_w * 0.42 - idx_w
          let idx_dy = baseline + y_hook - scale * 0.12 - idx_bounds.max_y
          self.shift_entries(idx_start, idx_end, idx_dx, idx_dy, bounds)
        }
        self.shift_entries(
          rad_start,
          rad_end,
          surd_x + surd_w + rad_pad_left,
          baseline,
          bounds,
        )
        let surd_ref = self.object.add_path(@core.Inline(surd_path))
        self.entries.push((surd_ref, surd_path, surd_x, baseline))
        bounds.include_outline(
          surd_path,
          Float::from_double(surd_x),
          Float::from_double(baseline),
        )
        x = surd_x + x4 + scale * 0.06
        x += self.scripts(a, depth, scale, x, baseline, bounds)
      }
      LargeOp(op_ch) => {
        let op_scale = scale * 1.35
        let placement = self.resolve_placement(op_ch, -depth - 1, op_scale)
        let (gy_min, gy_max) = outline_y_bounds(placement.outline)
        let axis_y = baseline - scale * 0.25
        let op_y = axis_y - (gy_min + gy_max) / 2.0
        if op_ch == '\u222b' {
          self.entries.push((placement.path_ref, placement.outline, x, op_y))
          bounds.include_outline(
            placement.outline,
            Float::from_double(x),
            Float::from_double(op_y),
          )
          x += placement.advance
          x += self.scripts(a, depth, scale, x, baseline, bounds) + scale * 0.10
        } else {
          let op_slot = self.entries.length()
          self.entries.push((0, { verbs: b"", coordinates: [] }, 0.0, 0.0))
          let smaller = scale * 0.7
          let sup_start = self.entries.length()
          let sup_bounds = new_bounds()
          let sup_w = match a.superscript {
            None => 0.0
            Some(group) =>
              self.sequence(group, depth + 1, smaller, 0.0, 0.0, sup_bounds)
          }
          let sub_start = self.entries.length()
          let sub_bounds = new_bounds()
          let sub_w = match a.subscript {
            None => 0.0
            Some(group) =>
              self.sequence(group, depth + 1, smaller, 0.0, 0.0, sub_bounds)
          }
          let sub_end = self.entries.length()
          let slot_w = Double::max(
            placement.advance,
            Double::max(sup_w, sub_w),
          )
          let op_x = x + (slot_w - placement.advance) / 2.0
          self.entries[op_slot] = (placement.path_ref, placement.outline, op_x, op_y)
          bounds.include_outline(
            placement.outline,
            Float::from_double(op_x),
            Float::from_double(op_y),
          )
          if a.superscript is Some(_) {
            let sup_dx = x + (slot_w - sup_w) / 2.0
            let sup_dy = op_y + gy_min - scale * 0.10 - sup_bounds.max_y
            self.shift_entries(sup_start, sub_start, sup_dx, sup_dy, bounds)
          }
          if a.subscript is Some(_) {
            let sub_dx = x + (slot_w - sub_w) / 2.0
            let sub_dy = op_y + gy_max + scale * 0.10 - sub_bounds.min_y
            self.shift_entries(sub_start, sub_end, sub_dx, sub_dy, bounds)
          }
          x += slot_w + scale * 0.12
        }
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
