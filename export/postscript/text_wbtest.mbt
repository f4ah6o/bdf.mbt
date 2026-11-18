// Locally constructed minimal TTF: empty space, square A, triangle B.

///|
fn ps_text_test_font() -> Bytes {
  b"\x00\x01\x00\x00\x00\x08\x00\x00\x00\x00\x00\x00\x4f\x53\x2f\x32\x00\x00\x00\x00\x00\x00\x00\x8c\x00\x00\x00\x4e\x63\x6d\x61\x70\x00\x00\x00\x00\x00\x00\x00\xdc\x00\x00\x00\x5c\x67\x6c\x79\x66\x00\x00\x00\x00\x00\x00\x01\x38\x00\x00\x00\x40\x68\x65\x61\x64\x00\x00\x00\x00\x00\x00\x01\x78\x00\x00\x00\x36\x68\x68\x65\x61\x00\x00\x00\x00\x00\x00\x01\xb0\x00\x00\x00\x24\x68\x6d\x74\x78\x00\x00\x00\x00\x00\x00\x01\xd4\x00\x00\x00\x10\x6c\x6f\x63\x61\x00\x00\x00\x00\x00\x00\x01\xe4\x00\x00\x00\x14\x6d\x61\x78\x70\x00\x00\x00\x00\x00\x00\x01\xf8\x00\x00\x00\x06\x00\x00\x00\x00\x01\x90\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01\x00\x03\x00\x01\x00\x00\x00\x0c\x00\x06\x00\x50\x00\x00\x00\x20\x00\x23\x00\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x03\x00\x01\x00\x00\x00\x00\x01\xf4\x01\xf4\x00\x03\x00\x00\x01\x01\x01\x01\x00\x00\x01\xf4\x00\x00\xfe\x0c\x00\x00\x00\x00\x01\xf4\x00\x00\x00\x01\x00\x00\x00\x00\x01\xf4\x01\xf4\x00\x02\x00\x00\x01\x01\x01\x00\x00\x01\xf4\xff\x06\x00\x00\x00\x00\x01\xf4\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x03\xe8\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01\x00\x00\x00\x00\x00\x00\x00\x00\x03\x20\xff\x38\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x04\x02\x58\x00\x00\x02\x58\x00\x00\x02\x58\x00\x00\x02\x58\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x22\x00\x00\x00\x40\x00\x01\x00\x00\x00\x04\x00\x00"
}

///|
fn ps_text_test_doc() -> (@core.Document, @core.Font) raise {
  let w = @core.DocumentWriter::new()
  let hash = w.add_part("font", ps_text_test_font())
  (
    @core.open_single(w.write_single()),
    { hash: Some(hash), family: "Test", weight: 400, style: 0, },
  )
}

///|
test "PS glyph outlines preserve user coordinates and tracking" {
  let (d, f) = ps_text_test_doc()
  let cache = PsTextCache::new()
  let p = cache.paths(d, Some(f), None, "AA", 10, 20, 0, 10, 0, 0, 0, 2)
  assert_true(p.contains("10 20 m"))
  assert_true(p.contains("18 20 m"))
  assert_false(p.contains("scale"))
  assert_false(p.contains("fill"))
  assert_eq(cache.count(), 1)
  let scaled = cache.paths(d, Some(f), None, "AA", 10, 20, 32, 10, 0, 0, 0, 2)
  assert_true(scaled.contains("26 20 m"))
  let right = cache.paths(d, Some(f), None, "AA", 10, 20, 0, 10, 1, 0, 0, 2)
  assert_true(right.contains("-6 20 m"))
  let centered = cache.paths(d, Some(f), None, "AA", 10, 20, 0, 10, 2, 0, 0, 2)
  assert_true(centered.contains("2 20 m"))
  let top = cache.paths(d, Some(f), None, "A", 10, 20, 0, 10, 0, 1, 0, 0)
  assert_true(top.contains("10 28 m"))
}

