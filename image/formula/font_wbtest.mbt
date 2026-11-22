///|
fn write_u16_be(buf : Array[Byte], value : Int32) -> Unit {
  buf.push(((value >> 8) & 0xff).to_byte())
  buf.push((value & 0xff).to_byte())
}

///|
fn write_u32_be(buf : Array[Byte], value : UInt32) -> Unit {
  buf.push(((value >> 24) & 0xffU).to_byte())
  buf.push(((value >> 16) & 0xffU).to_byte())
  buf.push(((value >> 8) & 0xffU).to_byte())
  buf.push((value & 0xffU).to_byte())
}

///|
fn put_u16_be(buf : Array[Byte], offset : Int32, value : Int32) -> Unit {
  buf[offset] = ((value >> 8) & 0xff).to_byte()
  buf[offset + 1] = (value & 0xff).to_byte()
}

///|
fn put_u32_be(buf : Array[Byte], offset : Int32, value : UInt32) -> Unit {
  buf[offset] = ((value >> 24) & 0xffU).to_byte()
  buf[offset + 1] = ((value >> 16) & 0xffU).to_byte()
  buf[offset + 2] = ((value >> 8) & 0xffU).to_byte()
  buf[offset + 3] = (value & 0xffU).to_byte()
}

///|
fn pack_sfnt_tables(tables : Array[(String, Array[Byte])]) -> Bytes {
  let out : Array[Byte] = [0, 1, 0, 0]
  write_u16_be(out, tables.length())
  write_u16_be(out, 0)
  write_u16_be(out, 0)
  write_u16_be(out, 0)
  let dir_size = 12 + tables.length() * 16
  let mut cursor = dir_size
  let offsets : Array[Int32] = []
  for entry in tables {
    let (_, data) = entry
    offsets.push(cursor)
    cursor += (data.length() + 3) / 4 * 4
  }
  for i, entry in tables {
    let (tag, data) = entry
    for ch in tag {
      out.push(ch.to_int().to_byte())
    }
    write_u32_be(out, 0U)
    write_u32_be(out, offsets[i].reinterpret_as_uint())
    write_u32_be(out, data.length().reinterpret_as_uint())
  }
  for entry in tables {
    let (_, data) = entry
    for b in data {
      out.push(b)
    }
    while out.length() % 4 != 0 {
      out.push(0)
    }
  }
  Bytes::from_array(out)
}

///|
fn simple_quadratic_glyph_bytes() -> Array[Byte] {
  // 1 contour, 3 points: on(0, 0), on(400, 0), off(200, 500) -> closed quadratic curve.
  let g : Array[Byte] = []
  write_u16_be(g, 1) // numberOfContours
  write_u16_be(g, 0) // xMin
  write_u16_be(g, 0) // yMin
  write_u16_be(g, 400) // xMax
  write_u16_be(g, 500) // yMax
  write_u16_be(g, 2) // endPtsOfContours[0]
  write_u16_be(g, 0) // instructionLength
  g.push(1) // pt0 on-curve, 16-bit deltas
  g.push(1) // pt1 on-curve, 16-bit deltas
  g.push(0) // pt2 off-curve, 16-bit deltas
  // x deltas: 0, +400, -200 (0xff38)
  write_u16_be(g, 0)
  write_u16_be(g, 400)
  write_u16_be(g, 65536 - 200)
  // y deltas: 0, 0, +500
  write_u16_be(g, 0)
  write_u16_be(g, 0)
  write_u16_be(g, 500)
  g
}

///|
fn bowtie_glyph_bytes() -> Array[Byte] {
  // 1 contour, 4 on-curve points forming a bow-tie: (0,0) -> (1000,1000) -> (0,1000) -> (1000,0).
  let g : Array[Byte] = []
  write_u16_be(g, 1) // numberOfContours
  write_u16_be(g, 0) // xMin
  write_u16_be(g, 0) // yMin
  write_u16_be(g, 1000) // xMax
  write_u16_be(g, 1000) // yMax
  write_u16_be(g, 3) // endPtsOfContours[0]
  write_u16_be(g, 0) // instructionLength
  for _ in 0..<4 {
    g.push(1) // on-curve, 16-bit deltas
  }
  // x deltas: 0, +1000, -1000, +1000
  write_u16_be(g, 0)
  write_u16_be(g, 1000)
  write_u16_be(g, 65536 - 1000)
  write_u16_be(g, 1000)
  // y deltas: 0, +1000, 0, -1000
  write_u16_be(g, 0)
  write_u16_be(g, 1000)
  write_u16_be(g, 0)
  write_u16_be(g, 65536 - 1000)
  g
}

