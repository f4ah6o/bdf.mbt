///|
fn tile_test_chunk(out : @buffer.Buffer, kind : Bytes, data : Bytes) -> Unit {
  let chunk = kind + data
  out.write_uint_be(data.length().to_uint())
  out.write_bytes(chunk)
  out.write_uint_be(png_crc(chunk, 0, chunk.length()))
}

///|
fn tile_test_png(
  alpha~ : Byte = 255,
  variant~ : Byte = 1,
  corrupt~ : Bool = false,
) -> Bytes {
  let data = @buffer.Buffer()
  data.write_bytes(b"\x89PNG\x0d\x0a\x1a\x0a")
  tile_test_chunk(
    data, b"IHDR", b"\x00\x00\x00\x04\x00\x00\x00\x04\x08\x06\x00\x00\x00",
  )
  let scan = @buffer.Buffer()
  for y in 0..<4 {
    scan.write_byte(0)
    for x in 0..<4 {
      scan.write_byte(if x < 2 { variant } else { 255 })
      scan.write_byte(if y < 2 { 32 } else { 224 })
      scan.write_byte(64)
      scan.write_byte(alpha)
    }
  }
  let compressed = if corrupt {
    b"invalid zlib"
  } else {
    @png_zlib.compress(scan.to_bytes()[:])
  }
  tile_test_chunk(data, b"IDAT", compressed)
  tile_test_chunk(data, b"IEND", b"")
  data.to_bytes()
}

///|
fn tile_synthetic_pdf(
  data : Bytes,
  repeat~ : Int32 = 0,
  path~ : @core.Path? = None,
  matrix~ : Array[Double] = [1.0, 0.0, 0.0, 1.0, 5.0, 7.0],
  width~ : Float = 27.0F,
  alpha~ : Float = 1.0F,
  direct_order~ : Int32 = 0,
  image_kind~ : String = "img",
) -> PdfResult raise {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let index = object.add_image(writer.add_part(image_kind, data))
  let paint = object.add_paint(@core.Pattern(index, repeat, matrix))
  object.smoothing(false, 0)
  if direct_order == 1 {
    object.image(index, 90.0F, 0.0F, 16.0F, 16.0F)
  }
  object.save()
  object.alpha(alpha)
  object.fill_paint(paint)
  if path is Some(path) {
    object.fill_path(object.add_path(@core.Inline(path)), 1)
  } else {
    object.fill_rect(6.0F, 10.0F, width, 21.0F)
  }
  object.restore()
  if direct_order == 2 {
    object.image_sub(index, 0.0F, 0.0F, 2.0F, 2.0F, 92.0F, 1.0F, 15.0F, 15.0F)
  }
  write_bytes(conic_test_bytes(object, writer~), PdfOptions::new())
}

///|
test "opaque tile has a private nested XObject and known origin" {
  let result = tile_synthetic_pdf(tile_test_png())
  let body = @utf8.decode_lossy(result.bytes)
  assert_true(body.contains("/PatternType 1 /PaintType 1 /TilingType 1"))
  assert_true(body.contains("/BBox [0 0 4 4] /XStep 4 /YStep 4"))
  assert_true(
    body.contains("/Matrix [1 0 0 -1 5 121]") ||
    body.contains("/Matrix [1.0 0 0 -1.0 5.0 121.0]"),
  )
  assert_true(body.contains("/Cell Do"))
  assert_true(body.contains("/Tile0 scn"))
  assert_false(body.contains("/SMask"))
  assert_false(
    result.warnings.contains("a pattern fill is drawn with its solid colour"),
  )
}

