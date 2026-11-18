// Placement follows shibukawa/bdf a5e4d7a6 internal/fontchain,
// internal/textrun and vector/psbdf (MIT). Glyph outlines use existing sfnt.

///|
suberror PsTextError {
  UnsupportedText(String)
}

///|
struct PsTextFace {
  font : @sfnt.Font
  cff : @sfnt.CffOutlines?
  ascent : Double
  descent : Double
  outlines : Map[Int32, Array[@sfnt.OutlineCommand]]
}

///|
struct PsTextCache {
  faces : Map[String, PsTextFace]
  mut used : Map[String, Bool]
  mut bytes : Int32
  mut glyphs : Int32
  mut commands : Int32
}

///|
fn PsTextCache::new() -> PsTextCache {
  { faces: Map([]), used: Map([]), bytes: 0, glyphs: 0, commands: 0, }
}

///|
fn PsTextCache::count(self : PsTextCache) -> Int32 {
  self.used.length()
}

///|
fn PsTextCache::face(
  self : PsTextCache,
  bytes : Bytes,
) -> (String, PsTextFace) raise {
  if bytes.length() > 16777216 {
    raise UnsupportedText("postscript: font exceeds 16 MiB")
  }
  let key = @core.sha256_hex(bytes)
  if self.faces.get(key) is Some(face) {
    return (key, face)
  }
  if self.faces.length() >= 64 || self.bytes > 33554432 - bytes.length() {
    raise UnsupportedText("postscript: font cache limit")
  }
  let program = if bytes.length() >= 4 && bytes[:4] == b"wOF2"[:] {
    ps_text_woff2_limit(bytes)
    @woff2.decode(bytes)
  } else {
    bytes
  }
  if program.length() > 16777216 || self.bytes > 33554432 - program.length() {
    raise UnsupportedText("postscript: decoded font cache limit")
  }
  let font = @sfnt.parse(program)
  // Outlines are redistribution of font data, so embedding restrictions apply.
  if !font.metrics.embeddable || !font.metrics.subsettable {
    raise UnsupportedText("postscript: font embedding restricted")
  }
  let cff = font.cff_outlines()
  if font.metrics.is_cff && cff is None {
    raise UnsupportedText("postscript: unsupported CFF outlines")
  }
  // vector/psbdf uses hhea ascent/descent only, not the Canvas-oriented
  // OS/2 win metrics exposed by sfnt.Font.metrics.
  let (ascent, descent) = ps_text_hhea(font)
  let face = { font, cff, ascent, descent, outlines: Map([]), }
  self.faces[key] = face
  self.bytes += program.length()
  (key, face)
}

///|
fn PsTextCache::outline(
  self : PsTextCache,
  face : PsTextFace,
  glyph : Int32,
) -> Array[@sfnt.OutlineCommand] raise {
  if face.outlines.get(glyph) is Some(outline) {
    return outline
  }
  if self.glyphs >= 4096 {
    raise UnsupportedText("postscript: glyph cache limit")
  }
  let (ok, commands) = match face.cff {
    Some(cff) => cff.outline(glyph)
    None => face.font.outline_truetype(glyph)
  }
  if !ok {
    raise UnsupportedText("postscript: unavailable glyph outline")
  }
  if commands.length() > 16384 || self.commands > 65536 - commands.length() {
    raise UnsupportedText("postscript: glyph outline cache limit")
  }
  face.outlines[glyph] = commands
  self.glyphs += 1
  self.commands += commands.length()
  commands
}

///|
fn ps_text_scalar(ch : Char) -> Bool {
  let c = ch.to_int()
  if c == 9 || c == 10 || c == 11 || c == 12 || c == 13 {
    return true
  }
  // Explicit independent-glyph repertoire, not a shaping engine. Reject
  // bidi controls, combining sequences, variation selectors and joining scripts.
  if c >= 0x20 && c <= 0x7e {
    return true
  }
  if c >= 0xa0 && c <= 0x2ff {
    return true
  }
  if c >= 0x370 && c <= 0x52f {
    return !(c >= 0x483 && c <= 0x489)
  }
  if c >= 0x2000 && c <= 0x2bff {
    return !(c >= 0x200b && c <= 0x200f) &&
      !(c >= 0x202a && c <= 0x202e) &&
      !(c >= 0x2060 && c <= 0x206f) &&
      !(c >= 0x20d0 && c <= 0x20ff)
  }
  if c >= 0x3000 && c <= 0x30ff {
    return !(c >= 0x302a && c <= 0x302f) && c != 0x3099 && c != 0x309a
  }
  (c >= 0x3400 && c <= 0x9fff) ||
  (c >= 0xac00 && c <= 0xd7a3) ||
  (c >= 0xff01 && c <= 0xff60) ||
  (c >= 0xffe0 && c <= 0xffef) ||
  (c >= 0x20000 && c <= 0x323af)
}

