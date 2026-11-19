///|
// Policy fixtures use only registered indirect OCGs, pinned optional.go a5e4d7a6.
fn ocmd_pdf(policy : String, state : String, members~ : String = "[8 0 R 9 0 R]", extra~ : String = "", mode~ : String = "indirect", control~ : String = "", flags~ : Int = 0, first_group~ : String = "<< /Type /OCG /Name (A) >>") -> Bytes {
  let membership = "<< /Type /OCMD /OCGs " + members + " " + policy + " " + extra + " >>"
  let raw = if mode == "direct" { membership } else { "10 0 R" }
  let property = if mode == "wrapper" { "<< /OC " + raw + " >>" } else { raw }
  let properties = if state == "absent" { "" } else { " /OCProperties << /OCGs [8 0 R 9 0 R] " + state + " >>" }
  let content = if control == "hidden" {
    "1 2 3 4 re f 70 80 3 4 re f"
  } else if control == "shown" {
    "1 2 3 4 re f 10 20 3 4 re f 30 40 3 4 re f 50 60 3 4 re f 70 80 3 4 re f"
  } else {
    "1 2 3 4 re f /OC /M BDC 10 20 3 4 re f /OC /Visible BDC 30 40 3 4 re f EMC 50 60 3 4 re f EMC 70 80 3 4 re f"
  }
  let annots = if control == "hidden" { "[]" } else { "[5 0 R 6 0 R]" }
  let oc = if control == "shown" { "" } else { " /OC " + raw }
  pdf_test_pdf([
    @utf8.encode("<< /Type /Catalog /Pages 2 0 R" + properties + " >>"),
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    @utf8.encode("<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Annots " + annots + " /Resources << /Properties << /M " + property + " /Visible << >> >> >> >>"),
    pdf_test_stream("", @utf8.encode(content)),
    @utf8.encode("<< /Type /Annot /Subtype /Link /Rect [10 20 30 40] /A << /S /URI /URI (https://ocmd.example/) >> /F " + flags.to_string() + oc + " >>"),
    @utf8.encode("<< /Type /Annot /Subtype /Square /Rect [50 60 70 80] /AP << /N 7 0 R >> /F " + flags.to_string() + oc + " >>"),
    pdf_test_stream("/Type /XObject /Subtype /Form /BBox [0 0 10 10] /Resources << >>", b"0 0 10 10 re f"),
    @utf8.encode(first_group),
    b"<< /Type /OCG /Name (B) >>",
    @utf8.encode(membership),
    b"<< /Type /OCG /Name (Unregistered) >>",
    b"13 0 R",
    b"12 0 R",
  ])
}

///|
test "OCMD supported policy truth matrix reaches body and Link AP" {
  for (state, on, off) in [
    ("/D << /ON [8 0 R 9 0 R] >>", true, false),
    ("/D << /OFF [8 0 R 9 0 R] >>", false, true),
    ("/D << /OFF [9 0 R] >>", true, true),
  ] {
    for (policy, visible) in [("AnyOn", on), ("AllOn", !off), ("AnyOff", off), ("AllOff", !on), ("Unknown", on)] {
      for mode in ["indirect", "direct", "wrapper"] {
        let p = "/P /" + policy
        assert_eq(annotation_visibility_body(ocmd_pdf(p,state,mode~)), annotation_visibility_body(ocmd_pdf(p,state,control=if visible { "shown" } else { "hidden" })))
      }
    }
  }
}

///|
test "OCMD absent policy single member defaults and unsupported remain visible" {
  for state in ["", "/D << >>", "/D << /BaseState /ON >>", "/D << /BaseState /OFF /ON [8 0 R] >>"] {
    assert_eq(annotation_visibility_body(ocmd_pdf("",state,members="8 0 R")), annotation_visibility_body(ocmd_pdf("",state,control="shown")))
  }
  for state in ["/D << /BaseState /OFF >>", "/D << /OFF [8 0 R] >>"] {
    assert_eq(annotation_visibility_body(ocmd_pdf("",state,members="8 0 R")), annotation_visibility_body(ocmd_pdf("",state,control="hidden")))
  }
  for members in ["[]", "null", "[8 0 R 99 0 R]", "[8 0 R 11 0 R]", "[8 0 R << /Type /OCG >>]", "[8 0 R 10 0 R]", "[8 0 R 12 0 R]", "[8 0 R null]", "[8 0 R 2]", "[8 0 R [9 0 R]]"] {
    let state = "/D << /BaseState /OFF >>"
    assert_eq(annotation_visibility_body(ocmd_pdf("/P /AllOn",state,members~)), annotation_visibility_body(ocmd_pdf("",state,control="shown")))
  }
  for extra in ["/VE [/And 8 0 R]", "/VE 10 0 R"] {
    assert_eq(annotation_visibility_body(ocmd_pdf("/P /AllOn","/D << /BaseState /OFF >>",extra~)), annotation_visibility_body(ocmd_pdf("","",control="shown")))
  }
  assert_eq(annotation_visibility_body(ocmd_pdf("/P /AllOff","absent")), annotation_visibility_body(ocmd_pdf("","absent",control="shown")))
}