///|
test "tile fit rejects tiny cells and over-budget repetitions after transform" {
  assert_true(
    tile_grid_safe(
      (0.0, 1.0, -1.0, 0.0, 11.0, 31.0),
      (0.0, 0.75, -0.75, 0.0, 15.0, 30.0),
      (0.0, 0.0, 33.0, 35.0),
      8,
      8,
    ),
  )
  for
    matrix in [
      [0.125, 0.0, 0.0, 0.125, 7.0, 5.0],
      [1.0, 0.5, 0.0, 1.0, 7.0, 5.0],
      [0.0, 0.0, 0.0, 1.0, 7.0, 5.0],
      [-1.0, 0.0, 0.0, 1.0, 7.0, 5.0],
    ] {
    let r = tile_synthetic_pdf(tile_test_png(), matrix~)
    assert_false(r.bytes.to_string().contains("/PatternType 1"))
    assert_eq(r.warnings.length(), 0)
  }
  let wide = tile_synthetic_pdf(tile_test_png(), width=90000.0F)
  assert_false(wide.bytes.to_string().contains("/PatternType 1"))
}

///|
test "invalid or transparent tile remains on exact legacy rect fallback" {
  for
    data in [tile_test_png(alpha=127), tile_test_png(corrupt=true), b"invalid"] {
    let fallback = tile_synthetic_pdf(data, repeat=3)
    let result = tile_synthetic_pdf(data)
    assert_eq(result.bytes, fallback.bytes)
    assert_eq(result.warnings, fallback.warnings)
  }
  let added = tile_test_png()
  for repeat in 1..<=3 {
    let result = tile_synthetic_pdf(added, repeat~)
    assert_false(result.bytes.to_string().contains("/PatternType 1"))
  }
  let wrong_kind = tile_synthetic_pdf(added, image_kind="data")
  let direct_alpha = tile_synthetic_pdf(added, alpha=0.5F)
  assert_false(wrong_kind.bytes.to_string().contains("/PatternType 1"))
  assert_false(direct_alpha.bytes.to_string().contains("/PatternType 1"))
}

///|
test "a tile path requires an exact closed rectangular contour" {
  let clockwise : @core.Path = {
    verbs: b"\x00\x01\x01\x01\x04",
    coordinates: [6.0, 9.0, 26.0, 9.0, 26.0, 29.0, 6.0, 29.0],
  }
  let counter : @core.Path = {
    verbs: b"\x00\x01\x01\x01\x04",
    coordinates: [6.0, 9.0, 6.0, 29.0, 26.0, 29.0, 26.0, 9.0],
  }
  let bad : @core.Path = {
    verbs: b"\x00\x01\x01\x01\x04",
    coordinates: [6.0, 9.0, 26.0, 9.0, 6.0, 29.0, 26.0, 29.0],
  }
  let multi : @core.Path = {
    verbs: b"\x05\x05",
    coordinates: [6.0, 9.0, 26.0, 29.0, 6.0, 9.0, 5.0, 6.0],
  }
  for path in [clockwise, counter] {
    let result = tile_synthetic_pdf(tile_test_png(), path=Some(path))
    assert_true(@utf8.decode_lossy(result.bytes).contains("f*\nQ"))
    assert_true(result.bytes.to_string().contains("/PatternType 1"))
  }
  for path in [bad, multi] {
    let result = tile_synthetic_pdf(tile_test_png(), path=Some(path))
    let legacy = tile_synthetic_pdf(tile_test_png(), path=Some(path), repeat=3)
    assert_eq(result.bytes, legacy.bytes)
    assert_eq(result.warnings, legacy.warnings)
  }
}

///|
test "tile decoder budget includes rejected and missing unique hashes" {
  let resources = PdfResources::new(PdfWriter::new())
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("img", tile_test_png())
  let doc = @core.open_single(
    conic_test_bytes(@core.ObjectBuilder::new(), writer~),
  )
  for i in 0..<32 {
    let missing = "0".repeat(30) +
      hex_digit(i / 16).to_string() +
      hex_digit(i % 16).to_string()
    assert_true(resources.get_tile(doc, missing) is None)
    assert_true(resources.get_tile(doc, missing) is None)
  }
  assert_eq(resources.tile_sources.length(), 32)
  assert_true(resources.get_tile(doc, hash) is None)
  assert_eq(resources.tile_patterns.length(), 0)
}