///|
fn build_formula_ttf(
  chars : Array[Char],
  fs_type~ : Int32 = 0,
  glyph_bytes~ : Array[Byte] = simple_quadratic_glyph_bytes(),
) -> Bytes {
  let glyph_count = 1 + chars.length()
  let head = Array::make(54, b'\x00')
  put_u16_be(head, 18, 1000) // unitsPerEm
  put_u16_be(head, 50, 1) // long loca offsets

  let maxp = Array::make(6, b'\x00')
  put_u32_be(maxp, 0, 0x00010000U)
  put_u16_be(maxp, 4, glyph_count)

  let hhea = Array::make(36, b'\x00')
  put_u16_be(hhea, 4, 800)
  put_u16_be(hhea, 6, 65536 - 200)
  put_u16_be(hhea, 34, glyph_count)

  let hmtx : Array[Byte] = []
  for i in 0..<glyph_count {
    write_u16_be(hmtx, if i == 0 { 500 } else { 600 })
    write_u16_be(hmtx, 0)
  }

  let os2 = Array::make(78, b'\x00')
  put_u16_be(os2, 8, fs_type)
  put_u16_be(os2, 74, 800)
  put_u16_be(os2, 76, 200)

  let sorted : Array[(Int32, Int32)] = []
  for i, ch in chars {
    sorted.push((ch.to_int(), i + 1))
  }
  sorted.sort_by((a, b) => a.0.compare(b.0))
  let cmap : Array[Byte] = []
  write_u16_be(cmap, 0) // version
  write_u16_be(cmap, 1) // numTables
  write_u16_be(cmap, 3) // platformID = Windows
  write_u16_be(cmap, 10) // encodingID = Unicode full repertoire
  write_u32_be(cmap, 12U) // subtable offset
  let subtable_len = 16 + sorted.length() * 12
  write_u16_be(cmap, 12) // format 12
  write_u16_be(cmap, 0)
  write_u32_be(cmap, subtable_len.reinterpret_as_uint())
  write_u32_be(cmap, 0U)
  write_u32_be(cmap, sorted.length().reinterpret_as_uint())
  for pair in sorted {
    let (cp, gid) = pair
    write_u32_be(cmap, cp.reinterpret_as_uint())
    write_u32_be(cmap, cp.reinterpret_as_uint())
    write_u32_be(cmap, gid.reinterpret_as_uint())
  }

  let glyf : Array[Byte] = []
  let loca : Array[Byte] = []
  write_u32_be(loca, 0U) // gid 0 empty .notdef start
  write_u32_be(loca, 0U) // gid 0 end == gid 1 start
  for _ in 0..<chars.length() {
    for b in glyph_bytes {
      glyf.push(b)
    }
    write_u32_be(loca, glyf.length().reinterpret_as_uint())
  }

  pack_sfnt_tables([
    ("OS/2", os2),
    ("cmap", cmap),
    ("glyf", glyf),
    ("head", head),
    ("hhea", hhea),
    ("hmtx", hmtx),
    ("loca", loca),
    ("maxp", maxp),
  ])
}

///|
test "TrueType @sfnt.Font lays out curved path-only BOBJ formula" {
  let font_bytes = build_formula_ttf(['x', 'y', '1', '2', '+', '-', '=', '(', ')'])
  let font = @sfnt.parse(font_bytes)
  let result = layout_object_with_font("x^2-y_1=\\frac{x+1}{(y-1)^2}", 32.0, font)
  let resources = @core.decode_object_resources(result.bytes)
  assert_true(resources.fonts.is_empty())
  assert_true(resources.object.images.is_empty())
  assert_true(resources.object.objects.is_empty())
  assert_true(
    resources.paths.any(entry => {
      entry is @core.Inline(p) && p.verbs.to_array().contains(b'\x02')
    }),
    msg="expected quadratic Bezier verbs from TTF glyf outline",
  )
  let doubled = layout_object_with_font("x^2-y_1=\\frac{x+1}{(y-1)^2}", 64.0, font)
  near(doubled.width, result.width * 2.0)
  near(doubled.height, result.height * 2.0)
  near(doubled.depth, result.depth * 2.0)

  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("obj", result.bytes)
  let doc = @core.open_single(writer.write_single())
  assert_eq(doc.part(hash), result.bytes)

  let missing = Ok(layout_object_with_font("z", 32.0, font)) catch {
    error => Err(error)
  }
  assert_true(missing is Err(FormulaError(_)))
}

