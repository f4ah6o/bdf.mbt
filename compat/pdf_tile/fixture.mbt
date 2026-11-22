///|
#export_name("tile_bdf")
pub fn tile_bdf(rotated : Bool, mode : Int32) -> Bytes {
  guard mode >= 0 && mode <= 6 else { abort("invalid tile fixture mode") }
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let pixels : Array[Byte] = []
  let colors : Array[Bytes] = [
    b"\xff\x10\x20\xff", b"\x20\xe0\x12\xff", b"\x40\x20\xe0\xff", b"\xe0\xc0\x10\xff",
  ]
  for y in 0..<8 {
    for x in 0..<8 {
      let i = y / 4 * 2 + x / 4
      for b in colors[i] {
        pixels.push(b)
      }
    }
  }
  let png = try! @raster.encode_png(8, 8, Bytes::from_array(pixels))
  let img = object.add_image(try! writer.add_part("img", png))
  object.smoothing(false, 0)
  // 0: tile only; 1–4: each direct operator before/after the tile;
  // 5–6: pure legacy controls, without any tile paint or fill.
  let direct = fn(crop : Bool) {
    if crop {
      try! object.image_sub(
        img, 1.0F, 1.0F, 4.0F, 4.0F, 100.0F, 100.0F, 16.0F, 16.0F,
      )
    } else {
      try! object.image(img, 100.0F, 100.0F, 16.0F, 16.0F)
    }
  }
  if mode == 1 || mode == 3 {
    direct(mode == 3)
  }
  if mode < 5 {
    object.save()
    if rotated {
      object.transform(0.0F, 1.0F, -1.0F, 0.0F, 103.0F, 15.0F)
      object.clip_rect(14.0F, 15.0F, 38.0F, 31.0F)
    }
    let paint = object.add_paint(
      @core.Pattern(img, 0, [1.5, 0.0, 0.0, 1.5, 7.0, 9.0]),
    )
    try! object.fill_paint(paint)
    if rotated {
      let path = object.add_path(
        @core.Inline({
          verbs: b"\x00\x01\x01\x01\x04",
          coordinates: [12.0, 13.0, 56.0, 13.0, 56.0, 49.0, 12.0, 49.0],
        }),
      )
      try! object.fill_path(path, 1)
    } else {
      object.fill_rect(12.0F, 13.0F, 44.0F, 36.0F)
    }
    object.restore()
  }
  object.fill_color(0x010204ffU)
  object.fill_rect(0.0F, 0.0F, 3.0F, 3.0F)
  if mode == 2 || mode == 4 || mode >= 5 {
    direct(mode == 4 || mode == 6)
  }
  let hash = try! writer.add_part("obj", object.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("page"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(128.0),
          "h": Json::number(128.0),
          "layers": Json::array([
            Json::object({
              "role": Json::string("body"),
              "obj": Json::string(hash),
            }),
          ]),
        }),
      ]),
    }),
  )
  try! writer.write_single()
}

///|
#export_name("tile_pdf")
pub fn tile_pdf(input : Bytes) -> Bytes {
  (try! @pdf.write_bytes(input, @pdf.PdfOptions::new())).bytes
}

///|
#export_name("tile_warnings")
pub fn tile_warnings(input : Bytes) -> String {
  (try! @pdf.write_bytes(input, @pdf.PdfOptions::new())).warnings.join("\n")
}

///|
#export_name("tile_pptx_bdf")
pub fn tile_pptx_bdf(input : Bytes) -> Bytes {
  let result = try! @pptx.convert(input)
  guard result.pages == 1 &&
    result.warnings ==
    ["no fonts found; text is laid out with estimated metrics and not embedded"] else {
    abort("synthetic PPTX unexpectedly warned: " + result.warnings.join(" | "))
  }
  result.bdf
}

///|
fn tile_probe(input : Bytes) -> (Int32, Array[Double], Bytes) raise {
  let doc = @core.open_single(input)
  for view in doc.manifest.views {
    for page in view.pages {
      for layer in page.layers {
        let res = @core.decode_object_resources(doc.part(layer.object))
        for brush in res.paints {
          if brush is @core.Pattern(index, repeat, matrix) {
            return (repeat, matrix, doc.part(res.object.images[index]))
          }
        }
      }
    }
  }
  abort("no pattern in synthetic BDF")
}

///|
#export_name("tile_pptx_paint")
pub fn tile_pptx_paint(input : Bytes) -> String {
  let (repeat, matrix, _) = try! tile_probe(input)
  Json::object({
    "repeat": Json::number(repeat.to_double()),
    "matrix": Json::array([ for v in matrix => Json::number(v) ]),
  }).stringify()
}

///|
#export_name("tile_pptx_png")
pub fn tile_pptx_png(input : Bytes) -> Bytes {
  let (_, _, png) = try! tile_probe(input)
  png
}
