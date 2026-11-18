///|
// Synthetic workbook, generated from inline OOXML; no private data.
let print_integration_fixture = "UEsDBBQAAAAIAAAAIVyGnEGQlQAAANwAAAAPAAAAeGwvd29ya2Jvb2sueG1sVY8xDoMwDEWvEuUANTB0QMDUob0AewDTRJAY2a7a4zetQGonf/v9ry83T+JlIFrMK65Jam6tV91qABk9Ricn2jBlNhNHp3nlO9A8hxEvND4iJoWqKM7AuDoNlMSHTWzXiEdU2adJLmJr+yBhWNGa7/E2tba0huuQBZcW/s3XME2YfrxV1uo0I7+jPVp9onAUwvFR9wZQSwMEFAAAAAgAAAAhXDSPCJNPAAAAsQAAABoAAAB4bC9fcmVscy93b3JrYm9vay54bWwucmVsc7MJSs1JLMnMzyvOyCwotrNB5ip4ptgqFRkqKYRUFqTaKlXol+cXZRdnpKaWAIUSi9JTS2yV4ELF+mDKUK8iN0dJH5tBRiQZZAQzSB/VhQBQSwMEFAAAAAgAAAAhXOqx61DWAAAAaQEAABgAAAB4bC93b3Jrc2hlZXRzL3NoZWV0MS54bWxdUMFqwzAM/RXhw64mhx7GHENZCTuUrpD+gJeoqVlqG1lZYV9f2etot4OfxNPTe8LmEukznxDZmlo2jp01FC9ArWqUNUNp1o0CbpUPsw/YMwnvszVsB5xn+HLzgkaLhS6sHuSJg+CDZXIT9shLguQSUu+/sVXPCo6eMu9luFvOHyhZKwVLxu4/3SgtJuQDvyf2MWQ4oRt9mHKZwUR+3Mpx+aYsQ6QuRkayJo7jWyXskzunl23FruJrxbXRd02R3zYfJHvQUJvdT9lUPNTF3xz9N1bff/cKUEsDBBQAAAAIAAAAIVxO/JP9WwAAAHcAAAAYAAAAeGwvd29ya3NoZWV0cy9zaGVldDIueG1ssynPL8ouzkhNLbGzAVMuiSWJdjZF+eUKRbZKhkp2NskghqOhkkKJrVJmXk5mXmpwSRFQPLPYzqbELiMzJSU1T6EsMac01UYfaIg+SFw/GYiBZgBJJEP1EXYBAFBLAQIUAxQAAAAIAAAAIVyGnEGQlQAAANwAAAAPAAAAAAAAAAAAAACAAQAAAAB4bC93b3JrYm9vay54bWxQSwECFAMUAAAACAAAACFcNI8Ik08AAACxAAAAGgAAAAAAAAAAAAAAgAHCAAAAeGwvX3JlbHMvd29ya2Jvb2sueG1sLnJlbHNQSwECFAMUAAAACAAAACFc6rHrUNYAAABpAQAAGAAAAAAAAAAAAAAAgAFJAQAAeGwvd29ya3NoZWV0cy9zaGVldDEueG1sUEsBAhQDFAAAAAgAAAAhXE78k/1bAAAAdwAAABgAAAAAAAAAAAAAAIABVQIAAHhsL3dvcmtzaGVldHMvc2hlZXQyLnhtbFBLBQYAAAAABAAEABEBAADmAgAAAAA="