///|
fn ps_text_style(face : PsTextFace, requested : @core.Font?) -> Unit raise {
  if requested is Some(font) {
    if (font.weight >= 600) != (face.font.info.weight >= 600) ||
      (font.style != 0) != face.font.info.italic {
      raise UnsupportedText("postscript: synthesized font style unsupported")
    }
  }
}

///|
fn ps_text_baseline(
  face : PsTextFace,
  baseline : Int32,
  size : Double,
) -> Double raise {
  let asc = face.ascent
  let desc = face.descent
  if asc.is_nan() ||
    desc.is_nan() ||
    asc.is_inf() ||
    desc.is_inf() ||
    asc + desc <= 0 {
    raise UnsupportedText("postscript: invalid font baseline metrics")
  }
  let em_asc = size * asc / (asc + desc)
  let em_desc = size - em_asc
  match baseline {
    0 => 0
    1 => em_asc
    2 => (em_asc - em_desc) / 2
    3 => -em_desc
    4 => asc * size * 0.8
    5 => -desc * size
    _ => raise UnsupportedText("postscript: invalid text baseline")
  }
}

///|
fn ps_text_outline(
  commands : Array[@sfnt.OutlineCommand],
  x : Double,
  y : Double,
  sx : Double,
  sy : Double,
) -> String raise {
  let out = StringBuilder()
  let mut cx = 0.0
  let mut cy = 0.0
  let mut start_x = 0.0
  let mut start_y = 0.0
  fn point(px : Double, py : Double) -> String raise {
    ps_num(x + px * sx) + " " + ps_num(y + py * sy)
  }
  for command in commands {
    match command {
      @sfnt.Move(px, py) => {
        out.write_string(point(px, py) + " m\n")
        cx = px
        cy = py
        start_x = px
        start_y = py
      }
      @sfnt.Line(px, py) => {
        out.write_string(point(px, py) + " l\n")
        cx = px
        cy = py
      }
      @sfnt.Quad(qx, qy, px, py) => {
        out.write_string(
          point(cx + (qx - cx) * 2 / 3, cy + (qy - cy) * 2 / 3) +
          " " +
          point(px + (qx - px) * 2 / 3, py + (qy - py) * 2 / 3) +
          " " +
          point(px, py) +
          " c\n",
        )
        cx = px
        cy = py
      }
      @sfnt.Cubic(ax, ay, bx, by, px, py) => {
        out.write_string(
          point(ax, ay) + " " + point(bx, by) + " " + point(px, py) + " c\n",
        )
        cx = px
        cy = py
      }
      @sfnt.Close => {
        out.write_string("h\n")
        cx = start_x
        cy = start_y
      }
    }
  }
  out.to_string()
}

///|
fn PsTextCache::paths(
  self : PsTextCache,
  document : @core.Document,
  font : @core.Font?,
  fallback : Bytes?,
  text : String,
  x : Double,
  y : Double,
  advance : Double,
  size : Double,
  align : Int32,
  baseline : Int32,
  direction : Int32,
  spacing : Double,
) -> String raise {
  for value in [x, y, advance, size, spacing] {
    ignore(ps_num(value))
  }
  if size < 0 ||
    advance < 0 ||
    align < 0 ||
    align > 4 ||
    baseline < 0 ||
    baseline > 5 ||
    direction < 0 ||
    direction > 2 {
    raise UnsupportedText("postscript: invalid text geometry or style")
  }
  if direction == 2 {
    raise UnsupportedText("postscript: RTL text unsupported")
  }
  if text.length() > 8192 {
    raise UnsupportedText("postscript: text run limit")
  }
  for ch in text {
    if !ps_text_scalar(ch) {
      raise UnsupportedText(
        "postscript: shaping or text repertoire unsupported",
      )
    }
  }
  if text == "" || size == 0 {
    return ""
  }
  let primary = match font {
    Some({ hash: Some(hash), .. }) => Some(self.face(document.part(hash)))
    _ => None
  }
  let mut backup : (String, PsTextFace)? = None
  let first = match primary {
    Some(face) => face
    None =>
      match fallback {
        Some(bytes) => {
          let f = self.face(bytes)
          backup = Some(f)
          f
        }
        None =>
          raise UnsupportedText(
            "postscript: text needs embedded or explicit fallback font",
          )
      }
  }
  ps_text_style(first.1, font)
  let mut width = 0.0
  let placed : Array[(String, PsTextFace, Int32, Double)] = []
  for ch in text {
    let c = ch.to_int()
    let cp = if c == 9 || c == 10 || c == 11 || c == 12 || c == 13 {
      32
    } else {
      c
    }
    let selected = match first.1.font.glyph(cp) {
      Some(glyph) => (first.0, first.1, glyph)
      None => {
        if backup is None {
          backup = match fallback {
            Some(bytes) => Some(self.face(bytes))
            None => None
          }
        }
        match backup {
          Some((key, face)) => {
            ps_text_style(face, font)
            match face.font.glyph(cp) {
              Some(glyph) => (key, face, glyph)
              None => raise UnsupportedText("postscript: missing glyph")
            }
          }
          None =>
            raise UnsupportedText(
              "postscript: missing glyph and no explicit fallback",
            )
        }
      }
    }
    placed.push((selected.0, selected.1, selected.2, width))
    width += selected.1.font.advance(selected.2) * size + spacing
    ignore(ps_num(width))
  }
  let hs = if advance > 0 &&
    width > 0 &&
    (width - advance).abs() / advance > 0.005 {
    advance / width
  } else {
    1.0
  }
  ignore(ps_num(hs))
  let dx = match align {
    1 | 4 => -width
    2 => -width / 2
    _ => 0
  }
  let by = y + ps_text_baseline(first.1, baseline, size)
  let out = StringBuilder()
  let mut run_commands = 0
  let used : Map[String, Bool] = Map([])
  for (key, face, glyph, gx) in placed {
    let commands = self.outline(face, glyph)
    run_commands += commands.length()
    if run_commands > 32768 {
      raise UnsupportedText("postscript: text outline expansion limit")
    }
    let scale = size / face.font.metrics.units_per_em.to_double()
    out.write_string(
      ps_text_outline(commands, x + (dx + gx) * hs, by, scale * hs, -scale),
    )
    used[key] = true
  }
  for key, _ in used {
    self.used[key] = true
  }
  out.to_string()
}