///|
test "CFF @sfnt.Font lays out cubic path-only BOBJ formula" {
  // Bare CFF program with 2 glyphs: gid 0 (.notdef = endchar), gid 1 (cubic curve).
  let bare_cff = b"\x01\x00\x04\x01\x00\x01\x01\x01\x05Test\x00\x01\x01\x01\x07\x1d\x00\x00\x00\x1c\x11\x00\x00\x00\x00\x00\x02\x01\x01\x02\x0d\x0e\x8b\x8b\x15\x8b\xef\xef\x8b\x8b\x27\x08\x0e"
  let otf = @sfnt.from_cff(
    bare_cff,
    1000,
    2,
    [500, 625],
    Map([('x'.to_int(), 1)]),
    "FormulaCFF",
    400,
    false,
  )
  let font = @sfnt.parse(otf)
  let result = layout_object_with_font("x", 32.0, font)
  let resources = @core.decode_object_resources(result.bytes)
  assert_eq(resources.paths.length(), 1)
  guard resources.paths[0] is @core.Inline(p) else {
    abort("expected inline CFF path")
  }
  assert_true(
    p.verbs.to_array().contains(b'\x03'),
    msg="expected cubic Bezier verb from CFF outline",
  )
  near(result.width, 20.0)
}

///|
test "restricted OS/2 fonts are rejected by font_glyph_provider and layout_object_with_font" {
  for fs_type in [0x0002, 0x0100] {
    let font = @sfnt.parse(build_formula_ttf(['x'], fs_type~))
    assert_true(font_glyph_provider(font)('x') is None)
    let result = Ok(layout_object_with_font("x", 32.0, font)) catch {
      error => Err(error)
    }
    assert_true(result is Err(FormulaError(_)))
  }
}

///|
test "TrueType self-intersecting bow-tie contour is accepted by layout_object_with_font" {
  let font = @sfnt.parse(
    build_formula_ttf(['x'], glyph_bytes=bowtie_glyph_bytes()),
  )
  let result = layout_object_with_font("x", 32.0, font)
  let resources = @core.decode_object_resources(result.bytes)
  assert_eq(resources.paths.length(), 1)
  guard resources.paths[0] is @core.Inline(p) else {
    abort("expected inline TrueType bow-tie path")
  }
  assert_eq(p.verbs, b"\x00\x01\x01\x01\x04")
  let expected = [0.0, 0.0, 32.0, -32.0, 0.0, -32.0, 32.0, 0.0]
  assert_eq(p.coordinates.length(), expected.length())
  for i in 0..<expected.length() {
    near(p.coordinates[i], expected[i])
  }
  let (bx, by, bw, bh) = resources.object.bbox
  assert_true(bx <= 0.0 && by <= -32.0 && bx + bw >= 32.0 && by + bh >= 0.0)
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("obj", result.bytes)
  let doc = @core.open_single(writer.write_single())
  assert_eq(doc.part(hash), result.bytes)
}

///|
test "TrueType @sfnt.Font lays out radicals and stretchy delimiters" {
  let font = @sfnt.parse(
    build_formula_ttf(['x', 'y', '1', '+', '-', '(', ')']),
  )
  let expr = "\\sqrt{\\frac{x+1}{y-1}}+\\left(\\frac{x}{y}\\right)"
  let result = layout_object_with_font(expr, 32.0, font)
  let resources = @core.decode_object_resources(result.bytes)
  assert_true(resources.fonts.is_empty())
  assert_true(resources.object.images.is_empty())
  assert_true(resources.object.objects.is_empty())
  assert_true(
    resources.paths.any(entry => {
      entry is @core.Inline(p) && p.verbs.length() == 10
    }),
    msg="expected 10-verb radical outline path",
  )
  assert_true(
    resources.paths.any(entry => {
      entry is @core.Inline(p) && p.verbs.to_array().contains(b'\x02')
    }),
    msg="expected quadratic Bezier glyph outlines",
  )
  let plain_parens = layout_object_with_font("(x)", 32.0, font)
  assert_true(result.height > plain_parens.height)
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("obj", result.bytes)
  let doc = @core.open_single(writer.write_single())
  assert_eq(doc.part(hash), result.bytes)
}
