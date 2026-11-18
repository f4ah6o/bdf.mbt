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
  mut type3_codes : Map[String, (Int32, Int32)]
  mut type3_banks : Array[PsType3Bank]
}

///|
fn PsTextCache::new() -> PsTextCache {
  {
    faces: Map([]),
    used: Map([]),
    bytes: 0,
    glyphs: 0,
    commands: 0,
    type3_codes: Map([]),
    type3_banks: [],
  }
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
  ps_text_outline_mode(commands, x, y, sx, sy, false)
}

///|
fn ps_text_outline_mode(
  commands : Array[@sfnt.OutlineCommand],
  x : Double,
  y : Double,
  sx : Double,
  sy : Double,
  rounded : Bool,
) -> String raise {
  let out = StringBuilder()
  let mut cx = 0.0
  let mut cy = 0.0
  let mut start_x = 0.0
  let mut start_y = 0.0
  fn point(px : Double, py : Double) -> String raise {
    if rounded {
      ps_type3_num(x + px * sx, 10000) + " " + ps_type3_num(y + py * sy, 10000)
    } else {
      ps_num(x + px * sx) + " " + ps_num(y + py * sy)
    }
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
  self.text_run(
    document, font, fallback, text, x, y, advance, size, align, baseline, direction,
    spacing, false,
  )
}

///|
fn PsTextCache::fill_text(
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
  precise~ : Bool = false,
) -> String raise {
  self.text_run(
    document,
    font,
    fallback,
    text,
    x,
    y,
    advance,
    size,
    align,
    baseline,
    direction,
    spacing,
    true,
    precise~,
  )
}

///|
fn PsTextCache::text_run(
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
  type3 : Bool,
  precise~ : Bool = false,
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
  let result = if type3 {
    self.type3_run(placed, x, by, dx, hs, size, precise~)
  } else {
    out.to_string()
  }
  for key, _ in used {
    self.used[key] = true
  }
  result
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

///|
// Resources are document-scoped, emitted in setup after all page runs. Stable
// first-use order is independent of hash-map iteration and survives page gsave.
struct PsType3Glyph {
  body : String
  box : (Double, Double, Double, Double)
}

///|
struct PsType3Bank {
  key : String
  upem : Double
  glyphs : Array[PsType3Glyph]
}

///|
// Fixed upstream Num/Fine precision, but reject (never silently clamp) values
// outside the supported numeric domain. Symmetric rounding matches Go Round.
fn ps_type3_num(value : Double, precision : Double) -> String raise {
  ignore(ps_num(value))
  if value.abs() > 1000000000 {
    raise UnsupportedText("postscript: Type3 numeric limit")
  }
  let rounded = (value.abs() * precision + 0.5).floor() / precision
  ps_num(if value < 0 { -rounded } else { rounded })
}

///|
// Control-point hull contains each Bezier. Include the converted cubic control
// points (not only curve endpoints) so cachedevice cannot clip glyph overshoot.
fn ps_type3_box(
  commands : Array[@sfnt.OutlineCommand],
) -> (Double, Double, Double, Double) raise {
  let mut box : (Double, Double, Double, Double)? = None
  let mut cx = 0.0
  let mut cy = 0.0
  let mut sx = 0.0
  let mut sy = 0.0
  fn point(x : Double, y : Double) -> Unit raise {
    ignore(ps_type3_num(x, 10000))
    ignore(ps_type3_num(y, 10000))
    box = Some(
      match box {
        None => (x, y, x, y)
        Some((a, b, c, d)) => (a.min(x), b.min(y), c.max(x), d.max(y))
      },
    )
  }
  for command in commands {
    match command {
      @sfnt.Move(x, y) => {
        cx = x
        cy = y
        sx = x
        sy = y
        point(x, y)
      }
      @sfnt.Line(x, y) => {
        point(x, y)
        cx = x
        cy = y
      }
      @sfnt.Quad(qx, qy, x, y) => {
        point(cx + (qx - cx) * 2 / 3, cy + (qy - cy) * 2 / 3)
        point(x + (qx - x) * 2 / 3, y + (qy - y) * 2 / 3)
        point(x, y)
        cx = x
        cy = y
      }
      @sfnt.Cubic(ax, ay, bx, by, x, y) => {
        point(ax, ay)
        point(bx, by)
        point(x, y)
        cx = x
        cy = y
      }
      @sfnt.Close => {
        cx = sx
        cy = sy
      }
    }
  }
  box.unwrap_or((0, 0, 0, 0))
}

///|
fn ps_type3_box_string(box : (Double, Double, Double, Double)) -> String raise {
  ps_type3_num(box.0, 10000) +
  " " +
  ps_type3_num(box.1, 10000) +
  " " +
  ps_type3_num(box.2, 10000) +
  " " +
  ps_type3_num(box.3, 10000)
}

///|
fn PsTextCache::type3_run(
  self : PsTextCache,
  placed : Array[(String, PsTextFace, Int32, Double)],
  x : Double,
  y : Double,
  dx : Double,
  hs : Double,
  size : Double,
  precise~ : Bool = false,
) -> String raise {
  // Cache-hit runs never mutate resources and must not copy the full document
  // cache for each short repeated label. Only novel glyphs need a transaction.
  let mut novel = false
  for (key, _, gid, _) in placed {
    if !self.type3_codes.contains(key + ":" + gid.to_string()) {
      novel = true
    }
  }
  let codes : Map[String, (Int32, Int32)] = if novel {
    let copy : Map[String, (Int32, Int32)] = Map([])
    for key, code in self.type3_codes {
      copy[key] = code
    }
    copy
  } else {
    self.type3_codes
  }
  let banks : Array[PsType3Bank] = if novel {
    self.type3_banks.map(b => {
      key: b.key,
      upem: b.upem,
      glyphs: b.glyphs.copy(),
    })
  } else {
    self.type3_banks
  }
  let assigned : Array[(Int32, Int32)] = []
  for (key, face, gid, _) in placed {
    let identity = key + ":" + gid.to_string()
    let code = match codes.get(identity) {
      Some(code) => code
      None => {
        let commands = self.outline(face, gid)
        let box = ps_type3_box(commands)
        let upem = face.font.metrics.units_per_em.to_double()
        if upem <= 0 {
          raise UnsupportedText("postscript: invalid Type3 units")
        }
        let body = ps_type3_num(face.font.advance(gid) * upem, 10000) +
          " 0 " +
          ps_type3_box_string(box) +
          " setcachedevice\n" +
          ps_text_outline_mode(commands, 0, 0, 1, 1, true) +
          "f\n"
        let mut bank = -1
        for i in 0..<banks.length() {
          if banks[i].key == key && banks[i].glyphs.length() < 256 {
            bank = i
          }
        }
        if bank < 0 {
          // 4096 cached glyphs + at most 64 partially filled final banks.
          if banks.length() >= 80 {
            raise UnsupportedText("postscript: Type3 bank limit")
          }
          bank = banks.length()
          banks.push({ key, upem, glyphs: [], })
        }
        let index = banks[bank].glyphs.length()
        banks[bank].glyphs.push({ body, box, })
        let code = (bank, index)
        codes[identity] = code
        code
      }
    }
    assigned.push(code)
  }
  // Upstream decimal quantization is safe only at its native page scale.
  // Under a magnifying CTM, retain all representable placement digits rather
  // than collapsing tiny but visibly amplified xshow offsets or font matrices.
  fn placement(value : Double, precision : Double) -> String raise {
    if precise {
      ps_num(value)
    } else {
      ps_type3_num(value, precision)
    }
  }
  let out = StringBuilder()
  let matrix = placement(size * hs, 1000000) +
    " 0 0 " +
    placement(-size, 1000000) +
    " 0 0"
  // A rounded zero matrix cannot represent a nonzero requested text size.
  if !precise && ((size * hs).abs() < 0.0000005 || size < 0.0000005) {
    raise UnsupportedText("postscript: Type3 matrix below precision")
  }
  let hex = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'A', 'B', 'C', 'D', 'E', 'F',
  ]
  let mut i = 0
  while i < placed.length() {
    let bank = assigned[i].0
    let start = i
    let bytes = StringBuilder()
    let offsets = StringBuilder()
    while i < placed.length() && assigned[i].0 == bank {
      let code = assigned[i].1
      bytes.write_char(hex[code / 16])
      bytes.write_char(hex[code % 16])
      if i > start {
        offsets.write_string(" ")
      }
      let advance = if i + 1 < placed.length() {
        (placed[i + 1].3 - placed[i].3) * hs
      } else {
        placed[i].1.font.advance(placed[i].2) * size * hs
      }
      offsets.write_string(placement(advance, 10000))
      i += 1
    }
    out.write_string(
      "/BDFT" +
      bank.to_string() +
      " findfont [" +
      matrix +
      "] makefont setfont " +
      placement(x + (dx + placed[start].3) * hs, 10000) +
      " " +
      placement(y, 10000) +
      " m <" +
      bytes.to_string() +
      ">\n[" +
      offsets.to_string() +
      "] xshow n\n",
    )
  }
  let result = out.to_string()
  self.type3_codes = codes
  self.type3_banks = banks
  result
}

///|
fn PsTextCache::definitions(
  self : PsTextCache,
  max_bytes : Int32,
) -> String raise {
  let out = StringBuilder()
  let mut length = 0
  fn add(s : String) -> Unit raise {
    // All emitted characters are ASCII, so code units equal serialized bytes.
    if max_bytes < 0 || s.length() > max_bytes - length {
      raise Limit("PostScript output bytes")
    }
    length += s.length()
    out.write_string(s)
  }
  for i in 0..<self.type3_banks.length() {
    let bank = self.type3_banks[i]
    let mut box = bank.glyphs[0].box
    for g in bank.glyphs {
      box = (
        box.0.min(g.box.0),
        box.1.min(g.box.1),
        box.2.max(g.box.2),
        box.3.max(g.box.3),
      )
    }
    let upem = ps_type3_num(bank.upem, 10000)
    add(
      "/BDFT" +
      i.to_string() +
      " <<\n/FontType 3 /FontMatrix [1 " +
      upem +
      " div 0 0 1 " +
      upem +
      " div 0 0] /FontBBox [" +
      ps_type3_box_string(box) +
      "]\n/Encoding [\n",
    )
    for j in 0..<256 {
      add(
        if j < bank.glyphs.length() {
          "/g" + j.to_string() + " "
        } else {
          "/.notdef "
        },
      )
      if j % 16 == 15 {
        add("\n")
      }
    }
    add("]\n/CharProcs <<\n/.notdef {0 0 0 0 0 0 setcachedevice}\n")
    for j in 0..<bank.glyphs.length() {
      add("/g" + j.to_string() + " {")
      add(bank.glyphs[j].body)
      add("}\n")
    }
    add(
      ">>\n/BuildGlyph {exch /CharProcs get exch 2 copy known not {pop /.notdef} if get bdf begin exec end} bind\n/BuildChar {1 index /Encoding get exch get 1 index /BuildGlyph get exec} bind\n>> definefont pop\n",
    )
  }
  out.to_string()
}
