///|
fn tagged_heading_pdf(
  stream : String,
  root_extra~ : String = "",
  catalog_extra~ : String = "",
  nums~ : String = "0 [6 0 R]",
  leaf~ : String = "<</Type /StructElem /S /NonStruct /P 7 0 R /Pg 3 0 R /K 0>>",
  heading~ : String = "<</Type /StructElem /S /H2 /P 5 0 R /K 6 0 R>>",
  tagged~ : Bool = true,
  second_leaf~ : String = "null",
  extra_streams~ : Array[String] = [],
) -> Bytes {
  let contents = if extra_streams.is_empty() {
    "4 0 R"
  } else {
    let refs = extra_streams.mapi((i, _) => "\{11 + i} 0 R")
    "[4 0 R " + refs.join(" ") + "]"
  }
  let objects = [
    if tagged {
      @utf8.encode(
        "<</Type /Catalog /Pages 2 0 R /StructTreeRoot 5 0 R " +
        catalog_extra +
        ">>",
      )
    } else {
      @utf8.encode("<</Type /Catalog /Pages 2 0 R " + catalog_extra + ">>")
    },
    b"<</Type /Pages /Count 1 /Kids [3 0 R] /MediaBox [0 0 200 200]>>",
    @utf8.encode(
      "<</Type /Page /Parent 2 0 R /Contents " +
      contents +
      " /StructParents 0 /Resources <</Properties <</Hidden 8 0 R>> /XObject <</Nested 9 0 R>>>>>>",
    ),
    pdf_test_stream("", @utf8.encode(stream)),
    @utf8.encode(
      "<</Type /StructTreeRoot /K [7 0 R] /ParentTree <</Nums [" +
      nums +
      "]>> " +
      root_extra +
      ">>",
    ),
    @utf8.encode(leaf),
    @utf8.encode(heading),
    b"<</Type /OCG /Name (Hidden)>>",
    pdf_test_stream(
      "/Subtype /Form /BBox [0 0 200 200]", b"/NonStruct <</MCID 0>> BDC BT /F1 12 Tf (Nested) Tj ET EMC",
    ),
    @utf8.encode(second_leaf),
  ]
  for data in extra_streams {
    objects.push(pdf_test_stream("", @utf8.encode(data)))
  }
  pdf_test_pdf(objects)
}

///|
fn tagged_heading_marks(
  bytes : Bytes,
  page~ : Int = 0,
) -> Array[(Int32, String)] raise {
  let doc = @core.open_single(convert(bytes).bdf)
  let layer = doc.manifest.views[0].pages[page].layers[0].object
  let obj = @core.decode_object_resources(doc.part(layer)).object
  let result = []
  for op in @render.compile_object(obj) {
    if op is Mark(kind, text) {
      result.push((kind, text))
    }
  }
  result
}

///|
test "PDF tagged heading emits once across nested ActualText and closes before body" {
  let stream = "/NonStruct <</MCID 0>> BDC BT /F1 12 Tf 20 184 Td (Pre) Tj /Span <</ActualText (fi)>> BDC (x) Tj EMC (x) Tj ET EMC BT /F1 12 Tf 20 166 Td (Body) Tj ET"
  let tags = tagged_heading_pdf(stream)
  let marks = tagged_heading_marks(tags)
  assert_eq(marks, [(6, "2"), (4, "fix"), (0, "")])
  let doc = @core.open_single(convert(tags).bdf)
  let layer = doc.manifest.views[0].pages[0].layers[0].object
  let content = @render.extract_text(
    @core.decode_object_resources(doc.part(layer)),
    _ => None,
  )
  assert_eq(content.nodes.map(n => n.kind), ["heading", "paragraph"])
  assert_eq(content.runs.map(r => r.text).join(""), "PrefixBody")
}

