///|
/// Fixed positions in the oracle path are independent of PDF Tc emission.
#export_name("tracking_fixture_pdf")
pub fn tracking_fixture_pdf(
  kind : Int32,
  reference : Bool,
  font : Bytes,
) -> Bytes {
  let writer = @core.DocumentWriter::new(
    meta=if kind >= 8 && kind <= 10 {
      Json::object({ "source": Json::string("text") })
    } else {
      Json::empty_object()
    },
  )
  let object = @core.ObjectBuilder::new()
  let f = object.add_font({
    hash: None,
    family: if kind == 9 || kind >= 11 {
      "Helvetica"
    } else {
      "M PLUS 1p"
    },
    weight: 400,
    style: 0,
  })
  try! object.font(f, 10.0F)
  if kind == 4 {
    object.transform(1.5F, 0.0F, 0.0F, 1.0F, 5.0F, 0.0F)
  }
  fn run(y : Float, spacing : Float, stroke : Bool, alignment : Byte) -> Unit {
    let advance = 20.0F + 2.0F * spacing
    let x = if alignment == 0 { 20.0F } else { 100.0F }
    if reference {
      let at = if alignment == 1 {
        x - advance
      } else if alignment == 2 {
        x - advance / 2.0F
      } else {
        x
      }
      object.text_style(0, 0, 0, 0.0F)
      if stroke {
        object.stroke_text("漢", at, y, 10.0F)
        object.stroke_text("字", at + 10.0F + spacing, y, 10.0F)
      } else {
        object.fill_text("漢", at, y, 10.0F)
        object.fill_text("字", at + 10.0F + spacing, y, 10.0F)
      }
    } else {
      object.text_style(alignment, 0, 0, spacing)
      if stroke {
        object.stroke_text("漢字", x, y, advance)
      } else {
        object.fill_text("漢字", x, y, advance)
      }
    }
  }
  let spacing = if kind == 1 { -2.0F } else if kind == 2 { 0.0F } else { 30.0F }
  if kind >= 11 {
    let spacing : Float = match kind {
      11 => 0.0F / 0.0F
      12 => 1.0F / 0.0F
      13 => -1.0F / 0.0F
      14 => 1.0e22F
      15 => -1.0e22F
      16 => 1.1e-6F
      _ => 1.0e-22F
    }
    object.text_style(0, 0, 0, if reference { 0.0F } else { spacing })
    object.fill_text("AB", 20.0F, 40.0F, 20.0F)
    object.text_style(0, 0, 0, 0.0F)
    object.fill_text("CD", 20.0F, 80.0F, 20.0F)
  } else if kind >= 8 {
    object.text_style(0, 0, 0, if reference { 0.0F } else { 3.0F })
    object.fill_text(
      if kind == 9 {
        "AB"
      } else {
        "漢字"
      },
      20.0F,
      40.0F,
      if kind == 10 {
        0.0F
      } else {
        40.0F
      },
    )
    object.text_style(0, 0, 0, 0.0F)
    object.fill_text(
      if kind == 9 {
        "CD"
      } else {
        "漢字"
      },
      20.0F,
      80.0F,
      if kind == 10 {
        0.0F
      } else {
        40.0F
      },
    )
  } else if kind == 3 {
    run(30.0F, 3.0F, false, 0)
    object.save()
    run(60.0F, -2.0F, false, 0)
    object.restore()
    if reference {
      run(90.0F, 3.0F, false, 0)
    } else {
      object.fill_text("漢字", 20.0F, 90.0F, 26.0F)
    }
    run(120.0F, 0.0F, false, 0)
  } else {
    run(
      40.0F,
      spacing,
      kind == 5,
      if kind == 6 {
        1
      } else if kind == 7 {
        2
      } else {
        0
      },
    )
    run(80.0F, 0.0F, false, 0)
  }
  let hash = try! writer.add_part("obj", object.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("page"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(200.0),
          "h": Json::number(160.0),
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
  (try! @pdf.write_bytes(writer.write_single(), {
    ..@pdf.PdfOptions::new(),
    fallback_font: if kind == 9 || kind >= 11 {
      None
    } else {
      Some(font)
    },
  })).bytes
}

///|
#export_name("tracking_export_pdf")
pub fn tracking_export_pdf(bdf : Bytes, font : Bytes) -> Bytes {
  (try! @pdf.write_bytes(bdf, {
    ..@pdf.PdfOptions::new(),
    fallback_font: Some(font),
  })).bytes
}