///|
// Bound transformed and original WOFF2 table sizes before decompression. The
// reusable decoder has its own wider limit, unsuitable for this text cache.
fn ps_text_woff2_limit(data : Bytes) -> Unit raise {
  if data.length() < 48 {
    raise UnsupportedText("postscript: truncated WOFF2")
  }
  let count = data[12].to_int() * 256 + data[13].to_int()
  if count > 256 {
    raise UnsupportedText("postscript: WOFF2 table count limit")
  }
  let declared = data[16].to_int64() * 16777216L +
    data[17].to_int64() * 65536L +
    data[18].to_int64() * 256L +
    data[19].to_int64()
  if declared > 16777216L {
    raise UnsupportedText("postscript: WOFF2 size limit")
  }
  let mut pos = 48
  let mut packed = 0L
  let mut original = 0L
  fn base128() -> Int64 raise {
    let mut value = 0L
    for i in 0..<5 {
      if pos >= data.length() {
        raise UnsupportedText("postscript: truncated WOFF2 directory")
      }
      let byte = data[pos].to_int()
      pos += 1
      if i == 0 && byte == 128 {
        raise UnsupportedText("postscript: invalid WOFF2 integer")
      }
      value = value * 128 + (byte & 127).to_int64()
      if value > 16777216L {
        raise UnsupportedText("postscript: WOFF2 table size limit")
      }
      if byte < 128 {
        return value
      }
    }
    raise UnsupportedText("postscript: invalid WOFF2 integer")
  }
  for _ in 0..<count {
    if pos >= data.length() {
      raise UnsupportedText("postscript: truncated WOFF2 directory")
    }
    let flag = data[pos].to_int()
    pos += 1
    let index = flag & 63
    let version = flag >> 6
    let glyf_or_loca = if index == 63 {
      if pos > data.length() - 4 {
        raise UnsupportedText("postscript: truncated WOFF2 tag")
      }
      let tag = data[pos:pos + 4]
      pos += 4
      tag == b"glyf"[:] || tag == b"loca"[:]
    } else {
      index == 10 || index == 11
    }
    let len = base128()
    original += len
    let transformed = if glyf_or_loca { version == 0 } else { version != 0 }
    packed += if transformed { base128() } else { len }
    if original > 16777216L || packed > 16777216L {
      raise UnsupportedText("postscript: WOFF2 tables limit")
    }
  }
}

///|
fn ps_text_hhea(font : @sfnt.Font) -> (Double, Double) {
  let upem = font.metrics.units_per_em.to_double()
  match font.table("hhea") {
    Some(data) if data.length() >= 10 => {
      fn signed(p : Int32) -> Double {
        let value = data[p].to_int() * 256 + data[p + 1].to_int()
        (if value >= 32768 { value - 65536 } else { value }).to_double()
      }
      let asc = signed(4) / upem
      let desc = -signed(6) / upem
      if asc + desc > 0 {
        (asc, desc)
      } else {
        (0.8, 0.2)
      }
    }
    _ => (0.8, 0.2)
  }
}
