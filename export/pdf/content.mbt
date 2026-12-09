///|
/// The graphics state that Canvas save/restore keeps.
priv struct PdfGState {
  mut matrix : @render.Matrix
  mut conic_transform_exact : Bool
  mut fill_color : Int32
  mut stroke_color : Int32
  mut fill_paint : Int32?
  mut stroke_paint : Int32?




  mut dash : String
  mut alpha : Double
  mut smooth : Bool
  mut font_index : Int32
  mut font_size : Double
  mut align : Int32
  mut spacing : Double
}

///|
fn PdfGState::new() -> PdfGState {
  {
    matrix: (1.0, 0.0, 0.0, 1.0, 0.0, 0.0),
    conic_transform_exact: true,
    fill_color: 0x000000ffU.reinterpret_as_int(),
    stroke_color: 0x000000ffU.reinterpret_as_int(),
    fill_paint: None,
    stroke_paint: None,




    dash: "[] 0 d",
    alpha: 1.0,
    smooth: true,
    font_index: -1,
    font_size: 12.0,
    align: 0,
    spacing: 0.0,
  }
}

///|
priv struct ContentState {
  out : StringBuilder
  document : @core.Document
  resources : PdfResources
  height : Double
  annots : Array[Int32]
  mut gs : PdfGState
  stack : Array[PdfGState]
  warnings : Array[String]
  mut gradient_warned : Bool
  mut mask_warned : Bool
  mut masking : Int32
  mut group_depth : Int32
  /// Whether the text sits on a grid of fixed cells, as the text of a form
  /// does: each character is then drawn on the cell it fills.
  grid_text : Bool
  /// Whether the text form counts the ambiguous characters of East Asia as
  /// two columns wide.
  ambiguous : Bool
}

///|
fn pdf_mul(a : @render.Matrix, b : @render.Matrix) -> @render.Matrix {
  let (a0, a1, a2, a3, a4, a5) = a
  let (b0, b1, b2, b3, b4, b5) = b
  (
    a0 * b0 + a2 * b1,
    a1 * b0 + a3 * b1,
    a0 * b2 + a2 * b3,
    a1 * b2 + a3 * b3,
    a0 * b4 + a2 * b5 + a4,
    a1 * b4 + a3 * b5 + a5,
  )
}

///|
fn pdf_point(m : @render.Matrix, x : Double, y : Double) -> (Double, Double) {
  let (a, b, c, d, e, f) = m
  (a * x + c * y + e, b * x + d * y + f)
}

///|
fn ContentState::op(self : ContentState, text : String) -> Unit {
  self.out.write_string(text)
  self.out.write_string("\n")
}

///|
fn ContentState::save(self : ContentState) -> Unit {
  // The graphics state has mutable fields; saving its reference would let
  // changes inside the scope leak into our state after the PDF Q operator.
  self.stack.push({ ..self.gs, })
  self.op("q")
}

///|
fn ContentState::restore(self : ContentState) -> Unit {
  if self.stack.length() > 0 {
    self.gs = self.stack.pop().unwrap()
  }
  self.op("Q")
}

///|
fn ContentState::alpha_prefix(self : ContentState) -> String {
  if self.gs.alpha < 0.999 {
    let name = self.resources.alpha_gs(self.gs.alpha)
    "q\n/" + name + " gs\n"
  } else {
    ""
  }
}

///|
fn ContentState::alpha_suffix(self : ContentState) -> String {
  if self.gs.alpha < 0.999 {
    "Q\n"
  } else {
    ""
  }
}

///|
fn paint_first_color(paint : @core.Paint) -> Int32? {
  match paint {
    @core.Gradient(_, _, stops) =>
      if stops.length() == 0 {
        None
      } else {
        Some(stops[0].color)
      }
    @core.Pattern(_, _, _) => None
  }
}

///|
fn paint_last_color(paint : @core.Paint) -> Int32? {
  match paint {
    @core.Gradient(_, _, stops) =>
      if stops.length() == 0 {
        None
      } else {
        let mut best = stops[0].color
        let mut best_luminance = 4.0
        for stop in stops {
          let value = stop.color.reinterpret_as_uint()
          let alpha = (value & 0xffU).reinterpret_as_int()
          if alpha == 0 {
            continue
          }
          let r = ((value >> 24) & 0xffU).to_double()
          let g = ((value >> 16) & 0xffU).to_double()
          let b = ((value >> 8) & 0xffU).to_double()
          let luminance = (r * 0.299 + g * 0.587 + b * 0.114) / 255.0
          if luminance < best_luminance {
            best_luminance = luminance
            best = stop.color
          }
        }
        Some(best)
      }
    @core.Pattern(_, _, _) => None
  }
}

///|
fn path_of(
  state : ContentState,
  resources : @core.ObjectResources,
  index : Int32,
) -> @core.Path? {
  if index < 0 || index >= resources.paths.length() {
    return None
  }
  match resources.paths[index] {
    @core.Inline(path) => Some(path)
    @core.External(hash, at) => {
      let bytes = state.document.part(hash) catch { _ => return None }
      let paths = @core.decode_path_collection(bytes) catch { _ => return None }
      if at < 0 || at >= paths.length() {
        None
      } else {
        Some(paths[at])
      }
    }
  }
}