///|
test "tile pattern allocation is capped separately and reuses existing pattern" {
  let resources = PdfResources::new(PdfWriter::new())
  let writer = @core.DocumentWriter::new()
  let hash = writer.add_part("img", tile_test_png())
  let doc = @core.open_single(
    conic_test_bytes(@core.ObjectBuilder::new(), writer~),
  )
  guard resources.get_tile(doc, hash) is Some(tile) else {
    fail("valid tile rejected")
  }
  for i in 0..<128 {
    assert_eq(
      resources.tile_pattern(
        hash,
        (1.0, 0.0, 0.0, 1.0, i.to_double(), 3.0),
        tile,
      ),
      "Tile" + i.to_string(),
    )
  }
  assert_eq(
    resources.tile_pattern(hash, (1.0, 0.0, 0.0, 1.0, 129.0, 3.0), tile),
    "",
  )
  assert_eq(
    resources.tile_pattern(hash, (1.0, 0.0, 0.0, 1.0, 0.0, 3.0), tile),
    "Tile0",
  )
  assert_eq(resources.tile_patterns.length(), 128)
  assert_eq(resources.images.length(), 0)
  assert_eq(resources.image_cache.length(), 0)
}

///|
test "valid PNG header and CRCs are not enough for a tile" {
  let png = tile_test_png()
  let bad_crc = png[:png.length() - 1].to_owned() + b"\x00"
  assert_false(
    tile_synthetic_pdf(bad_crc).bytes.to_string().contains("/PatternType 1"),
  )
  assert_false(
    tile_synthetic_pdf(tile_test_png(corrupt=true)).bytes
    .to_string()
    .contains("/PatternType 1"),
  )
  // Build a legal grayscale PNG with an explicit transparent sample that
  // happens to be unused. This slice still excludes the tRNS contract.
  let trns = @buffer.Buffer()
  trns.write_bytes(b"\x89PNG\x0d\x0a\x1a\x0a")
  tile_test_chunk(
    trns, b"IHDR", b"\x00\x00\x00\x02\x00\x00\x00\x02\x08\x00\x00\x00\x00",
  )
  tile_test_chunk(trns, b"tRNS", b"\x00\x00")
  tile_test_chunk(
    trns,
    b"IDAT",
    @png_zlib.compress(b"\x00\x10\x20\x00\x50\x60"[:]),
  )
  tile_test_chunk(trns, b"IEND", b"")
  let res = tile_synthetic_pdf(trns.to_bytes())
  assert_false(res.bytes.to_string().contains("/PatternType 1"))
  assert_false(res.bytes.to_string().contains("/SMask"))
}

///|
test "tile source verifies BDF part kind encoding and actual hash" {
  let writer = @core.DocumentWriter::new()
  let png = tile_test_png()
  let good = writer.add_part("img", png)
  let doc = @core.open_single(
    conic_test_bytes(@core.ObjectBuilder::new(), writer~),
  )
  assert_true(read_pdf_tile(doc, good) is Some(_))
  let fake = "ffffffffffffffffffffffffffffffff"
  let parts = [
    for part in doc.manifest.parts => {
      if part.hash == good {
        { ..part, hash: fake, }
      } else {
        part
      }
    }
  ]
  let manifest = { ..doc.manifest, parts, }
  let stale = { ..doc, manifest, }
  assert_true(read_pdf_tile(stale, fake) is None)
  for part in doc.manifest.parts {
    if part.hash == good {
      for
        invalid in [
          { ..part, kind: "obj", },
          { ..part, encoding: "deflate-raw", },
          { ..part, size: 256 * 1024 + 1, },
          { ..part, length: 256 * 1024 + 1, },
        ] {
        let parts = [
          for entry in doc.manifest.parts => {
            if entry.hash == good {
              invalid
            } else {
              entry
            }
          }
        ]
        let manifest = { ..doc.manifest, parts, }
        assert_true(read_pdf_tile({ ..doc, manifest, }, good) is None)
      }
    }
  }
}
