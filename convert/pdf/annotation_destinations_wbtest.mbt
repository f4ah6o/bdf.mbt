///|
fn destination_link_pdf(
  entries : String,
  rotate~ : Bool = false,
  unbalanced~ : Bool = false,
  include~ : Bool = true,
  duplicate_page~ : Bool = false,
  rect~ : String = "10 20 30 40",
  suffix~ : String = "",
  page_boxes~ : String = "",
) -> Bytes {
  let rotation = if rotate { " /Rotate 90" } else { "" }
  let annotation = if include { " /Annots [6 0 R]" } else { "" }
  let content = if unbalanced {
    "0 1 0 rg 1 2 3 4 re f 2 0 0 2 30 40 cm"
  } else {
    "0 1 0 rg 1 2 3 4 re f"
  }
  pdf_test_pdf([
    b"<< /Type /Catalog /Pages 2 0 R /Dests 7 0 R /OCProperties << /OCGs [11 0 R] /D << /OFF [11 0 R] >> >> >>",
    if duplicate_page {
      b"<< /Type /Pages /Kids [4 0 R 3 0 R 3 0 R] /Count 3 /MediaBox [0 0 200 200] >>"
    } else {
      b"<< /Type /Pages /Kids [4 0 R 3 0 R] /Count 2 /MediaBox [0 0 200 200] >>"
    },
    b"<< /Type /Page /Parent 2 0 R /Contents 5 0 R >>",
    @utf8.encode("<< /Type /Page /Parent 2 0 R /Contents 5 0 R" +
      annotation + rotation + page_boxes + " >>"),
    pdf_test_stream("", @utf8.encode(content + suffix)),
    @utf8.encode("<< /Type /Annot /Rect [" + rect + "] " + entries + " >>"),
    b"<< /p2 [3 0 R /XYZ null 200 null] /wrapped 8 0 R /loop 9 0 R >>",
    b"<< /D /p2 >>",
    b"<< /D /loop >>",
    b"<< /AA << /E << /S /URI /URI (https://parent.example/) >> >> >>",
    b"<< /Type /OCG /Name (Hidden) >>",
  ])
}

///|
fn destination_link_commands(
  input : Bytes,
  kind~ : String = "fixed",
) -> Array[(Double, Double, Double, Double, String)] raise {
  let result = convert(input, kind~)
  let doc = @core.open_single(result.bdf)
  assert_eq(doc.manifest.views[0].pages.length(), 2)
  let body = doc.manifest.views[0].pages[0].layers[0].object
  let resources = @core.decode_object_resources(doc.part(body))
  let links = []
  for command in @render.compile_object(resources.object) {
    if command is Link(x, y, w, h, url) {
      links.push((x, y, w, h, url))
    }
  }
  links
}

///|
fn destination_link_bounds(
  input : Bytes,
  kind~ : String = "fixed",
) -> Array[(Double, Double, Double, Double)] raise {
  let doc = @core.open_single(convert(input, kind~).bdf)
  let part = doc.manifest.views[0].pages[0].layers[0].object
  let resources = @core.decode_object_resources(doc.part(part))
  @render.extract_text(resources, _ => None).links.map(link => {
    (link.x, link.y, link.width, link.height)
  })
}

///|
test "PDF internal link hitbox remains in default user space after content transforms" {
  for rotate in [false, true] {
    let entry = "/Subtype /Link /Dest /p2"
    let ordinary = destination_link_bounds(destination_link_pdf(entry, rotate~))
    let transformed = destination_link_bounds(
      destination_link_pdf(entry, rotate~, unbalanced=true),
    )
    assert_eq(transformed, ordinary)
    let expected = if rotate { (20.0, 10.0, 20.0, 20.0) } else {
      (10.0, 160.0, 20.0, 20.0)
    }
    assert_eq(ordinary, [expected])
  }
}

