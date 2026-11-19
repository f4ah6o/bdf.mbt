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
test "XLSX print index resolves native chart text through its placement" {
  let bytes = fixture_workbook(
    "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",
  )
  for views in ["print", "both"] {
    let doc = @core.open_single(
      convert_plain_no_fonts(bytes, pages="1", views~).bdf,
    )
    let view = doc.manifest.views.filter(v => v.id == "print1")[0]
    let runs = @core.decode_text_index(doc.part(view.text_index.unwrap()))
    assert_true(runs.any(run => run.text == "Units"))
    assert_true(runs.any(run => run.text == "Series 1"))
    assert_false(runs.any(run => run.text == "Column chart: Units"))
    let rendered = view.pages.map(page => {
      page.layers.map(layer => {
        @render.extract_text(
          @core.decode_object_resources(doc.part(layer.object)),
          hash => {
            Some(@core.decode_object_resources(doc.part(hash))) catch {
              _ => None
            }
          },
        ).runs
      })
    })
    let search = @core.TextSearch::new(runs)
    for
      (query, expected) in [
        ("Before native", 1),
        ("After native", 1),
        ("Repeated cell", 2),
        ("Units", 2),
      ] {
      let hits = search.search(query)
      assert_eq(hits.length(), expected)
      for hit in hits {
        for segment in hit.segments {
          assert_eq(rendered[segment.a][segment.b][segment.ordinal].text, query)
        }
        let rects = @render.locate_text_hit(
          hit,
          (a, b, ordinal) => rendered[a][b].get(ordinal),
          (_, _, text) => text.length().to_double() * 5.0,
        )
        assert_true(rects is [rect] && rect.width > 0.0 && rect.height > 0.0)
      }
    }
    let unindexed = @core.open_single(
      convert_plain_no_fonts(bytes, pages="1", views~, no_text_index=true).bdf,
    )
    assert_true(unindexed.manifest.views.all(v => v.text_index is None))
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