///|
test "PS explicit fallback never silently creates missing glyphs" {
  let (d, _) = ps_text_test_doc()
  let cache = PsTextCache::new()
  assert_true(
    cache
    .paths(d, None, Some(ps_text_test_font()), "A", 0, 0, 0, 10, 0, 0, 0, 0)
    .contains("m"),
  )
  for text in ["Z", "A\u{301}", "مرحبا", "a\u{200d}b", "A\u{fe0f}"] {
    let bad = try {
      ignore(
        cache.paths(
          d,
          None,
          Some(ps_text_test_font()),
          text,
          0,
          0,
          0,
          10,
          0,
          0,
          0,
          0,
        ),
      )
      false
    } catch {
      _ => true
    }
    assert_true(bad)
  }
  let missing = try {
    ignore(
      PsTextCache::new().paths(d, None, None, "A", 0, 0, 0, 10, 0, 0, 0, 0),
    )
    false
  } catch {
    _ => true
  }
  assert_true(missing)
}

///|
test "PS text rejects nonfinite geometry and synthetic style" {
  let (d, f) = ps_text_test_doc()
  let cache = PsTextCache::new()
  for size in [1.0 / 0.0, 0.0 / 0.0, -1.0] {
    let bad = try {
      ignore(cache.paths(d, Some(f), None, "A", 0, 0, 0, size, 0, 0, 0, 0))
      false
    } catch {
      _ => true
    }
    assert_true(bad)
  }
  let bold = { ..f, weight: 700, }
  let bad = try {
    ignore(cache.paths(d, Some(bold), None, "A", 0, 0, 0, 10, 0, 0, 0, 0))
    false
  } catch {
    _ => true
  }
  assert_true(bad)
  let rtl = try {
    ignore(cache.paths(d, Some(f), None, "AB", 0, 0, 0, 10, 0, 0, 2, 0))
    false
  } catch {
    _ => true
  }
  assert_true(rtl)
  assert_eq(cache.paths(d, Some(f), None, "", 0, 0, 0, 10, 0, 0, 0, 0), "")
  assert_eq(cache.paths(d, Some(f), None, "A", 0, 0, 0, 0, 0, 0, 0, 0), "")
  assert_eq(cache.count(), 0)
}

///|
test "PS quadratic outlines convert to cubic without CTM changes" {
  let p = ps_text_outline(
    [@sfnt.Move(0, 0), @sfnt.Quad(3, 3, 6, 0), @sfnt.Close],
    10,
    20,
    2,
    -2,
  )
  assert_true(p.contains("14 16 18 16 22 20 c"))
  assert_true(p.contains("h"))
}

///|
test "PS text baseline alignment and negative tracking follow upstream" {
  let (d, f) = ps_text_test_doc()
  let cache = PsTextCache::new()
  for
    (baseline, y) in [
      (0, "20"),
      (1, "28"),
      (2, "23"),
      (3, "18"),
      (4, "26.4"),
      (5, "18"),
    ] {
    let p = cache.paths(d, Some(f), None, "A", 10, 20, 0, 10, 0, baseline, 0, 0)
    assert_true(p.contains("10 " + y + " m"))
  }
  let neg = cache.paths(d, Some(f), None, "AA", 10, 20, 0, 10, 0, 0, 0, -2)
  assert_true(neg.contains("14 20 m"))
  let start = cache.paths(d, Some(f), None, "A", 10, 20, 0, 10, 3, 0, 1, 0)
  assert_true(start.contains("10 20 m"))
  let end = cache.paths(d, Some(f), None, "A", 10, 20, 0, 10, 4, 0, 1, 0)
  assert_true(end.contains("4 20 m"))
  assert_eq(
    cache.paths(d, Some(f), None, "A A", 0, 0, 0, 10, 0, 0, 0, 0),
    cache.paths(d, Some(f), None, "A\tA", 0, 0, 0, 10, 0, 0, 0, 0),
  )
}