///|
test "PDF internal link resolves the real output page order and named destinations" {
  for kind in ["fixed", "flow"] {
    for destination in [
      "/Dest [3 0 R /Fit]",
      "/Dest /p2",
      "/Dest /wrapped",
      "/Dest (p2)",
      "/Dest <7032>",
      "/A << /S /GoTo /D /p2 >>",
      "/A << /S /GoTo /D [3 0 R /Fit] >> /Dest [4 0 R /Fit]",
    ] {
      let input = destination_link_pdf("/Subtype /Link " + destination)
      assert_eq(
        destination_link_commands(input, kind~),
        [(10.0, 20.0, 20.0, 20.0, "#page=2")],
      )
    }
  }
  for rotate in [false, true] {
    for unbalanced in [false, true] {
      let uri = destination_link_commands(destination_link_pdf(
        "/Subtype /Link /A << /S /URI /URI (https://example.test/) >>",
        rotate~,
        unbalanced~,
      ))
      let internal = destination_link_commands(destination_link_pdf(
        "/Subtype /Link /Dest /p2", rotate~, unbalanced~,
      ))
      assert_eq(internal, uri.map(fn(link) {
        let (x, y, w, h, _) = link
        (x, y, w, h, "#page=2")
      }))
    }
  }
}

///|
test "PDF unresolved destinations leave the body and legacy URI behavior unchanged" {
  let omitted = convert(destination_link_pdf("", include=false)).bdf
  for bad in [
    "/Subtype /Link /Dest [99 0 R /Fit]",
    "/Subtype /Link /Dest [3 1 R /Fit]",
    "/Subtype /Link /Dest [5 0 R /Fit]",
    "/Subtype /Link /Dest []",
    "/Subtype /Link /Dest [3 0 R]",
    "/Subtype /Link /Dest [3 0 R /FitR 1 2 3]",
    "/Subtype /Link /Dest [3 0 R /XYZ () null null]",
    "/Subtype /Link /Dest [0 /Fit]",
    "/Subtype /Link /Dest /loop",
    "/Subtype /Link /Dest /missing",
    "/Subtype /Link /Dest /p2 /A << /S /GoTo /D /missing >>",
    "/Subtype /Link /Dest /p2 /A << /S /GoToR /D /p2 /F (foreign.pdf) >>",
    "/Subtype /Link /Dest /p2 /A << /S /JavaScript /JS (noop) >>",
    "/Subtype /Link /Dest /p2 /A 99 0 R",
    "/Subtype /Link /Dest /p2 /F 2",
    "/Subtype /Link /Dest /p2 /F 32",
    "/Subtype /Link /Dest /p2 /OC 11 0 R",
    "/Subtype /Widget /Dest /p2",
  ] {
    assert_eq(convert(destination_link_pdf(bad)).bdf, omitted, msg=bad)
  }
  for entries in [
    "/Subtype /Link /Dest /p2 /A << /S /URI /URI (https://parent.example/) >>",
    "/Subtype /Link /Dest /p2 /AA << /E << /S /URI /URI (https://parent.example/) >> >>",
    "/Subtype /Link /A << /S /GoTo /D /p2 >> /Parent 10 0 R",
  ] {
    assert_eq(
      destination_link_commands(destination_link_pdf(entries)),
      [(10.0, 20.0, 20.0, 20.0, "https://parent.example/")],
    )
  }
}


///|
test "PDF internal links omit ambiguous duplicate output page references" {
  let result = convert(destination_link_pdf(
    "/Subtype /Link /Dest /p2",
    duplicate_page=true,
  ))
  let without = convert(destination_link_pdf("", include=false, duplicate_page=true))
  assert_eq(result.pages, 3)
  assert_eq(result.bdf, without.bdf)
}


///|
test "PDF internal links omit hitboxes invalid at stored BDF precision" {
  let destination = "/Subtype /Link /Dest /p2"
  let cases = [
    ("0 0 1" + "0".repeat(40) + ".0 20", ""),
    ("0 0 0." + "0".repeat(49) + "1 20", ""),
    ("10 20 30 40", " 1 1 1 1.00000000001 0 0 cm"),
  ]
  for (rect, suffix) in cases {
    for kind in ["fixed", "flow"] {
      let input = destination_link_pdf(destination, rect~, suffix~)
      let omitted = destination_link_pdf("", include=false, suffix~)
      assert_eq(convert(input, kind~).bdf, convert(omitted, kind~).bdf)
    }
  }
}

