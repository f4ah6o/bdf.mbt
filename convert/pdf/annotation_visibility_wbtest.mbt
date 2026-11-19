///|
// Synthetic registered indirect OCG with a link and Square appearance.
// Matches upstream a5e4d7a6 convert.go annotations() / optional_test.go.
fn annotation_visibility_pdf(config : String, membership : Bool, include~ : Bool = true, flags~ : Int = 0, unbalanced~ : Bool = false, popup~ : Bool = false) -> Bytes {
  let oc = if membership { " /OC 8 0 R" } else { "" }
  let flag = " /F " + flags.to_string()
  let annots = if include { "[5 0 R 6 0 R 9 0 R]" } else { "[9 0 R]" }
  let properties = if config == "absent" { "" } else {
    " /OCProperties << /OCGs [8 0 R] " + config + " >>"
  }
  pdf_test_pdf([
    @utf8.encode("<< /Type /Catalog /Pages 2 0 R" + properties + " >>"),
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>",
    @utf8.encode("<< /Type /Page /Parent 2 0 R /Contents 4 0 R /Annots " + annots + " >>"),
    pdf_test_stream("",if unbalanced { b"0 1 0 rg 1 2 3 4 re f 2 0 0 2 30 40 cm" } else { b"0 1 0 rg 1 2 3 4 re f" }),
    @utf8.encode("<< /Type /Annot /Subtype /" + (if popup { "Popup" } else { "Link" }) + " /Rect [10 20 30 40] /A << /S /URI /URI (https://optional.example/) >>" + oc + flag + " >>"),
    @utf8.encode("<< /Type /Annot /Subtype /" + (if popup { "Popup" } else { "Square" }) + " /Rect [50 60 70 80] /AP << /N 7 0 R >>" + oc + flag + " >>"),
    pdf_test_stream("/Type /XObject /Subtype /Form /BBox [0 0 10 10] /Resources << >>",b"0 0 1 rg 0 0 10 10 re f"),
    b"<< /Type /OCG /Name (Optional annotations) >>",
    b"<< /Type /Annot /Subtype /Link /Rect [80 90 100 110] /A << /S /URI /URI (https://ordinary.example/) >> >>",
  ])
}

///|
fn annotation_visibility_body(pdf : Bytes) -> Bytes raise {
  let bdf = pdf_graphics_document(pdf,no_text_index=true)
  let doc = @core.open_single(bdf)
  doc.part(doc.manifest.views[0].pages[0].layers[0].object)
}

///|
test "OFF OCG hides annotation links and appearances without changing page body" {
  for unbalanced in [false,true] {
    for config in ["/D << /OFF [8 0 R] >>","/D << /BaseState /OFF >>"] {
      let hidden = annotation_visibility_body(annotation_visibility_pdf(config,true,unbalanced~))
      let omitted = annotation_visibility_body(annotation_visibility_pdf(config,false,include=false,unbalanced~))
      assert_eq(hidden,omitted)
      let resources = @core.decode_object_resources(hidden)
      let links = []
      let commands = @render.compile_object(resources.object)
      assert_eq(commands.filter(c => match c { FillRect(_,_,_,_) | FillPath(_,_) => true; _ => false }).length(),1)
      for command in commands {
        if command is Link(x,y,w,h,url) { links.push((x,y,w,h,url)) }
      }
      assert_eq(links,[(80.0,90.0,20.0,20.0,"https://ordinary.example/")])
    }
  }
}

///|
test "ON and default OCG annotations keep existing link and AP geometry bytes" {
  for unbalanced in [false,true] {
    for config in ["absent","","/D << >>","/D << /ON [8 0 R] >>","/D << /BaseState /OFF /ON [8 0 R] >>"] {
      let shown = annotation_visibility_body(annotation_visibility_pdf(config,true,unbalanced~))
      let ordinary = annotation_visibility_body(annotation_visibility_pdf(config,false,unbalanced~))
      assert_eq(shown,ordinary)
      let resources = @core.decode_object_resources(shown)
      let links = []
      let commands = @render.compile_object(resources.object)
      assert_eq(commands.filter(c => match c { FillRect(_,_,_,_) | FillPath(_,_) => true; _ => false }).length(),2)
      for command in commands {
        if command is Link(x,y,w,h,url) { links.push((x,y,w,h,url)) }
      }
      assert_eq(links,[(10.0,20.0,20.0,20.0,"https://optional.example/"),(80.0,90.0,20.0,20.0,"https://ordinary.example/")])
    }
  }
}

///|
test "ON OCG never overrides hidden and NoView annotation flags" {
  for flags in [2,32,34] {
    assert_eq(
      annotation_visibility_body(annotation_visibility_pdf("/D << /ON [8 0 R] >>",true,flags~)),
      annotation_visibility_body(annotation_visibility_pdf("/D << /ON [8 0 R] >>",false,include=false)),
    )
  }
}

///|
test "annotation flags Invisible and Print alone preserve existing output; Popup omits" {
  let control = annotation_visibility_body(annotation_visibility_pdf("/D << /ON [8 0 R] >>",true))
  for flags in [1,4] {
    assert_eq(annotation_visibility_body(annotation_visibility_pdf("/D << /ON [8 0 R] >>",true,flags~)),control)
  }
  assert_eq(
    annotation_visibility_body(annotation_visibility_pdf("/D << /ON [8 0 R] >>",true,popup=true)),
    annotation_visibility_body(annotation_visibility_pdf("/D << /ON [8 0 R] >>",true,include=false)),
  )
}
