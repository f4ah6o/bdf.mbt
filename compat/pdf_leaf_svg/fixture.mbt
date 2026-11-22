///|
#export_name("svg_bdf")
pub fn svg_bdf(bytes : Bytes) -> Bytes {
  let converted = try! @image.convert(bytes)
  guard converted.format == "svg" &&
    !converted.animated &&
    converted.warnings.is_empty() else {
    abort("neutral SVG failed standalone conversion")
  }
  converted.bdf
}

///|
#export_name("export_pdf")
pub fn export_pdf(bytes : Bytes) -> Bytes {
  (try! @pdf.write_bytes(bytes, @pdf.PdfOptions::new())).bytes
}

///|
#export_name("export_warnings")
pub fn export_warnings(bytes : Bytes) -> String {
  (try! @pdf.write_bytes(bytes, @pdf.PdfOptions::new())).warnings.join("\n")
}

///|
fn make_leaf_control(
  object : @core.ObjectBuilder,
  writer : @core.DocumentWriter,
) -> Json raise {
  let hash = writer.add_part("obj", object.encode())
  Json::object({
    "w": Json::number(128.0),
    "h": Json::number(128.0),
    "layers": Json::array([
      Json::object({ "role": Json::string("body"), "obj": Json::string(hash) }),
    ]),
  })
}

///|
#export_name("control_bdf")
pub fn control_bdf(svg : Bytes, jpeg : Bytes, mode : Int32) -> Bytes {
  try! ({
    let writer = @core.DocumentWriter::new()
    let object = @core.ObjectBuilder::new()
    let png = @raster.encode_png(
      2, 2, b"\xff\x00\x00\xff\x00\xff\x00\x80\x00\x00\xff\xff\x20\x40\x60\xff",
    )
    let png_idx = object.add_image(writer.add_part("img", png))
    let jpeg_idx = object.add_image(writer.add_part("img", jpeg))
    let svg_part = writer.add_part("img", svg)
    let svg_idx = object.add_image(svg_part)
    if mode == 1 {
      object.image(svg_idx, 4.0F, 4.0F, 36.0F, 36.0F)
    }
    object.smoothing(false, 0)
    object.image(png_idx, 10.0F, 72.0F, 24.0F, 24.0F)
    object.image_sub(
      jpeg_idx, 0.0F, 0.0F, 6.0F, 6.0F, 80.0F, 80.0F, 24.0F, 24.0F,
    )
    if mode == 2 {
      object.image(svg_idx, 4.0F, 4.0F, 36.0F, 36.0F)
    }
    object.fill_color(0x404060ffU)
    object.fill_rect(110.0F, 5.0F, 6.0F, 6.0F)
    let pages = [make_leaf_control(object, writer)]
    if mode == 1 || mode == 2 {
      let second = @core.ObjectBuilder::new()
      let idx = second.add_image(svg_part)
      second.alpha(0.5F)
      second.image(idx, 48.0F, 52.0F, 72.0F, 72.0F)
      pages.push(make_leaf_control(second, writer))
    }
    writer.add_view(
      Json::object({
        "id": Json::string("leaf-svg-control"),
        "kind": Json::string("fixed"),
        "pages": Json::array(pages),
      }),
    )
    writer.write_single()
  })
}

///|
#export_name("fallback_bdf")
pub fn fallback_bdf(svg : Bytes, operation : Int32, order : Int32) -> Bytes {
  try! ({
    let writer = @core.DocumentWriter::new()
    let object = @core.ObjectBuilder::new()
    let id = object.add_image(writer.add_part("img", svg))
    let unused = fn() raise {
      match operation {
        1 =>
          object.image_sub(
            id, 0.0F, 0.0F, 16.0F, 16.0F, 60.0F, 60.0F, 32.0F, 32.0F,
          )
        2 | 3 => {
          object.save()
          object.transform(0.0F, 1.0F, -1.0F, 0.0F, 118.0F, 0.0F)
          if operation == 2 {
            object.image(id, 60.0F, 60.0F, 32.0F, 32.0F)
          }
          object.restore()
        }
        _ => ()
      }
    }
    if order < 0 {
      unused()
    }
    if order != 0 {
      object.image(id, 4.0F, 4.0F, 36.0F, 36.0F)
    }
    if order >= 0 {
      unused()
    }
    writer.add_view(
      Json::object({
        "id": Json::string("leaf-svg-fallback"),
        "kind": Json::string("fixed"),
        "pages": Json::array([make_leaf_control(object, writer)]),
      }),
    )
    writer.write_single()
  })
}