///|
test "PDF internal links undo the stored near-singular content transform" {
  let destination = "/Subtype /Link /Dest /p2"
  for kind in ["fixed", "flow"] {
    for rotate in [false, true] {
      let input = destination_link_pdf(
        destination,
        rotate~,
        suffix=" 1 1 1 1.00000006 0 0 cm",
      )
      let ordinary = destination_link_pdf(destination, rotate~)
      assert_eq(
        destination_link_bounds(input, kind~),
        destination_link_bounds(ordinary, kind~),
      )
    }
  }
}

///|
test "PDF internal links omit displaced hitboxes even when their size is usable" {
  let suffix = " 1 1 1.2 1.20000012 1.2 28.3 cm"
  let destination = "/Subtype /Link /Dest /p2"
  for kind in ["fixed", "flow"] {
    let input = destination_link_pdf(destination, suffix~)
    let omitted = destination_link_pdf("", include=false, suffix~)
    assert_eq(convert(input, kind~).bdf, convert(omitted, kind~).bdf)
  }
}

///|
test "PDF internal links compare the serialized hitbox with the original PDF origin" {
  let destination = "/Subtype /Link /Dest /p2"
  let boxes = [
    " /MediaBox [1000000000 0 1000000200 200]",
    " /MediaBox [999999980 0 1000000220 200] /CropBox [1000000000 0 1000000200 200]",
  ]
  for kind in ["fixed", "flow"] {
    for rotate in [false, true] {
      for page_boxes in boxes {
        let moved = destination_link_pdf(
          destination,
          rotate~,
          page_boxes~,
          rect="1000000020 20 1000000040 40",
        )
        let omitted = destination_link_pdf("/Subtype /Link /Dest /missing", rotate~, page_boxes~)
        assert_eq(convert(moved, kind~).bdf, convert(omitted, kind~).bdf)
        let aligned = destination_link_pdf(
          destination,
          rotate~,
          page_boxes~,
          rect="1000000064 20 1000000084 40",
        )
        let control = destination_link_pdf(destination, rotate~, rect="64 20 84 40")
        assert_eq(
          destination_link_bounds(aligned, kind~),
          destination_link_bounds(control, kind~),
        )
      }
    }
    let rounded_crop = " /MediaBox [999999980 0 1000000240 200] /CropBox [1000000020.5 0 1000000220.5 200]"
    let shifted = destination_link_pdf(
      destination,
      page_boxes=rounded_crop,
      rect="1000000064 20 1000000084 40",
    )
    assert_eq(destination_link_bounds(shifted, kind~), [])
  }
}

///|
test "PDF internal links verify the original and reconstructed far edges" {
  let destination = "/Subtype /Link /Dest /p2"
  let huge = "1000000000000000000"
  let overflow = "1" + "0".repeat(310) + ".0"
  let cases = [
    ("-" + huge + " 20 40 40", ""),
    ("40 40 -" + huge + " 20", ""),
    ("20 -" + huge + " 40 40", ""),
    ("-" + huge + " 20 0 40", " /MediaBox [-60 0 180 200] /CropBox [-40 0 160 200]"),
    ("-" + overflow + " 20 40 40", ""),
    ("20 20 " + overflow + " 40", ""),
  ]
  for kind in ["fixed", "flow"] {
    for rotate in [false, true] {
      for (rect, page_boxes) in cases {
        let input = destination_link_pdf(destination, rotate~, page_boxes~, rect~)
        let omitted = destination_link_pdf(
          "/Subtype /Link /Dest /missing",
          rotate~,
          page_boxes~,
          rect~,
        )
        assert_eq(convert(input, kind~).bdf, convert(omitted, kind~).bdf, msg=rect)
      }
      let ordinary = destination_link_pdf(destination, rotate~)
      let reversed = destination_link_pdf(destination, rotate~, rect="30 40 10 20")
      assert_eq(destination_link_bounds(reversed, kind~), destination_link_bounds(ordinary, kind~))
    }
  }
}