///|
// Pinned vector/internal/export/pen.go uses Canvas sweep semantics.
fn pdf_ellipse_sweep(start : Double, end : Double, ccw : Bool) -> Double {
  let tau = 2.0 * @math.PI
  let span = if ccw { start - end } else { end - start }
  let wrapped = span % tau
  let sweep = if span >= tau {
    tau
  } else if wrapped < 0.0 {
    wrapped + tau
  } else {
    wrapped
  }
  if ccw {
    -sweep
  } else {
    sweep
  }
}

///|
fn pdf_arc_point(
  out : StringBuilder,
  x : Double,
  y : Double,
  op : String,
) -> Unit {
  out.write_string(pdf_decimal_operand(x))
  out.write_char(' ')
  out.write_string(pdf_decimal_operand(y))
  out.write_string(op)
}

///|
fn path_ops(path : @core.Path) -> String {
  let out = StringBuilder()
  let has_ellipse = path.verbs.iter().any(verb => verb == b'\x06')
  // Match the pinned pen before any operand establishes a current point.
  let coordinates = path.coordinates
  let a = if has_ellipse &&
    coordinates.iter().any(x => x.is_nan() || x.is_inf()) {
    coordinates.map(x => if x.is_nan() || x.is_inf() { 0.0 } else { x })
  } else {
    coordinates
  }
  let operand = if has_ellipse { pdf_decimal_operand } else { num }
  let mut i = 0
  let mut cx = 0.0
  let mut cy = 0.0
  let mut sx = 0.0
  let mut sy = 0.0
  let mut has_point = false
  let mut has_segment = false
  let mut closed = false
  for verb in path.verbs {
    let command = verb.to_int()
    if has_ellipse && !has_point {
      // Establish the implicit subpath origin before the first segment.
      // In the pinned pen a leading line only moves, while curves start
      // at their first control point and ArcTo starts at its first point.
      match command {
        1 | 2 | 3 | 7 => {
          if command == 7 && a[i + 4] < 0.0 {
            i += 5
            continue
          }
          cx = a[i]
          cy = a[i + 1]
          sx = cx
          sy = cy
          has_point = true
          pdf_arc_point(out, cx, cy, " m\n")
          if command == 1 {
            i += 2
            continue
          }
          if command == 7 {
            pdf_arc_point(out, cx, cy, " l\n")
            has_segment = true
            i += 5
            continue
          }
        }
        _ => ()
      }
    }
    match command {
      0 => {
        has_point = true
        has_segment = false
        closed = false
        cx = a[i]
        cy = a[i + 1]
        sx = cx
        sy = cy
        out.write_string(operand(cx) + " " + operand(cy) + " m\n")
        i += 2
      }
      1 => {
        has_point = true
        has_segment = true
        closed = false
        cx = a[i]
        cy = a[i + 1]
        out.write_string(operand(cx) + " " + operand(cy) + " l\n")
        i += 2
      }
      2 => {
        has_point = true
        has_segment = true
        closed = false
        let qx = a[i]
        let qy = a[i + 1]
        let x = a[i + 2]
        let y = a[i + 3]
        let c1x = cx + (qx - cx) * 2.0 / 3.0
        let c1y = cy + (qy - cy) * 2.0 / 3.0
        let c2x = x + (qx - x) * 2.0 / 3.0
        let c2y = y + (qy - y) * 2.0 / 3.0
        out.write_string(
          operand(c1x) +
          " " +
          operand(c1y) +
          " " +
          operand(c2x) +
          " " +
          operand(c2y) +
          " " +
          operand(x) +
          " " +
          operand(y) +
          " c\n",
        )
        cx = x
        cy = y
        i += 4
      }
      3 => {
        has_point = true
        has_segment = true
        closed = false
        out.write_string(
          operand(a[i]) +
          " " +
          operand(a[i + 1]) +
          " " +
          operand(a[i + 2]) +
          " " +
          operand(a[i + 3]) +
          " " +
          operand(a[i + 4]) +
          " " +
          operand(a[i + 5]) +
          " c\n",
        )
        cx = a[i + 4]
        cy = a[i + 5]
        i += 6
      }
      4 => {
        if has_ellipse && !has_segment {
          continue
        }
        out.write_string("h\n")
        cx = sx
        cy = sy
        closed = has_point
        has_segment = false
      }
      5 => {
        let x = a[i]
        let y = a[i + 1]
        let w = a[i + 2]
        let h = a[i + 3]
        out.write_string(
          operand(x) +
          " " +
          operand(y) +
          " " +
          operand(w) +
          " " +
          operand(h) +
          " re\n",
        )
        cx = x
        cy = y
        if has_ellipse {
          sx = x
          sy = y
        }
        has_point = true
        has_segment = false
        closed = true
        i += 4
      }
      6 => {
        let ex = a[i]
        let ey = a[i + 1]
        let rx = a[i + 2]
        let ry = a[i + 3]
        let rotation = a[i + 4]
        let start = a[i + 5]
        let sweep = pdf_ellipse_sweep(start, a[i + 6], a[i + 7] != 0.0)
        i += 8
        if rx < 0.0 || ry < 0.0 {
          continue
        }
        let sin = @math.sin(rotation)
        let cos = @math.cos(rotation)
        let point = fn(u : Double, v : Double) {
          let x = rx * u
          let y = ry * v
          (ex + x * cos - y * sin, ey + x * sin + y * cos)
        }
        let (ax, ay) = point(@math.cos(start), @math.sin(start))
        if has_point {
          if closed {
            pdf_arc_point(out, cx, cy, " m\n")
          }
          pdf_arc_point(out, ax, ay, " l\n")
        } else {
          pdf_arc_point(out, ax, ay, " m\n")
          sx = ax
          sy = ay
          has_point = true
        }
        closed = false
        has_segment = true
        if sweep == 0.0 || rx == 0.0 || ry == 0.0 {
          let end = start + sweep
          let (x, y) = point(@math.cos(end), @math.sin(end))
          pdf_arc_point(out, x, y, " l\n")
          cx = x
          cy = y
          continue
        }
        let segments = (sweep.abs() / (@math.PI / 2.0)).ceil().to_int()
        let step = sweep / segments.to_double()
        let k = 4.0 / 3.0 * @math.tan(step / 4.0)
        let mut angle = start
        for _ in 0..<segments {
          let next = angle + step
          let (s0, c0) = (@math.sin(angle), @math.cos(angle))
          let (s1, c1) = (@math.sin(next), @math.cos(next))
          let (u, v) = point(c0 - k * s0, s0 + k * c0)
          let (w, z) = point(c1 + k * s1, s1 - k * c1)
          let (x, y) = point(c1, s1)
          pdf_arc_point(out, u, v, " ")
          pdf_arc_point(out, w, z, " ")
          pdf_arc_point(out, x, y, " c\n")
          cx = x
          cy = y
          angle = next
        }
      }
      7 => {
        has_point = true
        has_segment = true
        closed = false
        let x = a[i + 2]
        let y = a[i + 3]
        out.write_string(operand(x) + " " + operand(y) + " l\n")
        cx = x
        cy = y
        i += 5
      }
      8 => {
        let x = a[i]
        let y = a[i + 1]
        let w = a[i + 2]
        let h = a[i + 3]
        out.write_string(
          operand(x) +
          " " +
          operand(y) +
          " " +
          operand(w) +
          " " +
          operand(h) +
          " re\n",
        )
        cx = x
        cy = y
        if has_ellipse {
          sx = x
          sy = y
        }
        has_point = true
        has_segment = false
        closed = true
        i += 5
      }
      _ => ()
    }
  }
  out.to_string()
}

