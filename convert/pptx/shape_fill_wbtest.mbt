///|
fn pptx_fill_test_shape(
  fill : String,
  geometry~ : String = "roundRect",
) -> String {
  "<p:sp><p:nvSpPr><p:cNvPr id=\"2\" name=\"Synthetic fill\"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x=\"457200\" y=\"914400\"/><a:ext cx=\"1828800\" cy=\"914400\"/></a:xfrm><a:prstGeom prst=\"" +
  geometry +
  "\"/>" +
  fill +
  "<a:ln><a:noFill/></a:ln></p:spPr></p:sp>"
}

///|
test "PPTX pct5 default is a two-foreground-pixel RGBA tile" {
  let pixels = pptx_pct5_pixels(0x4472c47fU, 0xffffffffU)
  assert_eq(pixels.length(), 256)
  let mut foreground = 0
  for i in 0..<64 {
    if pixels[i * 4] == 0x44 {
      foreground += 1
      assert_eq(pixels[i * 4 + 3], 0x7f)
    } else {
      assert_eq(pixels[i * 4], 0xff)
      assert_eq(pixels[i * 4 + 3], 0xff)
    }
  }
  assert_eq(foreground, 2)
  assert_eq(pixels[0], 0x44)
  assert_eq(pixels[(4 * 8 + 4) * 4], 0x44)
  let result = convert(
    pptx_test_deck(
      pptx_test_slide_prefix +
      pptx_fill_test_shape(
        "<a:pattFill><a:fgClr><a:srgbClr val=\"4472C4\"><a:alpha val=\"50000\"/></a:srgbClr></a:fgClr></a:pattFill>",
      ) +
      pptx_test_slide_suffix,
      [],
    ),
  )
  let doc = @core.open_single(result.bdf)
  let res = @core.decode_object_resources(
    doc.part(pptx_body_layer(doc.manifest).object),
  )
  assert_eq(res.paints.length(), 1)
  guard res.paints[0] is @core.Pattern(index, repeat, matrix) else {
    fail("missing pattern")
  }
  assert_eq(repeat, 0)
  assert_eq(matrix, [0.75, 0.0, 0.0, 0.75, 36.0, 72.0])
  assert_eq(
    doc.part(res.object.images[index]),
    @raster.encode_png(8, 8, pixels),
  )
  assert_true(
    pptx_figure_body_commands(result).any(fn(c) { c is @render.FillPaint(_) }),
  )
}

///|
test "PPTX unknown preset is warned and never approximated with a solid fill" {
  let result = convert(
    pptx_test_deck(
      pptx_test_slide_prefix +
      pptx_fill_test_shape("<a:pattFill prst=\"pct50\"/>") +
      pptx_test_slide_suffix,
      [],
    ),
  )
  assert_true(
    result.warnings.any(fn(s) { s.contains("unsupported preset pct50") }),
  )
  let commands = pptx_figure_body_commands(result)
  assert_true(
    !commands.any(fn(c) {
      c is @render.FillPath(_, _) || c is @render.FillPaint(_)
    }),
  )
}

///|
fn pptx_fill_test_image(
  fill : String,
  target : String,
  media : Bytes,
  rotation~ : String = "",
) -> PptxResult raise {
  let rel = "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"img\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/image\" Target=\"" +
    target +
    "\"/></Relationships>"
  let files = [
    ("_rels/.rels", @utf8.encode(pptx_test_root_rels)),
    ("ppt/presentation.xml", @utf8.encode(pptx_test_presentation)),
    (
      "ppt/_rels/presentation.xml.rels",
      @utf8.encode(pptx_test_presentation_rels),
    ),
    (
      "ppt/slides/slide1.xml",
      @utf8.encode(
        pptx_test_slide_prefix +
        pptx_fill_test_shape(fill, geometry="ellipse").replace(
          old="<a:xfrm>",
          new="<a:xfrm rot=\"" + rotation + "\">",
        ) +
        pptx_test_slide_suffix,
      ),
    ),
    ("ppt/slides/_rels/slide1.xml.rels", @utf8.encode(rel)),
    ("ppt/media/pattern.png", media),
  ]
  convert(pptx_test_zip_bytes(files))
}

///|
test "PPTX embedded stretched image fill retains image and isolates ellipse clipping" {
  let png = @raster.encode_png(1, 1, b"\x28\x50\xa0\xff")
  let result = pptx_fill_test_image(
    "<a:blipFill><a:blip xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" r:embed=\"img\"/><a:stretch><a:fillRect/></a:stretch></a:blipFill>",
    "../media/pattern.png", png,
  )
  let commands = pptx_figure_body_commands(result)
  assert_true(commands.any(fn(c) { c is @render.ClipPath(_, _) }))
  assert_true(
    commands.any(fn(c) {
      match c {
        @render.Image(_, x, y, w, h) =>
          x == 36.0 && y == 72.0 && w == 144.0 && h == 72.0
        _ => false
      }
    }),
  )
  assert_true(commands.any(fn(c) { c is @render.Save }))
  assert_true(commands.any(fn(c) { c is @render.Restore }))
  let doc = @core.open_single(result.bdf)
  let res = @core.decode_object_resources(
    doc.part(pptx_body_layer(doc.manifest).object),
  )
  assert_eq(res.object.images.length(), 1)
  assert_eq(doc.part(res.object.images[0]), png)
}