///|
test "OCMD rejects malformed registered members and never follows cycles" {
  for first_group in ["null", "9 0 R", "8 0 R", "<< /Type /OCMD /OCGs 8 0 R >>", "<< >>", "[8 0 R]"] {
    assert_eq(annotation_visibility_body(ocmd_pdf("/P /AllOn","/D << /BaseState /OFF >>",first_group~)), annotation_visibility_body(ocmd_pdf("","",control="shown")))
  }
  let file = pdf_open_file(ocmd_pdf("","/D << /BaseState /OFF >>"))
  let states = pdf_optional_content(file)
  assert_eq(pdf_oc_visible(file, states, PdfDict([(b"Type",PdfName(b"OCMD"))])), true)
  assert_eq(pdf_oc_visible(file, states, PdfDict([(b"Type",PdfName(b"Unknown")),(b"OCGs",PdfRef(8L,0L))])), true)
  // Original OCG map semantics are unchanged, including unknown references.
  assert_eq(pdf_oc_visible(file, states, PdfRef(8L,0L)), false)
  assert_eq(pdf_oc_visible(file, states, PdfRef(99L,0L)), true)
}

///|
test "OCMD visible links preserve geometry and annotation flags" {
  for flags in [0,1,4,2,32,34] {
    let actual = annotation_visibility_body(ocmd_pdf("/P /AnyOn","",flags~))
    assert_eq(actual, annotation_visibility_body(ocmd_pdf("","",flags~,control="shown")))
    let commands = @render.compile_object(@core.decode_object_resources(actual).object)
    let links = []
    for command in commands {
      if command is Link(x,y,w,h,url) { links.push((x,y,w,h,url)) }
    }
    if flags == 0 || flags == 1 || flags == 4 {
      assert_eq(links,[(10.0,20.0,20.0,20.0,"https://ocmd.example/")])
    } else {
      assert_eq(links,[])
    }
  }
}

///|
test "PDF parser treats null VE as absent; parsed nonnull VE is preserved" {
  // object_parse drops null dictionary entries before optional-content lookup.
  assert_eq(annotation_visibility_body(ocmd_pdf("/P /AllOn","/D << /BaseState /OFF >>",extra="/VE null")), annotation_visibility_body(ocmd_pdf("","",control="hidden")))
}

///|
// Expectations independently executed from unmodified a5e4d7a6 optional.go.
// The oracle uses minimal dereference stubs, not the full upstream renderer.
test "OCMD fixed upstream membership oracle sixty cases" {
  for (base, members, policy, expected) in [
    ("ON", "on", "AnyOn", true),
    ("ON", "on", "AllOn", true),
    ("ON", "on", "AnyOff", false),
    ("ON", "on", "AllOff", false),
    ("ON", "on", "", true),
    ("ON", "on", "Unknown", true),
    ("ON", "off", "AnyOn", false),
    ("ON", "off", "AllOn", false),
    ("ON", "off", "AnyOff", true),
    ("ON", "off", "AllOff", true),
    ("ON", "off", "", false),
    ("ON", "off", "Unknown", false),
    ("ON", "mixed", "AnyOn", true),
    ("ON", "mixed", "AllOn", false),
    ("ON", "mixed", "AnyOff", true),
    ("ON", "mixed", "AllOff", false),
    ("ON", "mixed", "", true),
    ("ON", "mixed", "Unknown", true),
    ("ON", "empty", "AnyOn", true),
    ("ON", "empty", "AllOn", true),
    ("ON", "empty", "AnyOff", true),
    ("ON", "empty", "AllOff", true),
    ("ON", "empty", "", true),
    ("ON", "empty", "Unknown", true),
    ("ON", "missing", "AnyOn", true),
    ("ON", "missing", "AllOn", true),
    ("ON", "missing", "AnyOff", true),
    ("ON", "missing", "AllOff", true),
    ("ON", "missing", "", true),
    ("ON", "missing", "Unknown", true),
    ("OFF", "on", "AnyOn", true),
    ("OFF", "on", "AllOn", true),
    ("OFF", "on", "AnyOff", false),
    ("OFF", "on", "AllOff", false),
    ("OFF", "on", "", true),
    ("OFF", "on", "Unknown", true),
    ("OFF", "off", "AnyOn", false),
    ("OFF", "off", "AllOn", false),
    ("OFF", "off", "AnyOff", true),
    ("OFF", "off", "AllOff", true),
    ("OFF", "off", "", false),
    ("OFF", "off", "Unknown", false),
    ("OFF", "mixed", "AnyOn", true),
    ("OFF", "mixed", "AllOn", false),
    ("OFF", "mixed", "AnyOff", true),
    ("OFF", "mixed", "AllOff", false),
    ("OFF", "mixed", "", true),
    ("OFF", "mixed", "Unknown", true),
    ("OFF", "empty", "AnyOn", true),
    ("OFF", "empty", "AllOn", true),
    ("OFF", "empty", "AnyOff", true),
    ("OFF", "empty", "AllOff", true),
    ("OFF", "empty", "", true),
    ("OFF", "empty", "Unknown", true),
    ("OFF", "missing", "AnyOn", true),
    ("OFF", "missing", "AllOn", true),
    ("OFF", "missing", "AnyOff", true),
    ("OFF", "missing", "AllOff", true),
    ("OFF", "missing", "", true),
    ("OFF", "missing", "Unknown", true),
  ] {
    let file = pdf_open_file(ocmd_pdf("", "/D << /BaseState /" + base + " /ON [8 0 R] /OFF [9 0 R] >>"))
    let entries : Array[(Bytes, PdfObject)] = [(b"Type",PdfName(b"OCMD"))]
    match members {
      "on" => entries.push((b"OCGs",PdfRef(8L,0L)))
      "off" => entries.push((b"OCGs",PdfRef(9L,0L)))
      "mixed" => entries.push((b"OCGs",PdfArray([PdfRef(8L,0L),PdfRef(9L,0L)])))
      "empty" => entries.push((b"OCGs",PdfArray([])))
      _ => ()
    }
    if policy != "" { entries.push((b"P",PdfName(@utf8.encode(policy)))) }
    assert_eq(pdf_oc_visible(file,pdf_optional_content(file),PdfDict(entries)),expected)
  }
}