///|
fn fill_solid(
  state : ContentState,
  color : Int32,
  path : String,
  rule : String,
) -> Unit {
  let prefix = state.alpha_prefix()
  if prefix != "" {
    state.out.write_string(prefix)
  }
  state.op(color_text(color) + " rg")
  state.out.write_string(path)
  state.op(rule)
  let suffix = state.alpha_suffix()
  if suffix != "" {
    state.out.write_string(suffix)
  }
}

///|
fn stroke_solid(state : ContentState, color : Int32, path : String) -> Unit {
  let prefix = state.alpha_prefix()
  if prefix != "" {
    state.out.write_string(prefix)
  }
  state.op(color_text(color) + " RG")
  state.out.write_string(path)
  state.op("S")
  let suffix = state.alpha_suffix()
  if suffix != "" {
    state.out.write_string(suffix)
  }
}

///|
fn fill_gradient(
  state : ContentState,
  paint : @core.Paint,
  path : String,
  rule : String,
) -> Bool {
  let name = state.resources.paint(paint, state.gs.matrix)
  if name == "" {
    return false
  }
  state.fill_pattern(name, path, rule)
  true
}

///|
fn ContentState::fill_pattern(
  state : ContentState,
  name : String,
  path : String,
  rule : String,
) -> Unit {
  state.op("q")
  if state.gs.alpha < 0.999 {
    state.op("/" + state.resources.alpha_gs(state.gs.alpha) + " gs")
  }
  state.op("/Pattern cs")
  state.op("/" + name + " scn")
  state.out.write_string(path)
  state.op(rule)
  state.op("Q")
}

///|
fn stroke_gradient(state : ContentState, paint : @core.Paint, path : String) -> Bool {
  let name = state.resources.paint(paint, state.gs.matrix)
  if name == "" {
    return false
  }
  state.op("q")
  if state.gs.alpha < 0.999 {
    state.op("/" + state.resources.alpha_gs(state.gs.alpha) + " gs")
  }
  state.op("/Pattern CS")
  state.op("/" + name + " SCN")
  state.out.write_string(path)
  state.op("S")
  state.op("Q")
  true
}