///|
test "PDF rejects duplicated MCID before any heading is emitted" {
  let stream = "/NonStruct <</MCID 0>> BDC BT /F1 12 Tf (Valid) Tj ET EMC /NonStruct <</MCID 0>> BDC BT /F1 12 Tf (Duplicate) Tj ET EMC"
  let control = convert(tagged_heading_pdf(stream, tagged=false)).bdf
  assert_eq(convert(tagged_heading_pdf(stream)).bdf, control)
}

///|
test "PDF tagged heading falls back on ambiguous structure and role remaps" {
  let stream = "/NonStruct <</MCID 0>> BDC BT /F1 12 Tf (Text) Tj ET EMC"
  let control = convert(tagged_heading_pdf(stream, tagged=false)).bdf
  for
    input in [
      tagged_heading_pdf(stream, root_extra="/RoleMap <</H2 /P>>"),
      tagged_heading_pdf(stream, root_extra="/RoleMap <</H2 /H2>>"),
      tagged_heading_pdf(stream, nums="0 [6 0 R] 0 [6 0 R]"),
      tagged_heading_pdf(stream, nums="0 [6 1 R]"),
      tagged_heading_pdf(
        stream,
        leaf="<</Type /StructElem /S /NonStruct /P 7 0 R /Pg 3 1 R /K 0>>",
      ),
      tagged_heading_pdf(
        stream,
        leaf="<</Type /StructElem /S /NonStruct /P 7 0 R /Pg 3 0 R /K 1>>",
      ),
      tagged_heading_pdf(
        stream,
        leaf="<</Type /StructElem /S /NonStruct /P 99 0 R /Pg 3 0 R /K 0>>",
      ),
      tagged_heading_pdf(
        stream,
        heading="<</Type /StructElem /S /H2 /P 7 0 R /K [6 0 R 7 0 R]>>",
      ),
    ] {
    assert_eq(convert(input).bdf, control)
  }
}

///|
test "PDF empty and artifact sequences do not create headings" {
  for
    stream in [
      "/NonStruct <</MCID 0>> BDC EMC BT /F1 12 Tf (Body) Tj ET", "/Artifact BMC /NonStruct <</MCID 0>> BDC BT /F1 12 Tf (Artifact) Tj ET EMC EMC",
    ] {
    assert_eq(
      convert(tagged_heading_pdf(stream)).bdf,
      convert(tagged_heading_pdf(stream, tagged=false)).bdf,
    )
  }
}

///|
test "PDF headings do not expose hidden or form text as page headings" {
  let oc = "/OCProperties <</OCGs [8 0 R] /D <</OFF [8 0 R]>>>>"
  // Named properties and form streams are outside this preflight.
  for
    stream in [
      "/OC /Hidden BDC /NonStruct <</MCID 0>> BDC BT /F1 12 Tf (Hidden) Tj ET EMC EMC",
      "/Nested Do", "/NonStruct <</MCID 0>> BDC /Nested Do EMC",
    ] {
    assert_eq(
      convert(tagged_heading_pdf(stream, catalog_extra=oc)).bdf,
      convert(tagged_heading_pdf(stream, catalog_extra=oc, tagged=false)).bdf,
    )
  }
}

///|
test "PDF direct standard heading levels are preserved" {
  let stream = "/NonStruct <</MCID 0>> BDC BT /F1 12 Tf (Text) Tj ET EMC"
  for level in ["1", "2", "3", "4", "5", "6"] {
    let heading = "<</Type /StructElem /S /H" + level + " /P 5 0 R /K 6 0 R>>"
    assert_eq(tagged_heading_marks(tagged_heading_pdf(stream, heading~)), [
      (6, level),
    ])
  }
}

///|
test "PDF tagged headings preserve the existing search index across a heading boundary" {
  let stream = "/NonStruct <</MCID 0>> BDC BT /F1 12 Tf 20 180 Td (Heading) Tj ET EMC BT /F1 12 Tf 20 155 Td (Body) Tj ET"
  let input = tagged_heading_pdf(stream)
  let control = tagged_heading_pdf(stream, tagged=false)
  let tagged_doc = @core.open_single(convert(input).bdf)
  let plain_doc = @core.open_single(convert(control).bdf)
  assert_eq(
    tagged_doc.manifest.views[0].text_index,
    plain_doc.manifest.views[0].text_index,
  )
  assert_eq(
    convert(input, no_text_index=true).bdf,
    convert(control, no_text_index=true).bdf,
  )
}

