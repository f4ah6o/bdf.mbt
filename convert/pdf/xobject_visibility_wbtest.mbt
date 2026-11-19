///|
fn xobject_visibility_pdf(
  kind : String,
  config : String,
  oc~ : String = " /OC 6 0 R",
  omit~ : Bool = false,
  context~ : String = "plain",
  broken~ : Bool = false,
  nested~ : Bool = false,
  outer_oc~ : String = "",
  inner_omit~ : Bool = false,
  membership? : String,
) -> Bytes {
  let properties = if config == "absent" {
    ""
  } else {
    let groups = if membership is Some(_) { "6 0 R 11 0 R" } else { "6 0 R" }
    " /OCProperties << /OCGs [" + groups + "] " + config + " >>"
  }
  let draw = if omit {
    ""
  } else if nested {
    "/Outer Do "
  } else {
    "/Target Do "
  }
  let content = match context {
    "text" => "BT /F1 12 Tf 10 100 Td (before) Tj " + draw + " (after) Tj ET"
    "marked" => "/OC /Layer BDC " + draw + " EMC 70 80 3 4 re f"
    "mask" => "q /GS gs " + draw + " 70 80 3 4 re f Q"
    "maskonly" => "q /GS gs " + draw + " Q"
    _ => "1 2 3 4 re f q 2 0 0 2 10 20 cm " + draw + draw + " Q 70 80 3 4 re f"
  }
  let subtype_entries = match kind {
    "Image" => " /Width 1 /Height 1 /ColorSpace /DeviceRGB /BitsPerComponent 8"
    "Form" =>
      " /BBox [0 0 50 50] /Matrix [1 0 0 1 3 4] /Resources << /Font << /F1 7 0 R >> >>"
    _ => ""
  }
  let filter = if broken { " /Filter /Bogus" } else { "" }
  let dict = "/Type /XObject /Subtype /" + kind + subtype_entries + filter
  let data = match kind {
    "Image" => b"\xff\x00\x00"
    "Form" =>
      b"0 0 10 10 re f BT /F1 12 Tf /Span << /ActualText (secret) >> BDC (hidden) Tj EMC ET"
    _ => b"x"
  }
  let objects = [
    @utf8.encode("<< /Type /Catalog /Pages 2 0 R" + properties + " >>"),
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    b"<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Resources << /XObject << /Target 5 0 R /Outer 8 0 R >> /Font << /F1 7 0 R >> /Properties << /Layer 6 0 R >> /ExtGState << /GS 9 0 R >> >> >>",
    pdf_test_stream("", @utf8.encode(content)),
    pdf_test_stream(dict + oc, data),
    b"<< /Type /OCG /Name (Layer) >>",
    b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    pdf_test_stream(
      "/Type /XObject /Subtype /Form /BBox [0 0 80 80] /Resources << /XObject << /Target 5 0 R >> >>" +
      outer_oc,
      @utf8.encode(if inner_omit { "" } else { "/Target Do" }),
    ),
    b"<< /Type /ExtGState /SMask << /S /Alpha /G 10 0 R >> >>",
    pdf_test_stream(
      "/Type /XObject /Subtype /Form /BBox [0 0 200 200] /Resources << >>", b"1 g 0 0 200 200 re f",
    ),
  ]
  if membership is Some(policy) {
    objects.push(b"<< /Type /OCG /Name (Other Layer) >>")
    objects.push(
      @utf8.encode("<< /Type /OCMD /OCGs [6 0 R 11 0 R] /P " + policy + " >>"),
    )
  }
  pdf_test_pdf(objects)
}

///|
fn xobject_visibility_hidden_check(kind : String) -> Unit raise {
  for config in ["/D << /OFF [6 0 R] >>", "/D << /BaseState /OFF >>"] {
    let hidden = pdf_graphics_document_result(
      xobject_visibility_pdf(kind, config),
    )
    let absent = pdf_graphics_document_result(
      xobject_visibility_pdf(kind, config, omit=true),
    )
    assert_eq(hidden, absent)
    assert_eq(
      pdf_graphics_document_result(
        xobject_visibility_pdf(kind, config, broken=true),
      ),
      absent,
    )
  }
}

///|
test "hidden Image omits rendering resources and decode warnings" {
  xobject_visibility_hidden_check("Image")
}

///|
test "hidden Form omits rendering text marks and decode warnings" {
  xobject_visibility_hidden_check("Form")
}

///|
test "visible absent and unknown OC XObjects preserve ordinary output bytes" {
  for kind in ["Image", "Form"] {
    for
      config in [
        "absent", "", "/D << >>", "/D << /ON [6 0 R] >>", "/D << /BaseState /OFF /ON [6 0 R] >>",
      ] {
      assert_eq(
        pdf_graphics_document_result(xobject_visibility_pdf(kind, config)),
        pdf_graphics_document_result(
          xobject_visibility_pdf(kind, config, oc=""),
        ),
      )
    }
    for
      oc in [
        " /OC 99 0 R", " /OC << /Type /Unknown >>", " /OC << /Type /OCMD /OCGs [6 0 R] /VE [/And 6 0 R] >>",
      ] {
      assert_eq(
        pdf_graphics_document_result(
          xobject_visibility_pdf(kind, "/D << /BaseState /OFF >>", oc~),
        ),
        pdf_graphics_document_result(
          xobject_visibility_pdf(kind, "/D << /BaseState /OFF >>", oc=""),
        ),
      )
    }
  }
}