///|
fn fill_path(
  state : ContentState,
  resources : @core.ObjectResources,
  index : Int32,
  rule : Int32,
  allow_special_fill~ : Bool = false,
) -> Unit {
  let resolved = match path_of(state, resources, index) {
    Some(path) => path
    None => {
      state.warnings.push("a path could not be read")
      return
    }
  }
  let path = path_ops(resolved)
  let paint = state.gs.fill_paint
  if paint is Some(p) && p >= 0 && p < resources.paints.length() {
    let brush = resources.paints[p]
    let rule = if rule == 1 { "f*" } else { "f" }
    let name = if allow_special_fill {
      match brush {
        @core.Pattern(_, 0, _) => tile_fill_name(state, resources, brush, tile_rect_path(resolved))
        _ => conic_fill_name(state, brush, Some(resolved), None)
      }
    } else {
      ""
    }
    if name != "" {
      state.fill_pattern(name, path, rule)
      return
    }
    if fill_gradient(state, brush, path, rule) {
      return
    }
  }
  if paint is Some(p) && p >= 0 && p < resources.paints.length() {
    match resources.paints[p] {
      @core.Gradient(_, _, _) =>
        if !state.gradient_warned {
          state.warnings.push("gradients are approximated with a solid colour")
          state.gradient_warned = true
        }
      @core.Pattern(_, _, _) =>
        state.warnings.push("a pattern fill is drawn with its solid colour")
    }
  }
  let color = match paint {
    Some(p) if p >= 0 && p < resources.paints.length() =>
      match paint_last_color(resources.paints[p]) {
        Some(color) => color
        None => state.gs.fill_color
      }
    _ => state.gs.fill_color
  }
  fill_solid(state, color, path, if rule == 1 { "f*" } else { "f" })
}

///|
fn fill_rect(
  state : ContentState,
  resources : @core.ObjectResources,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  let path = num(x) + " " + num(y) + " " + num(w) + " " + num(h) + " re\n"
  let paint = state.gs.fill_paint
  if paint is Some(p) && p >= 0 && p < resources.paints.length() {
    let brush = resources.paints[p]
    let name = match brush {
      @core.Pattern(_, 0, _) => tile_fill_name(state, resources, brush, Some((x, y, w, h)))
      _ => conic_fill_name(state, brush, None, Some((x, y, w, h)))
    }
    if name != "" {
      state.fill_pattern(name, path, "f")
      return
    }
    if fill_gradient(state, brush, path, "f") {
      return
    }
  }
  if paint is Some(p) && p >= 0 && p < resources.paints.length() {
    match resources.paints[p] {
      @core.Gradient(_, _, _) =>
        if !state.gradient_warned {
          state.warnings.push("gradients are approximated with a solid colour")
          state.gradient_warned = true
        }
      @core.Pattern(_, _, _) => ()
    }
  }
  let color = match paint {
    Some(p) if p >= 0 && p < resources.paints.length() =>
      match paint_last_color(resources.paints[p]) {
        Some(color) => color
        None => state.gs.fill_color
      }
    _ => state.gs.fill_color
  }
  fill_solid(state, color, path, "f")
}

///|
fn stroke_with_paint(
  state : ContentState,
  resources : @core.ObjectResources,
  path : String,
) -> Unit {
  if state.gs.stroke_paint is Some(p) && p >= 0 && p < resources.paints.length() {
    if stroke_gradient(state, resources.paints[p], path) {
      return
    }
    if resources.paints[p] is @core.Gradient(_, _, _) && !state.gradient_warned {
      state.warnings.push("gradients are approximated with a solid colour")
      state.gradient_warned = true
    }
  }
  let color = match state.gs.stroke_paint {
    Some(p) if p >= 0 && p < resources.paints.length() =>
      match paint_first_color(resources.paints[p]) {
        Some(color) => color
        None => state.gs.stroke_color
      }
    _ => state.gs.stroke_color
  }
  stroke_solid(state, color, path)
}

///|
fn stroke_path(
  state : ContentState,
  resources : @core.ObjectResources,
  index : Int32,
) -> Unit {
  match path_of(state, resources, index) {
    Some(path) => stroke_with_paint(state, resources, path_ops(path))
    None => state.warnings.push("a path could not be read")
  }
}

///|
// Keep malformed or impractically large tracking from invalidating a content
// stream. PDF numbers cannot use exponent notation, even for finite values.
fn tracking_operand(value : Double) -> String {
  if !pdf_finite([value]) || value.abs() > 1000000.0 {
    return "0"
  }
  pdf_decimal_operand(value)
}

///|
fn pdf_decimal_operand(value : Double) -> String {
  let raw = num(value)
  if !raw.contains("e") && !raw.contains("E") {
    return raw
  }
  let digits : Array[Char] = []
  let mut negative = false
  let mut dot = false
  let mut point = 0
  let mut exponent = 0
  let mut in_exponent = false
  let mut exponent_negative = false
  for ch in raw {
    if ch == 'e' || ch == 'E' {
      in_exponent = true
    } else if in_exponent {
      if ch == '-' {
        exponent_negative = true
      } else if ch != '+' {
        exponent = exponent * 10 + ch.to_int() - 48
      }
    } else if ch == '-' {
      negative = true
    } else if ch == '.' {
      dot = true
    } else {
      digits.push(ch)
      if !dot {
        point += 1
      }
    }
  }
  point += if exponent_negative { -exponent } else { exponent }
  let out = StringBuilder()
  if negative {
    out.write_char('-')
  }
  if point <= 0 {
    out.write_string("0.")
    for _ in 0..<-point {
      out.write_char('0')
    }
  }
  for i in 0..<digits.length() {
    if i == point && point > 0 {
      out.write_char('.')
    }
    out.write_char(digits[i])
  }
  for _ in digits.length()..<point {
    out.write_char('0')
  }
  out.to_string()
}

