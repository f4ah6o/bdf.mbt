///|
priv struct PdfListPaintState {
  matrix : (Double, Double, Double, Double, Double, Double)
  clip : (Double, Double, Double, Double)?
  size : Double
  alphabetic_left : Bool
}

///|
fn pdf_list_rect(
  matrix : (Double, Double, Double, Double, Double, Double),
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> (Double, Double, Double, Double)? {
  let (a, b, c, d, e, f) = matrix
  guard b == 0.0 &&
    c == 0.0 &&
    a != 0.0 &&
    d != 0.0 &&
    [a, d, e, f, x, y, w, h].all(v => !v.is_nan() && !v.is_inf()) else {
    return None
  }
  let x0 = a * x + e
  let x1 = a * (x + w) + e
  let y0 = d * y + f
  let y1 = d * (y + h) + f
  guard [x0, x1, y0, y1].all(v => !v.is_nan() && !v.is_inf()) else {
    return None
  }
  Some((x0.min(x1), y0.min(y1), x0.max(x1), y0.max(y1)))
}

///|
fn PdfListPaintState::intersect(
  self : PdfListPaintState,
  rect : (Double, Double, Double, Double)?,
) -> PdfListPaintState {
  let clip = match (self.clip, rect) {
    (Some((ax, ay, bx, by)), Some((cx, cy, dx, dy))) =>
      Some((ax.max(cx), ay.max(cy), bx.min(dx), by.min(dy)))
    _ => None
  }
  { ..self, clip, }
}

///|
fn PdfListPaintState::contains_run(
  self : PdfListPaintState,
  x : Double,
  y : Double,
  advance : Double,
) -> Bool {
  let (a, _, _, d, _, _) = self.matrix
  guard self.alphabetic_left &&
    self.size > 0.0 &&
    advance > 0.0 &&
    a > 0.0 &&
    d > 0.0 &&
    self.clip is Some((left, top, right, bottom)) else {
    return false
  }
  // Use the existing renderer's alphabetic text layout box. Require full
  // containment rather than inferring visibility from a partial intersection.
  guard pdf_list_rect(self.matrix, x, y - self.size * 0.8, advance, self.size)
    is Some((x0, y0, x1, y1)) else {
    return false
  }
  left <= x0 && top <= y0 && x1 <= right && y1 <= bottom
}

///|
fn pdf_list_visible_marks(
  candidate : @core.ObjectResources,
  marks : Array[PdfListMark],
) -> Array[PdfListMark] {
  let commands = @render.compile_object(candidate.object) catch {
    _ => return []
  }
  let ids = marks
    .filter(mark => mark.kind == @core.MARK_LIST)
    .map(mark => mark.list)
  let (x, y, w, h) = candidate.object.bbox
  let identity = (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
  let mut state : PdfListPaintState = {
    matrix: identity,
    clip: pdf_list_rect(identity, x, y, w, h),
    size: 10.0,
    alphabetic_left: true,
  }
  let stack : Array[PdfListPaintState] = []
  let rejected : Map[Int64, Bool] = Map([])
  let mut next = 0
  let mut active : Int64? = None
  let mut item_has_visible_text : Bool? = None
  let mut group_depth = 0
  for command in commands {
    match command {
      Save => stack.push(state)
      Restore =>
        if stack.pop() is Some(saved) {
          state = saved
        } else {
          return []
        }
      Transform(a, b, c, d, e, f) =>
        state = {
          ..state,
          matrix: pdf_bdf_transform(
            state.matrix,
            (
              Float::from_double(a),
              Float::from_double(b),
              Float::from_double(c),
              Float::from_double(d),
              Float::from_double(e),
              Float::from_double(f),
            ),
          ),
        }
      Translate(x, y) =>
        state = {
          ..state,
          matrix: pdf_bdf_transform(
            state.matrix,
            (
              1.0F,
              0.0F,
              0.0F,
              1.0F,
              Float::from_double(x),
              Float::from_double(y),
            ),
          ),
        }
      Scale(x, y) =>
        state = {
          ..state,
          matrix: pdf_bdf_transform(
            state.matrix,
            (
              Float::from_double(x),
              0.0F,
              0.0F,
              Float::from_double(y),
              0.0F,
              0.0F,
            ),
          ),
        }
      ClipRect(x, y, w, h) =>
        state = state.intersect(pdf_list_rect(state.matrix, x, y, w, h))
      ClipPath(index, _) => {
        let rect = match candidate.paths.get(index) {
          Some(Inline(path)) if path.verbs == b"\x05" &&
            path.coordinates is [x, y, w, h] =>
            pdf_list_rect(state.matrix, x, y, w, h)
          _ => None
        }
        state = state.intersect(rect)
      }
      GroupBegin(_, _, _, _, _, _) | MaskBegin(_, _, _) => group_depth += 1
      GroupEnd | MaskEnd => group_depth -= 1
      Font(_, size) => state = { ..state, size, }
      TextStyle(align, baseline, _, _) =>
        state = { ..state, alphabetic_left: align == 0 && baseline == 0, }
      Mark(7, _) => {
        if active is Some(_) {
          return []
        }
        active = ids.get(next)
        if active is None {
          return []
        }
        next += 1
      }
      Mark(8, _) =>
        if active is Some(id) {
          if item_has_visible_text == Some(false) {
            rejected[id] = true
          }
          item_has_visible_text = Some(false)
        }
      Mark(11, _) =>
        if active is Some(id) {
          if item_has_visible_text != Some(true) {
            rejected[id] = true
          }
          item_has_visible_text = None
          active = None
        }
      FillText(text, x, y, advance) if text.trim() != "" =>
        if active is Some(id) {
          if group_depth != 0 || !state.contains_run(x, y, advance) {
            rejected[id] = true
          } else if item_has_visible_text is Some(_) {
            item_has_visible_text = Some(true)
          }
        }
      StrokeText(_, _, _, _) | Use(_) | UseAt(_, _, _) =>
        if active is Some(id) {
          rejected[id] = true
        }
      _ => ()
    }
  }
  if next != ids.length() || active is Some(_) {
    return []
  }
  marks.filter(mark => !rejected.contains(mark.list))
}