///|
test "PS text cache and run limits fail instead of truncating" {
  let (d, f) = ps_text_test_doc()
  let cache = PsTextCache::new()
  ignore(cache.paths(d, Some(f), None, "A", 0, 0, 0, 10, 0, 0, 0, 0))
  cache.glyphs = 4096
  // Existing cached glyph remains usable, but a new glyph cannot bypass budget.
  ignore(cache.paths(d, Some(f), None, "A", 0, 0, 0, 10, 0, 0, 0, 0))
  let fail_new = try {
    ignore(cache.paths(d, Some(f), None, "B", 0, 0, 0, 10, 0, 0, 0, 0))
    false
  } catch {
    _ => true
  }
  assert_true(fail_new)
  assert_eq(cache.count(), 1)
  let huge = String::from_array(Array::make(8193, 'A'))
  let fail_run = try {
    ignore(cache.paths(d, Some(f), None, huge, 0, 0, 0, 10, 0, 0, 0, 0))
    false
  } catch {
    _ => true
  }
  assert_true(fail_run)
  for flags in [2, 256, 512] {
    let font = ps_text_test_font().to_array()
    // Sorted directory: OS/2 starts after the 8-entry directory at 140.
    font[148] = (flags / 256).to_byte()
    font[149] = (flags % 256).to_byte()
    let restricted = try {
      ignore(
        PsTextCache::new().paths(
          d,
          None,
          Some(Bytes::from_array(font)),
          "A",
          0,
          0,
          0,
          10,
          0,
          0,
          0,
          0,
        ),
      )
      false
    } catch {
      _ => true
    }
    assert_true(restricted)
  }
}

///|
test "PS WOFF2 preflight rejects directory bombs before decompression" {
  for
    data in [
      b"wOF2", b"wOF2\x00\x01\x00\x00\x00\x00\x00\x30\xff\xff\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00",
    ] {
    let bad = try {
      ps_text_woff2_limit(data)
      false
    } catch {
      _ => true
    }
    assert_true(bad)
  }
}

///|
test "PS baselines use hhea not Canvas OS2 win metrics" {
  let (d, _) = ps_text_test_doc()
  let data = ps_text_test_font().to_array()
  // OS/2 begins at 140; deliberately make win ascent/descent symmetric.
  data[214] = 3
  data[215] = 232
  data[216] = 3
  data[217] = 232
  let p = PsTextCache::new().paths(
    d,
    None,
    Some(Bytes::from_array(data)),
    "A",
    10,
    20,
    0,
    10,
    0,
    1,
    0,
    0,
  )
  assert_true(p.contains("10 28 m"))
}