///|
fn draw_text_command(
  state : ContentState,
  resources : @core.ObjectResources,
  text : String,
  x : Double,
  y : Double,
  advance : Double,
  stroke : Bool,
  drawing_only : Bool,
) -> Unit {
  if text == "" || state.gs.font_size <= 0.0 {
    return
  }
  let font = if state.gs.font_index >= 0 &&
    state.gs.font_index < resources.fonts.length() {
    Some(resources.fonts[state.gs.font_index])
  } else {
    None
  }
  let (name, encoded, width, index) = state.resources.encode_text(
    state.document,
    font,
    text,
  )
  let aligned_x = if state.gs.align == 1 {
    x - advance
  } else if state.gs.align == 2 {
    x - advance / 2.0
  } else {
    x
  }
  let paint = if stroke { state.gs.stroke_paint } else { state.gs.fill_paint }
  let color = if stroke { state.gs.stroke_color } else { state.gs.fill_color }
  let opacity = state.gs.alpha *
    (if paint is None { (color & 0xff).to_double() / 255.0 } else { 1.0 })
  let mut pattern = ""
  if paint is Some(p) && p >= 0 && p < resources.paints.length() {
    // Poppler does not paint shading patterns on stroked text reliably;
    // retain a visible solid stroke and report the approximation.
    if !stroke {
      pattern = state.resources.paint(resources.paints[p], state.gs.matrix)
    }
    if pattern == "" && resources.paints[p] is @core.Gradient(_, _, _) && !state.gradient_warned {
      state.warnings.push("gradients are approximated with a solid colour")
      state.gradient_warned = true
    }
  }
  if pattern != "" {
    state.op("q")
  }
  if opacity < 0.999 {
    state.op("q")
    state.op("/" + state.resources.alpha_gs(opacity) + " gs")
  }
  // Positioned glyphs have a separate logical run for text extraction.
  if drawing_only { state.op("/Span << /ActualText () >> BDC") }
  if stroke {
    if pattern != "" {
      state.op("/Pattern CS")
      state.op("/" + pattern + " SCN")
    } else {
      state.op(color_text(state.gs.stroke_color) + " RG")
    }
  } else {
    if pattern != "" {
      state.op("/Pattern cs")
      state.op("/" + pattern + " scn")
    } else {
      state.op(color_text(state.gs.fill_color) + " rg")
    }
  }
  // A run of a form fills the cells that the template gives it: every
  // character is drawn on its own cell, as wide as that cell, so that the
  // columns and the lines of the table meet whatever the widths of the font.
  if state.grid_text && index >= 0 && advance > 0.0 {
    draw_grid_run(state, name, index, text, aligned_x, y, advance, stroke)
  } else {
    // Tc is persistent PDF text state. Scope nonzero tracking so that a
    // following untracked run or fixed-cell form cannot inherit it. Preserve
    // the byte stream for the common zero-spacing case.
    let spacing = tracking_operand(state.gs.spacing)
    let tracked = !state.grid_text && spacing != "0"
    let natural_width = if width > 0 {
      width.to_double() / 1000.0 * state.gs.font_size
    } else {
      0.0
    }
    let fit_scale = if !tracked &&
      advance > 0.0 &&
      natural_width > advance * 1.005 {
      Double::max(advance / natural_width, 0.1)
    } else {
      1.0
    }
    let scaled = fit_scale < 0.999
    if tracked {
      state.op("q")
    }
    state.op("BT")
    if tracked {
      state.op(spacing + " Tc")
    }
    state.op(if stroke { "1 Tr" } else { "0 Tr" })
    state.op("/" + name + " " + num(state.gs.font_size) + " Tf")
    if scaled {
      state.op(num(fit_scale * 100.0) + " Tz")
    }
    state.op("1 0 0 -1 " + num(aligned_x) + " " + num(y) + " Tm")
    state.op(encoded + " Tj")
    if scaled {
      state.op("100 Tz")
    }
    state.op("ET")
    if tracked {
      state.op("Q")
    }
  }
  if drawing_only { state.op("EMC") }
  if opacity < 0.999 {
    state.op("Q")
  }
  if pattern != "" {
    state.op("Q")
  }
}

