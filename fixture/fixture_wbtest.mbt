///|
test "demo is deterministic and complete" {
  let a = demo_bytes()
  let b = demo_bytes()
  assert_eq(a, b)
  let d = @core.open_single(a)
  assert_eq(d.manifest.views.length(), 3)
  assert_eq(d.manifest.views[0].pages.length(), 3)
  assert_eq(d.manifest.views[1].pages.length(), 2)
  assert_eq(d.manifest.views[2].tiles.length(), 2)
  assert_eq(
    d.manifest.views[1].pages[0].layers[0].object,
    d.manifest.views[1].pages[1].layers[0].object,
  )
  let mut objects = 0
  for part in d.manifest.parts {
    let data = d.part(part.hash)
    if part.kind == "obj" {
      ignore(@core.decode_object_resources(data))
      objects += 1
    }
  }
  assert_true(objects >= 8)
  for view in d.manifest.views {
    let index = view.text_index.unwrap()
    assert_true(@core.decode_text_index(d.part(index)).length() > 0)
  }
}

///|
test "fixture font measurement" {
  let w = @core.DocumentWriter::new()
  let fonts = load_fonts(w)
  assert_eq(fonts.regular_m.advance("", 12), 0)
  assert_true(fonts.regular_m.advance("Hello", 12) > 25)
  assert_true(fonts.regular_m.advance("Hello", 12) < 45)
  assert_eq(
    fonts.regular_m.advance("AV", 12),
    fonts.regular_m.advance("A", 12) + fonts.regular_m.advance("V", 12),
  )
  assert_true(fonts.regular_m.advance("界", 12) > 0)
}

///|
// Fixed hashes from upstream a5e4d7a6 Go Demo, not candidate outputs.
test "upstream deterministic font table text index and object parts" {
  let d = demo()
  for
    h in [
      "090aad76a07068118a2ee3f77e9d643e", "2111522c0a6938872d5bfcdc5e45535f", "246c29c77ea26dde4fa6af690d11228b",
      "3753cebe24af1101e45fac69b1aadfad", "4595617c171841552b3ad01d0ea36e54", "4efed209e6da6544edd74452def289d5",
      "9bba590ecb4e6639afab9f54862893d9", "a896e506f7ec465274e96618cb3fc4b7", "b89210f5c3e7afbac0a73319144959c3",
      "c67006c8604bb047cc0e6e940243becf", "d38073027e8881151b710a8a7bdb2400", "da70a6209bcea2658fc642855845f586",
      "ef09e73ab01e7f78b39ff67e8e385ef6", "fd748023cac74da3669d66e30e97034e",
    ] {
    assert_true(d.part(h).length() > 0)
  }
}

///|
test "measurement rejects invalid float sizes and malformed fonts" {
  let m = Measurer::new(regular_data)
  for
    size in [
      1.0F / 0.0F,
      -(1.0F / 0.0F),
      0.0F / 0.0F,
      33554432.0F,
      -33554432.0F,
    ] {
    let rejected = try {
      ignore(m.advance("Hello", size))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
  let rejected = try {
    ignore(Measurer::new(b"not a font"))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}