///|
test "XObject visibility preserves nested forms and marked content restoration" {
  let config = "/D << /OFF [6 0 R] >>"
  for kind in ["Image", "Form"] {
    assert_eq(
      pdf_graphics_document_result(
        xobject_visibility_pdf(kind, config, nested=true),
      ),
      pdf_graphics_document_result(
        xobject_visibility_pdf(kind, config, nested=true, inner_omit=true),
      ),
    )
    assert_eq(
      pdf_graphics_document_result(
        xobject_visibility_pdf(
          kind,
          config,
          nested=true,
          oc="",
          outer_oc=" /OC 6 0 R",
        ),
      ),
      pdf_graphics_document_result(
        xobject_visibility_pdf(kind, config, omit=true),
      ),
    )
    assert_eq(
      pdf_graphics_document_result(
        xobject_visibility_pdf(kind, config, context="marked", oc=""),
      ),
      pdf_graphics_document_result(
        xobject_visibility_pdf(kind, config, context="marked", omit=true),
      ),
    )
  }
}

///|
test "XObject hidden Do boundary probe for text and soft masks" {
  for kind in ["Image", "Form"] {
    for context in ["text", "mask", "maskonly"] {
      let actual = pdf_graphics_document(
        xobject_visibility_pdf(kind, "/D << /OFF [6 0 R] >>", context~),
      )
      let control = pdf_graphics_document(
        xobject_visibility_pdf(
          kind,
          "/D << /OFF [6 0 R] >>",
          context~,
          omit=true,
        ),
      )
      // Existing execute() flushes text and opens a mask before dispatching Do.
      // Do not require byte identity where those pre-dispatch effects remain.
      assert_eq(actual == control, context == "mask")
      let commands = pdf_test_body_commands(actual)
      let text = StringBuilder()
      for command in commands {
        if command is FillText(value, _, _, _) {
          text.write_string(value)
        }
      }
      assert_eq(
        text.to_string(),
        if context == "text" {
          "beforeafter"
        } else {
          ""
        },
      )
      if context == "text" {
        let actual_text = xobject_text_bounds(actual)
        let control_text = xobject_text_bounds(control)
        assert_eq(actual_text.0, control_text.0)
        assert_eq(actual_text.1, control_text.1)
        assert_true((actual_text.2 - control_text.2).abs() < 0.0001)
        assert_true((actual_text.3 - control_text.3).abs() < 0.0001)
      }
      if context == "maskonly" {
        let mut masking = false
        let mut groups = 0
        let mut outside_paints = 0
        for command in commands {
          match command {
            MaskBegin(_, _, _) => masking = true
            MaskEnd => masking = false
            GroupBegin(_, _, _, _, _, _) => groups += 1
            FillRect(_, _, _, _)
            | FillPath(_, _)
            | FillText(_, _, _, _)
            | Image(_, _, _, _, _) => if !masking { outside_paints += 1 }
            _ => ()
          }
        }
        assert_eq(groups, 1)
        assert_eq(outside_paints, 0)
      }
    }
  }
}

///|
fn xobject_text_bounds(
  document : Bytes,
) -> (Double, Double, Double, Double) raise {
  let mut first_x = 0.0
  let mut first_y = 0.0
  let mut end_x = 0.0
  let mut total_width = 0.0
  let mut first = true
  for command in pdf_test_body_commands(document) {
    if command is FillText(_, x, y, width) {
      if first {
        first_x = x
        first_y = y
        first = false
      }
      end_x = x + width
      total_width += width
    }
  }
  (first_x, first_y, end_x, total_width)
}

///|
test "OCMD policies determine Image and Form XObject visibility" {
  let config = "/D << /OFF [6 0 R] /ON [11 0 R] >>"
  for kind in ["Image", "Form"] {
    let membership = "/AllOn"
    let control = pdf_graphics_document_result(
      xobject_visibility_pdf(kind, config, membership~, oc=""),
    )
    let omitted = pdf_graphics_document_result(
      xobject_visibility_pdf(kind, config, membership~, omit=true),
    )
    assert_false(control == omitted)
    for
      (policy, visible) in [
        ("/AnyOn", true),
        ("/AllOn", false),
        ("/AnyOff", true),
        ("/AllOff", false),
      ] {
      let membership = policy
      for
        oc in [
          " /OC 12 0 R",
          " /OC << /Type /OCMD /OCGs [6 0 R 11 0 R] /P " + membership + " >>",
        ] {
        let actual = pdf_graphics_document_result(
          xobject_visibility_pdf(kind, config, membership~, oc~),
        )
        assert_eq(actual, if visible { control } else { omitted })
        if !visible {
          assert_eq(
            pdf_graphics_document_result(
              xobject_visibility_pdf(
                kind,
                config,
                membership~,
                oc~,
                broken=true,
              ),
            ),
            omitted,
          )
        }
      }
    }
    assert_eq(
      pdf_graphics_document_result(
        xobject_visibility_pdf(
          kind,
          config,
          membership~,
          oc=" /OC << /Type /OCMD /OCGs [6 0 R 11 0 R] /P /AllOn /VE [/And 6 0 R 11 0 R] >>",
        ),
      ),
      control,
    )
  }
}

///|
test "unsupported XObject subtype remains an error even when hidden" {
  let config = "/D << /OFF [6 0 R] >>"
  for kind in ["Bogus", "PS"] {
    for oc in ["", " /OC 6 0 R"] {
      let result = Ok(
        pdf_graphics_document_result(xobject_visibility_pdf(kind, config, oc~)),
      ) catch {
        error => Err(error)
      }
      match result {
        Err(InvalidStream(message)) =>
          assert_eq(message, "unsupported PDF XObject")
        Err(_) => fail("unexpected XObject error")
        Ok((_, warnings)) =>
          fail("unsupported XObject was silently skipped: \{warnings}")
      }
    }
  }
}