///|
test "PS Type3 shares placement and persists deterministic resources" {
  let (d, f) = ps_text_test_doc()
  let cache = PsTextCache::new()
  let first = cache.fill_text(
    d,
    Some(f),
    None,
    "ABA",
    10,
    20,
    0,
    10,
    0,
    0,
    0,
    2,
  )
  assert_true(first.contains("[10 0 0 -10 0 0]"))
  assert_true(first.contains("10 20 m <000100>"))
  assert_true(first.contains("[8 8 6] xshow n"))
  let defs = cache.definitions(100000)
  assert_true(defs.contains("/FontType 3"))
  assert_true(defs.contains("/FontMatrix [1 1000 div 0 0 1 1000 div 0 0]"))
  assert_true(defs.contains("600 0 0 0 500 500 setcachedevice"))
  assert_eq(cache.count(), 1)
  assert_eq(cache.type3_banks.length(), 1)
  let page2 = cache.fill_text(
    d,
    Some(f),
    None,
    "BA",
    10,
    20,
    32,
    10,
    2,
    1,
    0,
    2,
  )
  assert_true(page2.contains("[20 0 0 -10 0 0]"))
  assert_true(page2.contains("-6 28 m <0100>"))
  assert_eq(cache.definitions(100000), defs)
  assert_true(
    cache.paths(d, Some(f), None, "A", 0, 0, 0, 10, 0, 0, 0, 0).contains("m"),
  )
  assert_eq(cache.definitions(100000), defs)
  assert_eq(cache.definitions(defs.length()), defs)
  let rejected = try {
    ignore(cache.definitions(defs.length() - 1))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
  assert_eq(cache.definitions(100000), defs)
}

///|
test "PS Type3 failed runs do not install banks or codes" {
  let (d, f) = ps_text_test_doc()
  let cache = PsTextCache::new()
  for text in ["AZ", "A\u{301}"] {
    let failed = try {
      ignore(cache.fill_text(d, Some(f), None, text, 0, 0, 0, 10, 0, 0, 0, 0))
      false
    } catch {
      _ => true
    }
    assert_true(failed)
    assert_eq(cache.definitions(10000), "")
    assert_eq(cache.count(), 0)
  }
  // This position passes general outline range checks but fails Type3 Num.
  let failed = try {
    ignore(
      cache.fill_text(d, Some(f), None, "A", 2000000000, 0, 0, 10, 0, 0, 0, 0),
    )
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_eq(cache.type3_codes.length(), 0)
  assert_eq(cache.type3_banks.length(), 0)
  assert_eq(cache.count(), 0)
  let good = cache.fill_text(d, Some(f), None, "B", 0, 0, 0, 10, 0, 0, 0, 0)
  assert_true(good.contains("<00>"))
  let saved = cache.definitions(10000)
  let failed = try {
    ignore(
      cache.fill_text(d, Some(f), None, "A", 0, 0, 0, 0.0000001, 0, 0, 0, 0),
    )
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_eq(cache.definitions(10000), saved)
}

///|
test "PS Type3 explicit fallback changes banks without losing placement" {
  let original = ps_text_test_font()
  let modified = original.to_array()
  // format 6 cmap: A becomes missing in the primary; B remains available.
  modified[308] = 0
  modified[309] = 0
  let w = @core.DocumentWriter::new()
  let hash = w.add_part("font", Bytes::from_array(modified))
  let d = @core.open_single(w.write_single())
  let f : @core.Font = {
    hash: Some(hash),
    family: "Test",
    weight: 400,
    style: 0,
  }
  let cache = PsTextCache::new()
  let p = cache.fill_text(
    d,
    Some(f),
    Some(original),
    "BAB",
    10,
    20,
    0,
    10,
    0,
    0,
    0,
    1,
  )
  assert_true(p.contains("/BDFT0 findfont"))
  assert_true(p.contains("/BDFT1 findfont"))
  assert_true(p.contains("10 20 m <00>"))
  assert_true(p.contains("17 20 m <00>"))
  assert_true(p.contains("24 20 m <00>"))
  assert_eq(cache.count(), 2)
}

///|
test "PS Type3 code allocator crosses 256 glyphs without byte wrapping" {
  let cache = PsTextCache::new()
  let (key, face) = cache.face(ps_text_test_font())
  let placed : Array[(String, PsTextFace, Int32, Double)] = []
  // Exercise the allocator independently of a large fixture font. All 257
  // outlines are synthetic; glyph geometry parsing is tested separately.
  for gid in 0..<257 {
    face.outlines[gid] = [
      @sfnt.Move(0, 0),
      @sfnt.Line(20, 0),
      @sfnt.Line(10, 20),
      @sfnt.Close,
    ]
    placed.push((key, face, gid, gid.to_double()))
  }
  let p = cache.type3_run(placed, 0, 20, 0, 1, 10)
  assert_eq(cache.type3_banks.length(), 2)
  assert_eq(cache.type3_banks[0].glyphs.length(), 256)
  assert_eq(cache.type3_banks[1].glyphs.length(), 1)
  assert_true(p.contains("FEFF>"))
  assert_true(p.contains("/BDFT1 findfont"))
  assert_true(p.contains("256 20 m <00>"))
  let defs = cache.definitions(200000)
  assert_true(defs.contains("/g255 {"))
  assert_false(defs.contains("/g256 {"))
}

///|
test "PS Type3 cache boxes include Bezier control hull and empty glyphs" {
  assert_eq(ps_type3_box([]), (0, 0, 0, 0))
  let box = ps_type3_box([
    @sfnt.Move(0, 0),
    @sfnt.Quad(90, 150, 30, 0),
    @sfnt.Cubic(-20, -40, 200, 300, 0, 0),
    @sfnt.Close,
  ])
  assert_eq(box, (-20, -40, 200, 300))
  assert_eq(ps_type3_num(-1.23455, 10000), "-1.2346")
  let (d, f) = ps_text_test_doc()
  let cache = PsTextCache::new()
  ignore(cache.fill_text(d, Some(f), None, " ", 0, 0, 0, 10, 0, 0, 0, 0))
  assert_true(cache.definitions(10000).contains("600 0 0 0 0 0 setcachedevice"))
}
