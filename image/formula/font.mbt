///|
fn sfnt_outline_to_path(
  commands : Array[@sfnt.OutlineCommand],
  upem : Double,
) -> @core.Path? {
  if commands.is_empty() || upem <= 0.0 || !upem.is_finite() {
    return None
  }
  let verbs : Array[Byte] = []
  let coordinates : Array[Double] = []
  let push_pt = (x : Double, y : Double) => {
    coordinates.push(x / upem)
    // SFNT outline coordinates are Y-up; BDF formula objects use Y-down.
    coordinates.push(-y / upem)
  }
  for command in commands {
    match command {
      @sfnt.Move(x, y) => {
        verbs.push(b'\x00')
        push_pt(x, y)
      }
      @sfnt.Line(x, y) => {
        verbs.push(b'\x01')
        push_pt(x, y)
      }
      @sfnt.Quad(cx, cy, x, y) => {
        verbs.push(b'\x02')
        push_pt(cx, cy)
        push_pt(x, y)
      }
      @sfnt.Cubic(c1x, c1y, c2x, c2y, x, y) => {
        verbs.push(b'\x03')
        push_pt(c1x, c1y)
        push_pt(c2x, c2y)
        push_pt(x, y)
      }
      @sfnt.Close => verbs.push(b'\x04')
    }
  }
  Some({ verbs: Bytes::from_array(verbs), coordinates, })
}

///|
/// Build a glyph provider backed by an SFNT TrueType or CFF font face.
/// Respects font embedding and subsetting flags (`OS/2.fsType`).
pub fn font_glyph_provider(font : @sfnt.Font) -> (Char) -> Glyph? {
  if !font.metrics.embeddable ||
    !font.metrics.subsettable ||
    font.metrics.units_per_em <= 0 {
    return _ => None
  }
  let cff = font.cff_outlines()
  if font.metrics.is_cff && cff is None {
    return _ => None
  }
  let upem = font.metrics.units_per_em.to_double()
  ch => {
    guard font.glyph(ch.to_int()) is Some(gid) else { return None }
    let advance = font.advance(gid)
    let (ok, commands) = match cff {
      Some(outlines) => outlines.outline(gid)
      None => font.outline_truetype(gid)
    }
    guard ok && !commands.is_empty() else { return None }
    guard sfnt_outline_to_path(commands, upem) is Some(outline) else {
      return None
    }
    Some({ advance, outline, })
  }
}

///|
/// Lay out a restricted TeX formula using glyph outlines and advances from `font`.
pub fn layout_object_with_font(
  input : String,
  size : Double,
  font : @sfnt.Font,
) -> FormulaObject raise {
  if !font.metrics.embeddable || !font.metrics.subsettable {
    raise FormulaError("font embedding restricted")
  }
  if font.metrics.units_per_em <= 0 {
    raise FormulaError("invalid font units per em")
  }
  if font.metrics.is_cff && font.cff_outlines() is None {
    raise FormulaError("unsupported CFF outlines")
  }
  layout_object(input, size, font_glyph_provider(font))
}