///|
test "PPTX missing and tiled image fills warn instead of silent or solid success" {
  for suffix in ["<a:tile/>", "<a:stretch><a:fillRect/></a:stretch>"] {
    let result = pptx_fill_test_image(
      "<a:blipFill><a:blip xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" r:embed=\"img\"/>" +
      suffix +
      "</a:blipFill>",
      "../media/missing.png",
      b"",
    )
    assert_true(
      result.warnings.any(fn(s) { s.contains("PPTX image fill omitted:") }),
    )
    assert_true(
      !pptx_figure_body_commands(result).any(fn(c) {
        c is @render.Image(_, _, _, _, _)
      }),
    )
  }
}

///|
test "PPTX non-rotating stretch fill warns rather than rotating the image" {
  for rotate in ["0", "false"] {
    let result = pptx_fill_test_image(
      "<a:blipFill rotWithShape=\"" +
      rotate +
      "\"><a:blip xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" r:embed=\"img\"/><a:stretch><a:fillRect/></a:stretch></a:blipFill>",
      "../media/pattern.png",
      @raster.encode_png(1, 1, b"\x28\x50\xa0\xff"),
      rotation="1800000",
    )
    assert_true(
      result.warnings.any(fn(s) { s.contains("non-rotating image fills") }),
    )
    assert_true(
      !pptx_figure_body_commands(result).any(fn(c) {
        c is @render.Image(_, _, _, _, _)
      }),
    )
  }
}

///|
test "PPTX equivalent zero crop spellings retain stretch fills" {
  for zero in ["0", "+0", "-0", "000", "0%", "+0.00%", "-.0%", "0.%"] {
    let result = pptx_fill_test_image(
      "<a:blipFill><a:blip xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" r:embed=\"img\"/><a:srcRect l=\"" + zero + "\"/><a:stretch><a:fillRect r=\"" + zero + "\"/></a:stretch></a:blipFill>",
      "../media/pattern.png", @raster.encode_png(1, 1, b"\x28\x50\xa0\xff"),
    )
    assert_true(pptx_figure_body_commands(result).any(fn(c) { c is @render.Image(_, _, _, _, _) }))
  }
}

///|
test "PPTX explicit unsupported pattern colors and original geometry are omitted" {
  for (color, geometry) in [("<a:fgClr><a:prstClr val=\"red\"/></a:fgClr>", "rect"), ("<a:bgClr><a:prstClr val=\"red\"/></a:bgClr>", "rect"), ("", "unknownPreset")] {
    let result = convert(pptx_test_deck(pptx_test_slide_prefix + pptx_fill_test_shape("<a:pattFill>" + color + "</a:pattFill>", geometry~) + pptx_test_slide_suffix, []))
    let commands = pptx_figure_body_commands(result)
    assert_true(!commands.any(fn(c) { c is @render.FillPaint(_) }))
    assert_true(result.warnings.any(fn(s) { s.contains("unsupported explicit color") || s.contains("unsupported shape geometry") }))
  }
  let shape = pptx_fill_test_shape("<a:pattFill/>", geometry="rect").replace(old="<a:prstGeom prst=\"rect\"/>", new="<a:custGeom/>")
  let result = convert(pptx_test_deck(pptx_test_slide_prefix + shape + pptx_test_slide_suffix, []))
  assert_true(!pptx_figure_body_commands(result).any(fn(c) { c is @render.FillPaint(_) }))
  assert_true(result.warnings.any(fn(s) { s.contains("unsupported shape geometry") }))
}

///|
test "PPTX crop rejects nonzero and invalid lexical percentages" {
  for crop in ["0e0", "1e-999", "0.0", "1", "0.0001%", "NaN", "Infinity", "", "%", ".%", "00%%"] {
    for rectangle in ["srcRect", "fillRect"] {
      let attribute = " l=\"" + crop + "\""
      let fill = "<a:blipFill><a:blip xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" r:embed=\"img\"/><a:srcRect" + (if rectangle == "srcRect" { attribute } else { "" }) + "/><a:stretch><a:fillRect" + (if rectangle == "fillRect" { attribute } else { "" }) + "/></a:stretch></a:blipFill>"
      let result = pptx_fill_test_image(fill, "../media/pattern.png", @raster.encode_png(1, 1, b"\x28\x50\xa0\xff"))
      assert_true(!pptx_figure_body_commands(result).any(fn(c) { c is @render.Image(_, _, _, _, _) }))
      assert_true(result.warnings.any(fn(s) { s.contains("only unmodified stretch fills") }))
    }
  }
}

///|
test "PPTX explicit pattern sRGB validates six hex digits" {
  for key in ["fgClr", "bgClr"] {
    for hex in ["GG0000", "00000", "0000000", "", "#000000", "000000"] {
      let fill = "<a:pattFill><a:" + key + "><a:srgbClr val=\"" + hex + "\"/></a:" + key + "></a:pattFill>"
      let result = convert(pptx_test_deck(pptx_test_slide_prefix + pptx_fill_test_shape(fill) + pptx_test_slide_suffix, []))
      let drawn = pptx_figure_body_commands(result).any(fn(c) { c is @render.FillPaint(_) })
      assert_eq(drawn, hex == "000000")
      if hex != "000000" { assert_true(result.warnings.any(fn(s) { s.contains("unsupported explicit color") })) }
    }
  }
}