///|
test "PDF rejects non-contiguous output of the same heading across MCIDs" {
  let first = "/NonStruct <</MCID 0>> BDC BT /F1 12 Tf 20 185 Td (First) Tj ET EMC\n"
  let second = "/NonStruct <</MCID 1>> BDC BT /F1 12 Tf 20 170 Td (Second) Tj ET EMC\n"
  let body = "BT /F1 12 Tf 20 150 Td (Body) Tj ET\n"
  let empty = "BT /F1 12 Tf ET\n"
  let heading = "<</Type /StructElem /S /H2 /P 5 0 R /K [6 0 R 10 0 R]>>"
  let second_leaf = "<</Type /StructElem /S /NonStruct /P 7 0 R /Pg 3 0 R /K 1>>"
  let nums = "0 [6 0 R 10 0 R]"
  for gap in ["", empty, body] {
    for split in [true, false] {
      let (stream, extra_streams) = if split {
        (first, [gap + second])
      } else {
        (first + gap + second, [])
      }
      let tagged = tagged_heading_pdf(
        stream,
        heading~,
        second_leaf~,
        nums~,
        extra_streams~,
      )
      if gap == body {
        let plain = tagged_heading_pdf(stream, extra_streams~, tagged=false)
        assert_eq(convert(tagged).bdf, convert(plain).bdf)
      } else {
        assert_eq(tagged_heading_marks(tagged), [(6, "2")])
      }
    }
  }
}


///|
fn pdf_heading_across_pages(
  shared~ : Bool,
  tagged~ : Bool = true,
  mcr~ : Bool = false,
) -> Bytes {
  let structure = if tagged { "/StructTreeRoot 7 0 R" } else { "" }
  let root_kids = if shared { "8 0 R" } else { "[8 0 R 11 0 R]" }
  let heading_kids = if shared { "[9 0 R 10 0 R]" } else { "9 0 R" }
  let second_parent = if shared { "8 0 R" } else { "11 0 R" }
  let second_kid = if mcr { "<</Type /MCR /Pg 5 0 R /MCID 0>>" } else { "0" }
  pdf_test_pdf([
    @utf8.encode("<</Type /Catalog /Pages 2 0 R \{structure}>>"),
    b"<</Type /Pages /Count 2 /Kids [3 0 R 5 0 R] /MediaBox [0 0 200 200]>>",
    b"<</Type /Page /Parent 2 0 R /StructParents 0 /Contents 4 0 R>>",
    pdf_test_stream(
      "", b"/Span <</MCID 0>> BDC BT /F1 12 Tf 20 180 Td (First) Tj ET EMC BT /F1 12 Tf 20 155 Td (Body) Tj ET",
    ),
    b"<</Type /Page /Parent 2 0 R /StructParents 1 /Contents 6 0 R>>",
    pdf_test_stream(
      "", b"/Span <</MCID 0>> BDC BT /F1 12 Tf 20 180 Td (Second) Tj ET EMC",
    ),
    @utf8.encode(
      "<</Type /StructTreeRoot /K \{root_kids} /ParentTree <</Nums [0 [9 0 R] 1 [10 0 R]]>>>>",
    ),
    @utf8.encode("<</Type /StructElem /S /H2 /P 7 0 R /K \{heading_kids}>>"),
    b"<</Type /StructElem /S /Span /P 8 0 R /Pg 3 0 R /K 0>>",
    @utf8.encode(
      "<</Type /StructElem /S /Span /P \{second_parent} /Pg 5 0 R /K \{second_kid}>>",
    ),
    b"<</Type /StructElem /S /H2 /P 7 0 R /K 10 0 R>>",
  ])
}