///|
/// Draw the text of a form on the cells of its grid: the run fills `advance`
/// points, and each character takes the columns that the text form gives it,
/// so a wide character takes two cells and a combining mark none. The
/// characters that share a scale are drawn together, which keeps a run of a
/// monospace font to one string.
fn draw_grid_run(
  state : ContentState,
  name : String,
  index : Int32,
  text : String,
  x : Double,
  y : Double,
  advance : Double,
  stroke : Bool,
) -> Unit {
  let font = state.resources.fonts[index]
  let glyphs = state.resources.char_glyphs(font, text)
  let mut columns = 0
  for ch in text {
    columns += @font_db.east_asian_width(ch, state.ambiguous)
  }
  if columns == 0 {
    state.op("BT")
    state.op(if stroke { "1 Tr" } else { "0 Tr" })
    state.op("/" + name + " " + num(state.gs.font_size) + " Tf")
    state.op("1 0 0 -1 " + num(x) + " " + num(y) + " Tm")
    state.op(state.resources.glyph_text(font, text).0 + " Tj")
    state.op("ET")
    return
  }
  let cell = advance / columns.to_double()
  let upem = font.parsed.metrics.units_per_em.to_double()
  let mut group = StringBuilder()
  let mut group_x = x
  let mut group_scale = -1.0
  let mut column = 0
  let mut position = 0
  for ch in text {
    let (glyph, units) = glyphs[position]
    position += 1
    let width = @font_db.east_asian_width(ch, state.ambiguous)
    let at = x + column.to_double() * cell
    column += width
    if glyph == 0 {
      // The font has no glyph for this character (the writer warns of it):
      // the run is broken here, so that the characters after it start again
      // on their own cell instead of drifting with the advances of the font.
      flush_grid_group(state, name, group, group_x, y, group_scale, stroke)
      group = StringBuilder()
      group_scale = -1.0
      continue
    }
    let natural = units.to_double() / upem * state.gs.font_size
    let scale = if width > 0 && natural > 0.0 {
      width.to_double() * cell / natural
    } else {
      group_scale
    }
    if group_scale < 0.0 || (scale - group_scale).abs() > 0.001 {
      flush_grid_group(state, name, group, group_x, y, group_scale, stroke)
      group = StringBuilder()
      group_x = at
      group_scale = scale
    }
    group.write_string(hex4(glyph))
  }
  flush_grid_group(state, name, group, group_x, y, group_scale, stroke)
}

///|
fn flush_grid_group(
  state : ContentState,
  name : String,
  group : StringBuilder,
  x : Double,
  y : Double,
  scale : Double,
  stroke : Bool,
) -> Unit {
  if group.is_empty() {
    return
  }
  let scaled = scale > 0.0 && (scale - 1.0).abs() > 0.001
  if scaled {
    state.op(num(scale * 100.0) + " Tz")
  }
  state.op("BT")
  state.op(if stroke { "1 Tr" } else { "0 Tr" })
  state.op("/" + name + " " + num(state.gs.font_size) + " Tf")
  state.op("1 0 0 -1 " + num(x) + " " + num(y) + " Tm")
  state.op("<" + group.to_string() + "> Tj")
  state.op("ET")
  if scaled {
    state.op("100 Tz")
  }
}

