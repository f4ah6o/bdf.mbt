///|
#export_name("gradient_pdf")
pub fn gradient_pdf(kind : Int32) -> Bytes {
  gradient_result(kind).bytes
}

///|
#export_name("gradient_warnings")
pub fn gradient_warnings(kind : Int32) -> String {
  gradient_result(kind).warnings.join("\n")
}

///|
fn gradient_result(kind : Int32) -> @pdf.PdfResult {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let stops : Array[@core.ColorStop] = [
    { offset: 0.0, color: 0xff0000ffU.reinterpret_as_int(), },
    { offset: 1.0, color: 0x0000ffffU.reinterpret_as_int(), },
  ]
  let coordinates = if kind != 1 {
    [0.0, 0.0, 60.0, 0.0]
  } else {
    [30.0, 50.0, 0.0, 30.0, 50.0, 30.0]
  }
  let paint = object.add_paint(@core.Gradient(if kind == 1 { 1 } else { 0 }, coordinates, stops))
  object.save()
  object.transform(1.0F, 0.0F, 0.0F, 1.0F, 20.0F, 0.0F)
  if kind == 3 {
    object.alpha(0.5F)
  }
  if kind == 6 || kind == 7 || kind == 8 {
    let font = object.add_font({ hash: None, family: "Helvetica", weight: 400, style: 0, })
    try! object.font(font, 32.0F)
    if kind == 8 {
      object.fill_text("MMMM", 0.0F, 60.0F, 80.0F)
    } else if kind == 6 {
      try! object.fill_paint(paint)
      object.fill_text("MMMM", 0.0F, 60.0F, 80.0F)
    } else {
      try! object.stroke_paint(paint)
      object.line(2.0F, 0, 0, 10.0F)
      object.stroke_text("MMMM", 0.0F, 60.0F, 80.0F)
    }
  } else if kind == 4 || kind == 5 {
    try! object.stroke_paint(paint)
    object.line(20.0F, 0, 0, 10.0F)
    if kind == 5 {
      object.stroke_rect(0.0F, 50.0F, 60.0F, 20.0F)
    } else {
      let path = object.add_path(@core.Inline({ verbs: b"\x00\x01", coordinates: [0.0, 50.0, 60.0, 50.0], }))
      try! object.stroke_path(path)
    }
  } else {
    try! object.fill_paint(paint)
  }
  if kind == 2 {
    let path = object.add_path(@core.Inline({ verbs: b"\x05", coordinates: [0.0, 0.0, 60.0, 100.0], }))
    try! object.fill_path(path, 1)
  } else if kind != 4 && kind != 5 && kind != 6 && kind != 7 && kind != 8 {
    object.fill_rect(0.0F, 0.0F, 60.0F, 100.0F)
  }
  object.restore()
  object.fill_color(0x00ff00ffU)
  object.fill_rect(0.0F, 0.0F, 10.0F, 10.0F)
  let hash = try! writer.add_part("obj", object.encode())
  writer.add_view(Json::object({
    "id": Json::string("page"), "kind": Json::string("fixed"),
    "pages": Json::array([Json::object({
      "w": Json::number(100.0), "h": Json::number(100.0),
      "layers": Json::array([Json::object({
        "role": Json::string("body"), "obj": Json::string(hash),
      })]),
    })]),
  }))
  try! @pdf.write_bytes(writer.write_single(), @pdf.PdfOptions::new())
}