///|
test "XLSX actual print both selection and header footer contracts" {
  let data = fixture_workbook(print_integration_fixture)
  let sheet = convert_plain_no_fonts(data)
  assert_eq(sheet.bdf, convert_plain_no_fonts(data, views="sheet").bdf)
  let printed = convert_plain_no_fonts(
    data,
    views="print",
    file_name="sample.xlsx",
  )
  let doc = @core.open_single(printed.bdf)
  assert_eq(doc.manifest.views.map(v => v.id), ["print1"])
  let view = doc.manifest.views[0]
  assert_eq(view.kind, "flow")
  assert_eq(view.continuous_gap, Some(24.0))
  assert_eq(view.pages[0].layers.map(l => l.role), ["header", "footer", "body"])
  let index = @core.decode_text_index(doc.part(view.text_index.unwrap()))
  let all = index.map(r => r.text).join("|")
  assert_true(all.contains("sample.xlsx"))
  assert_true(all.contains("Visible"))
  assert_true(all.contains("5 / 5"))
  assert_true(all.contains("cell value"))
  assert_eq(
    printed.bdf,
    convert_plain_no_fonts(data, views="print", file_name="sample.xlsx").bdf,
  )
  let both = @core.open_single(
    convert_plain_no_fonts(data, views="both", pages="2,1").bdf,
  )
  assert_eq(both.manifest.views.map(v => v.id), [
    "sheet2", "print2", "sheet1", "print1",
  ])
  assert_eq(both.manifest.views[1].title, "Hidden (print)")
  let no_index = @core.open_single(
    convert_plain_no_fonts(data, views="print", no_text_index=true).bdf,
  )
  assert_eq(no_index.manifest.views[0].text_index, None)
  assert_true(
    try {
      ignore(convert_plain_no_fonts(data, views="bad"))
      false
    } catch {
      _ => true
    },
  )
  // Every child reference used by each printed layer resolves after reopening.
  for part in doc.manifest.parts {
    if part.kind == "obj" {
      let obj = @core.decode_object(doc.part(part.hash))
      for child in obj.objects {
        ignore(@core.decode_object(doc.part(child)))
      }
      for image in obj.images {
        assert_true(doc.part(image).length() > 0)
      }
    }
  }
}

///|
test "XLSX printed header explicit font resets both Latin and East Asian family" {
  let base = { ..print_hf_test_style(), east_asian: "Yu Gothic", }
  let (parts, _) = xlsx_print_hf_sections(
    "&\"Arial,Bold\"A本&\"-,Regular\"B語", base, 1, 1, 1, "", "", "", "",
  )
  assert_eq(parts[1][0][0].style.east_asian, "Arial")
  assert_eq(parts[1][0][1].style.east_asian, "Yu Gothic")
}

///|
// Generated OOXML plus a synthetic 1x1 red PNG.
let print_image_fixture = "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"

///|
test "XLSX print picture children remain resolvable after reopening" {
  for views in ["print","both"] {
    let doc=@core.open_single(convert_plain_no_fonts(fixture_workbook(print_image_fixture),views~).bdf)
    let printed=doc.manifest.views.filter(v=>v.id=="print1")[0]
    let mut images=0
    let pending : Array[String] = []
    for page in printed.pages {for layer in page.layers {pending.push(layer.object)}}
    while pending.pop() is Some(hash) {
      let obj=@core.decode_object(doc.part(hash))
      for image in obj.images {assert_true(doc.part(image).length()>0);images+=1}
      pending.append(obj.objects)
    }
    assert_true(images>0)
  }
}

///|
test "XLSX invalid paper is rejected even for the default sheet view" {
  let data=fixture_workbook(print_integration_fixture)
  for views in ["","sheet","print","both"] {
    let message=try {ignore(convert_plain_no_fonts(data,views~,paper="bogus"));""} catch {InvalidXlsxInput(message)=>message; error=>raise error}
    assert_eq(message,"xlsx: paper \"bogus\": want one of a3, a4, a5, a6, b4, b5, b6, legal, letter, postcard, tabloid")
  }
  for paper in ["A4","a4","Letter"] {ignore(convert_plain_no_fonts(data,paper~))}
}

///|
test "XLSX header trailing spaces match pinned linebreak IsSpace and preserve tabs" {
  let style=print_hf_test_style()
  let (plain,width,_,_)=xlsx_print_line([{text:"A",style}],style,None)
  for space in [" ","\u{3000}","\u{2009}","\u{2002}","\u{2003}"] {
    let (runs,actual,_,_)=xlsx_print_line([{text:"A"+space,style}],style,None)
    assert_eq(runs,plain)
    assert_eq(actual,width)
  }
  let (tabs,_,_,_)=xlsx_print_line([{text:"A\t",style}],style,None)
  assert_eq(tabs[0].text,"A\t")
  let (runs,actual,_,_)=xlsx_print_line([{text:"A",style},{text:"\u{2009}\u{2002}\u{2003}",style}],style,None)
  assert_eq(runs,plain)
  assert_eq(actual,width)
}