///|
fn link_rect(
  state : ContentState,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> String {
  let (x0, y0) = pdf_point(state.gs.matrix, x, y)
  let (x1, y1) = pdf_point(state.gs.matrix, x + w, y)
  let (x2, y2) = pdf_point(state.gs.matrix, x, y + h)
  let (x3, y3) = pdf_point(state.gs.matrix, x + w, y + h)
  let left = Double::min(Double::min(x0, x1), Double::min(x2, x3))
  let right = Double::max(Double::max(x0, x1), Double::max(x2, x3))
  let top = Double::min(Double::min(y0, y1), Double::min(y2, y3))
  let bottom = Double::max(Double::max(y0, y1), Double::max(y2, y3))
  "[" + num(left) + " " + num(top) + " " + num(right) + " " + num(bottom) + "]"
}

///|
fn write_object(
  state : ContentState,
  resources : @core.ObjectResources,
  depth : Int32,
  skip_page_flip : Bool,
) -> Unit {
  if depth > 32 {
    state.warnings.push("objects draw objects too deep")
    return
  }
  let commands = @render.compile_object(resources.object) catch {
    _ => {
      state.warnings.push("an object could not be read")
      return
    }
  }
  let mut first = skip_page_flip
  let mut drawing_only = false
  for command in commands {
    if state.masking > 0 {
      match command {
        @render.MaskBegin(_, _, _) => state.masking += 1
        @render.MaskEnd => {
          state.masking -= 1
          if state.masking == 0 {
            state.restore()
          }
        }
        _ => ()
      }
      continue
    }
    if first {
      first = false
      match command {
        @render.Transform(a, b, c, d, e, f) =>
          if a == 1.0 &&
            b == 0.0 &&
            c == 0.0 &&
            d == -1.0 &&
            e == 0.0 &&
            (f - state.height).abs() < 0.5 {
            continue
          }
        _ => ()
      }
    }
    match command {
      @render.Save => state.save()
      @render.Restore => state.restore()
      @render.Transform(a, b, c, d, e, f) => {
        let next = pdf_mul(state.gs.matrix, (a, b, c, d, e, f))
        if !pdf_finite([a, b, c, d, e, f]) || !pdf_matrix_finite(next) {
          state.gs.conic_transform_exact = false
          state.warnings.push(
            "a non-finite or overflowing transform is ignored",
          )
          continue
        }
        state.op(
          num(a) +
          " " +
          num(b) +
          " " +
          num(c) +
          " " +
          num(d) +
          " " +
          num(e) +
          " " +
          num(f) +
          " cm",
        )
        state.keep_conic_transform([a, b, c, d, e, f])
        state.gs.matrix = next
      }
      @render.Translate(x, y) => {
        let next = pdf_mul(state.gs.matrix, (1.0, 0.0, 0.0, 1.0, x, y))
        if !pdf_finite([x, y]) || !pdf_matrix_finite(next) {
          state.gs.conic_transform_exact = false
          state.warnings.push(
            "a non-finite or overflowing translation is ignored",
          )
          continue
        }
        state.op("1 0 0 1 " + num(x) + " " + num(y) + " cm")
        state.keep_conic_transform([x, y])
        state.gs.matrix = next
      }
      @render.Scale(x, y) => {
        let next = pdf_mul(state.gs.matrix, (x, 0.0, 0.0, y, 0.0, 0.0))
        if !pdf_finite([x, y]) || !pdf_matrix_finite(next) {
          state.gs.conic_transform_exact = false
          state.warnings.push("a non-finite or overflowing scale is ignored")
          continue
        }
        state.op(num(x) + " 0 0 " + num(y) + " 0 0 cm")
        state.keep_conic_transform([x, y])
        state.gs.matrix = next
      }
      @render.ClipPath(index, rule) =>
        match path_of(state, resources, index) {
          Some(path) => {
            state.out.write_string(path_ops(path))
            state.op(if rule == 1 { "W* n" } else { "W n" })
          }
          None => state.warnings.push("a clip path could not be read")
        }
      @render.ClipRect(x, y, w, h) =>
        state.op(
          num(x) + " " + num(y) + " " + num(w) + " " + num(h) + " re W n",
        )
      @render.FillColor(color) => {
        state.gs.fill_color = color
        state.gs.fill_paint = None
      }
      @render.StrokeColor(color) => {
        state.gs.stroke_color = color
        state.gs.stroke_paint = None
      }
      @render.FillPaint(index) => state.gs.fill_paint = Some(index)
      @render.StrokePaint(index) => state.gs.stroke_paint = Some(index)
      @render.Line(width, cap, join, miter) => {




        state.op(num(width) + " w")
        state.op(cap.to_string() + " J")
        state.op(join.to_string() + " j")
        state.op(num(miter) + " M")
      }
      @render.Dash(values, phase) => {
        let parts : Array[String] = []
        for value in values {
          parts.push(num(value))
        }
        state.gs.dash = "[" + parts.join(" ") + "] " + num(phase) + " d"
        state.op(state.gs.dash)
      }
      @render.Alpha(value) => state.gs.alpha = value
      @render.Blend(_) => ()
      @render.Shadow(_, _, _, _) => state.warnings.push("a shadow is omitted")
      @render.Filter(_) => state.warnings.push("an image filter is omitted")
      @render.Font(index, size) => {
        state.gs.font_index = index
        state.gs.font_size = size
      }
      @render.TextStyle(align, _, _, spacing) => {
        state.gs.align = align
        state.gs.spacing = spacing
      }
      @render.FillRect(x, y, w, h) => fill_rect(state, resources, x, y, w, h)
      @render.StrokeRect(x, y, w, h) => {
        let path = num(x) + " " + num(y) + " " + num(w) + " " + num(h) + " re\n"
        stroke_with_paint(state, resources, path)
      }
      @render.FillPath(index, rule) =>
        fill_path(state, resources, index, rule, allow_special_fill=true)
      @render.StrokePath(index) => stroke_path(state, resources, index)
      @render.FillPathAt(index, rule, x, y) => {
        state.op("q")
        state.op("1 0 0 1 " + num(x) + " " + num(y) + " cm")
        fill_path(state, resources, index, rule)
        state.op("Q")
      }
      @render.FillPathRun(index, placements) =>
        for placement in placements {
          state.op("q")
          state.op(
            "1 0 0 1 " + num(placement.x) + " " + num(placement.y) + " cm",
          )
          fill_path(state, resources, index, 0)
          state.op("Q")
        }
      @render.ClearRect(x, y, w, h) => {
        if state.group_depth > 0 {
          state.warnings.push("CLEAR_RECT in a group is not applied")
          continue
        }
        state.op("q")
        state.op("1 1 1 rg")
        state.op(num(x) + " " + num(y) + " " + num(w) + " " + num(h) + " re f")
        state.op("Q")
      }
      @render.FillText(text, x, y, advance) =>
        draw_text_command(state, resources, text, x, y, advance, false, drawing_only)
      @render.StrokeText(text, x, y, advance) =>
        draw_text_command(state, resources, text, x, y, advance, true, drawing_only)
      @render.Image(hash, x, y, w, h) =>
        draw_image(state, hash, None, x, y, w, h)
      @render.ImageSub(hash, sx, sy, sw, sh, x, y, w, h) =>
        draw_image(state, hash, Some((sx, sy, sw, sh)), x, y, w, h)
      @render.Smoothing(enabled, _) => state.gs.smooth = enabled
      @render.Use(child) => {
        let child_resources = @core.decode_object_resources(
          state.document.part(child),
        ) catch {
          _ => {
            state.warnings.push("a child object could not be read")
            continue
          }
        }
        state.save()
        write_object(state, child_resources, depth + 1, false)
        state.restore()
      }
      @render.UseAt(child, x, y) => {
        let next = pdf_mul(state.gs.matrix, (1.0, 0.0, 0.0, 1.0, x, y))
        if !pdf_finite([x, y]) || !pdf_matrix_finite(next) {
          state.warnings.push("a child object with non-finite placement is omitted")
          continue
        }
        let child_resources = @core.decode_object_resources(
          state.document.part(child),
        ) catch {
          _ => {
            state.warnings.push("a child object could not be read")
            continue
          }
        }
        state.save()
        state.op("1 0 0 1 " + num(x) + " " + num(y) + " cm")
        state.keep_conic_transform([x, y])
        state.gs.matrix = next
        write_object(state, child_resources, depth + 1, false)
        state.restore()
      }
      @render.GroupBegin(alpha, _, _, _, _, _) => {
        state.group_depth += 1
        state.save()
        state.gs.alpha = alpha
      }
      @render.GroupEnd => {
        if state.group_depth > 0 {
          state.group_depth -= 1
        }
        state.restore()
      }
      @render.MaskBegin(_, _, _) => {
        state.save()
        state.masking = 1
        if !state.mask_warned {
          state.warnings.push(
            "a mask is omitted; its mask content is not drawn",
          )
          state.mask_warned = true
        }
      }
      @render.MaskEnd =>
        if state.masking > 0 {
          state.masking = 0
          state.restore()
        }
      @render.Link(x, y, w, h, url) => {
        let rect = link_rect(state, x, y, w, h)
        let id = state.resources.writer.add_string(
          "<< /Type /Annot /Subtype /Link /Rect " +
          rect +
          " /Border [0 0 0] /A << /S /URI /URI " +
          pdf_string(url) +
          " >> >>",
        )
        state.annots.push(id)
      }
      @render.Mark(_, _) => ()
      @render.Ext(payload) =>
        if @core.decode_text_drawing_only(payload) is Some(enabled) {
          drawing_only = enabled
        }
    }
  }
}

///|
priv struct PageContent {
  stream : String
  annots : Array[Int32]
  warnings : Array[String]
}

///|
/// Collect the characters of the text that an object draws, for the subset of
/// the fallback font. Every character is kept, the ASCII ones too: a run that
/// the fallback font draws is drawn whole, so its digits and spaces need
/// glyphs as much as its Japanese does.
fn collect_text_codepoints(
  document : @core.Document,
  resources : @core.ObjectResources,
  depth : Int32,
  seen : Map[Int32, Bool],
  codes : Array[Int32],
) -> Unit {
  if depth > 32 {
    return
  }
  let commands = @render.compile_object(resources.object) catch {
    _ => return
  }
  for command in commands {
    match command {
      @render.FillText(text, _, _, _) => add_text_codes(text, seen, codes)
      @render.StrokeText(text, _, _, _) => add_text_codes(text, seen, codes)
      @render.Use(child) => {
        let child_resources = @core.decode_object_resources(
          document.part(child),
        ) catch {
          _ => continue
        }
        collect_text_codepoints(document, child_resources, depth + 1, seen, codes)
      }
      @render.UseAt(child, _, _) => {
        let child_resources = @core.decode_object_resources(
          document.part(child),
        ) catch {
          _ => continue
        }
        collect_text_codepoints(document, child_resources, depth + 1, seen, codes)
      }
      _ => ()
    }
  }
}

///|
fn add_text_codes(
  text : String,
  seen : Map[Int32, Bool],
  codes : Array[Int32],
) -> Unit {
  for ch in text {
    let code = ch.to_int()
    if code >= 32 && !seen.contains(code) {
      seen[code] = true
      codes.push(code)
    }
  }
}

///|
fn page_content(
  document : @core.Document,
  resources : PdfResources,
  page : @core.Page,
  height : Double,
  grid_text : Bool,
  ambiguous : Bool,
) -> PageContent {
  let state : ContentState = {
    out: StringBuilder(),
    document,
    resources,
    height,
    annots: [],
    gs: PdfGState::new(),
    stack: [],
    warnings: [],
    gradient_warned: false,
    mask_warned: false,
    masking: 0,
    group_depth: 0,
    grid_text,
    ambiguous,
  }
  state.op("q")
  state.op("1 0 0 -1 0 " + num(height) + " cm")
  state.keep_conic_transform([height])
  state.gs.matrix = pdf_mul(state.gs.matrix, (1.0, 0.0, 0.0, -1.0, 0.0, height))
  for layer in page.layers {
    let layer_resources = @core.decode_object_resources(
      document.part(layer.object),
    ) catch {
      _ => {
        state.warnings.push("a layer could not be read")
        continue
      }
    }
    state.op("q")
    write_object(state, layer_resources, 0, false)
    state.op("Q")
  }
  state.op("Q")
  {
    stream: state.out.to_string(),
    annots: state.annots,
    warnings: state.warnings,
  }
}