///|
test "PDF heading ownership excludes the same heading ID on different pages" {
  let shared = pdf_heading_across_pages(shared=true)
  let plain = pdf_heading_across_pages(shared=true, tagged=false)
  let separate = pdf_heading_across_pages(shared=false)
  for kind in ["fixed", "flow"] {
    assert_eq(convert(shared, kind~).bdf, convert(plain, kind~).bdf)
  }
  assert_eq(tagged_heading_marks(separate), [(6, "2"), (0, "")])
  assert_eq(tagged_heading_marks(separate, page=1), [(6, "2")])
}


///|
test "PDF incomplete heading branches fall back as one element" {
  let first = "/Span <</MCID 0>> BDC BT /F1 12 Tf 20 180 Td (First) Tj ET EMC "
  let second_leaf = "<</Type /StructElem /S /Span /P 7 0 R /Pg 3 0 R /K 1>>"
  let kids = ["[6 0 R 10 0 R]", "[6 0 R 99 0 R]", "[6 0 R 7 0 R]", "[6 0 R 6 0 R]"]
  for child_list in kids {
    let heading = "<</Type /StructElem /S /H2 /P 5 0 R /K " + child_list + ">>"
    let input = tagged_heading_pdf(first, heading~, second_leaf~)
    let control = tagged_heading_pdf(first, tagged=false)
    assert_eq(convert(input).bdf, convert(control).bdf)
  }
  let heading = "<</Type /StructElem /S /H2 /P 5 0 R /K [6 0 R 10 0 R]>>"
  let nums = "0 [6 0 R 10 0 R]"
  let mixed = "BT /F1 12 Tf 20 155 Td /Span <</MCID 1>> BDC (Second) Tj EMC (Body) Tj ET"
  let form = "/Span <</MCID 1>> BDC /Nested Do EMC"
  for content in [first, first + mixed, first + form] {
    let input = tagged_heading_pdf(content, heading~, second_leaf~, nums~)
    let control = tagged_heading_pdf(content, tagged=false)
    assert_eq(convert(input).bdf, convert(control).bdf)
  }
  let shared = pdf_heading_across_pages(shared=true, mcr=true)
  let control = pdf_heading_across_pages(shared=true, tagged=false, mcr=true)
  let independent = pdf_heading_across_pages(shared=false, mcr=true)
  for kind in ["fixed", "flow"] {
    assert_eq(convert(shared, kind~).bdf, convert(control, kind~).bdf)
  }
  assert_eq(tagged_heading_marks(independent), [(6, "2"), (0, "")])
  assert_eq(tagged_heading_marks(independent, page=1), [])
}


///|
test "PDF heading child order follows K paths rather than MCID or depth" {
  let nested = "/Span <</MCID 0>> BDC BT /F1 12 Tf 20 180 Td (Pre) Tj /Span <</ActualText (fi)>> BDC (x) Tj EMC (x) Tj ET EMC "
  let direct = "/Span <</MCID 1>> BDC BT /F1 12 Tf 20 165 Td (Second) Tj ET EMC "
  let body = "BT /F1 12 Tf 20 150 Td (Body) Tj ET"
  let nums = "0 [6 0 R 7 0 R]"
  for reverse in [false, true] {
    let stream = (if reverse { direct + nested } else { nested + direct }) + body
    let control = tagged_heading_pdf(stream, tagged=false)
    for reverse_kids in [false, true] {
      let kids = if reverse_kids { "[1 6 0 R]" } else { "[6 0 R 1]" }
      let heading = "<</Type /StructElem /S /H2 /Pg 3 0 R /P 5 0 R /K " + kids + ">>"
      let input = tagged_heading_pdf(stream, heading~, nums~)
      if reverse == reverse_kids {
        assert_eq(
          tagged_heading_marks(input),
          [(6, "2"), (4, "fix"), (0, "")],
        )
      } else {
        assert_eq(convert(input).bdf, convert(control).bdf)
      }
    }
  }
}
