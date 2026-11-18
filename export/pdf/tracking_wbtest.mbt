///|
fn tracking_document(draw : (@core.ObjectBuilder) -> Unit) -> Bytes raise {
  let writer = @core.DocumentWriter::new()
  let object = @core.ObjectBuilder::new()
  let font = object.add_font({
    hash: None,
    family: "Helvetica",
    weight: 400,
    style: 0,
  })
  object.font(font, 10.0F)
  draw(object)
  let hash = writer.add_part("obj", object.encode())
  writer.add_view(
    Json::object({
      "id": Json::string("page"),
      "kind": Json::string("fixed"),
      "pages": Json::array([
        Json::object({
          "w": Json::number(200.0),
          "h": Json::number(200.0),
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
  writer.write_single()
}

///|
fn tracking_pdf(draw : (@core.ObjectBuilder) -> Unit) -> String raise {
  @utf8.decode(write_bytes(tracking_document(draw), PdfOptions::new()).bytes)
}

///|
test "PDF tracking writes positive and negative Tc for fill and stroke" {
  for spacing in [3.0F, -1.5F] {
    for stroke in [false, true] {
      let pdf = tracking_pdf(fn(object) {
        object.text_style(0, 0, 0, spacing)
        if stroke {
          object.stroke_text("AB", 20.0F, 40.0F, 30.0F)
        } else {
          object.fill_text("AB", 20.0F, 40.0F, 30.0F)
        }
      })
      assert_true(pdf.contains("q\nBT\n" + num(spacing.to_double()) + " Tc\n"))
      assert_true(pdf.contains(if stroke { "1 Tr\n" } else { "0 Tr\n" }))
      assert_true(pdf.contains(" Tj\nET\nQ\n"))
    }
  }
}

///|
test "PDF explicit zero tracking preserves previous byte output" {
  let plain = tracking_pdf(fn(object) {
    object.fill_text("AB", 20.0F, 40.0F, 30.0F)
  })
  let zero = tracking_pdf(fn(object) {
    object.text_style(0, 0, 0, 0.0F)
    object.fill_text("AB", 20.0F, 40.0F, 30.0F)
  })
  assert_eq(zero, plain)
  assert_false(zero.contains(" Tc"))
}

///|
test "PDF tracking follows BDF save restore and reset without leaking PDF text state" {
  let pdf = tracking_pdf(fn(object) {
    object.text_style(0, 0, 0, 3.0F)
    object.fill_text("A", 20.0F, 40.0F, 10.0F)
    object.save()
    object.text_style(0, 0, 0, -1.0F)
    object.fill_text("B", 40.0F, 40.0F, 10.0F)
    object.restore()
    object.fill_text("C", 60.0F, 40.0F, 10.0F)
    object.text_style(0, 0, 0, 0.0F)
    object.fill_text("D", 80.0F, 40.0F, 10.0F)
  })
  let values : Array[String] = []
  for line in pdf.split("\n") {
    if line.has_suffix(" Tc") {
      values.push(line.to_owned())
    }
  }
  assert_eq(values, ["3 Tc", "-1 Tc", "3 Tc"])
  assert_true(pdf.contains(" Tj\nET\nQ\n"))
  assert_true(pdf.contains("1 0 0 -1 80 40 Tm\n(D) Tj"))
}

///|
test "PDF graphics state snapshot includes tracking" {
  let original = PdfGState::new()
  original.spacing = 4.0
  let saved = { ..original, }
  original.spacing = -2.0
  assert_eq(saved.spacing, 4.0)
  assert_eq(PdfGState::new().spacing, 0.0)
}

///|
test "PDF tracking operands reject nonfinite and extreme spacing and expand decimals" {
  for invalid in [0.0 / 0.0, 1.0 / 0.0, -1.0 / 0.0, 1.0e22, -1.0e22] {
    assert_eq(tracking_operand(invalid), "0")
  }
  assert_eq(tracking_operand(1.0e-7), "0")
  assert_eq(tracking_operand(1.0e-6), "0.000001")
  assert_eq(tracking_operand(-1.0e-6), "-0.000001")
  assert_eq(tracking_operand(1.25e-6), "0.00000125")
  assert_eq(tracking_operand(1000000.0), "1000000")
}

///|
test "PDF invalid tracking retains affected and subsequent text" {
  for spacing in [0.0F / 0.0F, 1.0F / 0.0F, -1.0F / 0.0F, 1.0e22F] {
    let pdf = tracking_pdf(fn(object) {
      object.text_style(0, 0, 0, spacing)
      object.fill_text("AB", 20.0F, 40.0F, 20.0F)
      object.text_style(0, 0, 0, 0.0F)
      object.fill_text("CD", 20.0F, 80.0F, 20.0F)
    })
    assert_false(pdf.contains(" Tc"))
    assert_true(pdf.contains("(AB) Tj"))
    assert_true(pdf.contains("(CD) Tj"))
  }
}
