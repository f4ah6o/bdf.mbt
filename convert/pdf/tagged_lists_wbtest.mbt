///|
fn pdf_flat_list_test_input(
  list_kids~ : String = "[7 0 R 9 0 R]",
  list_extra~ : String = "",
  second_kids~ : String = "1",
  second_page~ : String = "3 0 R",
  second_parent~ : String = "9 0 R",
  row~ : String = "[8 0 R 10 0 R]",
  root_extra~ : String = "",
  tagged~ : Bool = true,
  content~ : String = "/Span <</MCID 0>> BDC BT /F1 12 Tf 20 180 Td (First item) Tj ET EMC /Span <</MCID 1>> BDC BT /F1 12 Tf 20 155 Td (Second item) Tj ET EMC",
) -> Bytes {
  pdf_test_pdf([
    if tagged {
      b"<</Type /Catalog /Pages 2 0 R /StructTreeRoot 5 0 R>>"
    } else {
      b"<</Type /Catalog /Pages 2 0 R>>"
    },
    b"<</Type /Pages /Count 1 /Kids [3 0 R] /MediaBox [0 0 200 200]>>",
    b"<</Type /Page /Parent 2 0 R /StructParents 0 /Contents 4 0 R>>",
    pdf_test_stream("", @utf8.encode(content)),
    @utf8.encode(
      "<</Type /StructTreeRoot /K 6 0 R /ParentTree <</Nums [0 \{row}]>> \{root_extra}>>",
    ),
    @utf8.encode(
      "<</Type /StructElem /S /L /P 5 0 R /K \{list_kids} \{list_extra}>>",
    ),
    b"<</Type /StructElem /S /LI /P 6 0 R /K 8 0 R>>",
    b"<</Type /StructElem /S /NonStruct /P 7 0 R /Pg 3 0 R /K 0>>",
    b"<</Type /StructElem /S /LI /P 6 0 R /K 10 0 R>>",
    @utf8.encode(
      "<</Type /StructElem /S /Span /P \{second_parent} /Pg \{second_page} /K \{second_kids}>>",
    ),
  ])
}

///|
fn pdf_flat_list_test_rows(data : Bytes) -> Map[Int64, PdfListTarget] raise {
  let file = pdf_open_file(data)
  let catalog = file.page_deref(file.trailer_entry(b"Root"))
  let (pages, _) = file.page_leaves()
  file.page_list_rows(catalog, pages).get(3L).unwrap_or({})
}

///|
test "PDF flat list structure follows complete declared children in order" {
  let forward = pdf_flat_list_test_rows(pdf_flat_list_test_input())
  let reverse = pdf_flat_list_test_rows(
    pdf_flat_list_test_input(list_kids="[9 0 R 7 0 R]"),
  )
  assert_eq(forward.length(), 2)
  assert_eq(reverse.length(), 2)
  assert_eq(
    forward.get(0L).map(x => (x.list, x.item, x.count)),
    Some((6L, 0, 2)),
  )
  assert_eq(forward.get(1L).map(x => x.item), Some(1))
  assert_eq(reverse.get(0L).map(x => x.item), Some(1))
  assert_eq(reverse.get(1L).map(x => x.item), Some(0))
}

///|
test "PDF flat list structure excludes the whole list on unresolved children" {
  for
    data in [
      pdf_flat_list_test_input(second_kids="<</Type /MCR /MCID 1>>"),
      pdf_flat_list_test_input(second_kids="[1 2]"),
      pdf_flat_list_test_input(second_kids="6 0 R"),
      pdf_flat_list_test_input(second_kids="99 0 R"),
      pdf_flat_list_test_input(second_page="3 1 R"),
      pdf_flat_list_test_input(second_page="2 0 R"),
      pdf_flat_list_test_input(second_parent="7 0 R"),
      pdf_flat_list_test_input(row="[8 0 R null]"),
      pdf_flat_list_test_input(row="[8 0 R 10 1 R]"),
      pdf_flat_list_test_input(list_kids="[7 0 R 7 0 R]"),
      pdf_flat_list_test_input(list_kids="[7 0 R 5 0 R]"),
      pdf_flat_list_test_input(root_extra="/RoleMap <</LI /P>>"),
      pdf_flat_list_test_input(
        list_extra="/A <</O /List /ListNumbering /Decimal>>",
      ),
    ] {
    assert_true(pdf_flat_list_test_rows(data).is_empty())
  }
}

///|
test "PDF flat list output commits only complete contiguous lists" {
  let first : PdfListTarget = { list: 6L, item: 0, count: 2, }
  let second : PdfListTarget = { ..first, item: 1, }
  let independent : PdfListTarget = { list: 9L, item: 0, count: 1, }
  for
    sequence in [
      [Some(first), Some(first), Some(second), None],
      [Some(second), Some(first), None, None],
      [Some(first), None, Some(second), None],
      [Some(first), Some(second), None, Some(first)],
      [Some(first), None, None, None],
    ] {
    let output = PdfListOutput::new()
    for i, target in sequence {
      output.observe(target, i * 10, i * 10 + 1)
    }
    output.observe(Some(independent), 40, 41)
    let marks = output.finish(50)
    let separate = marks.filter(m => m.list == 9L).map(m => (m.offset, m.kind))
    assert_eq(separate, [(41, 7), (41, 8), (50, 11)])
    let list = marks.filter(m => m.list == 6L).map(m => (m.offset, m.kind))
    if sequence == [Some(first), Some(first), Some(second), None] {
      assert_eq(list, [(1, 7), (1, 8), (21, 8), (30, 11)])
    } else {
      assert_true(list.is_empty())
    }
  }
}

///|
test "PDF flat list commit preserves the saved index and original text" {
  for kind in ["fixed", "flow"] {
    let tagged = convert(pdf_flat_list_test_input(), kind~)
    let plain = convert(pdf_flat_list_test_input(tagged=false), kind~)
    let view = @core.open_single(tagged.bdf).manifest.views[0]
    let control = @core.open_single(plain.bdf).manifest.views[0]
    assert_true(view.text_index is Some(_))
    assert_eq(view.text_index, control.text_index)
    assert_eq(tagged_heading_marks(pdf_flat_list_test_input()), [
      (7, ""),
      (8, ""),
      (8, ""),
      (11, ""),
    ])
    assert_eq(
      convert(pdf_flat_list_test_input(), kind~, no_text_index=true).bdf,
      convert(pdf_flat_list_test_input(tagged=false), kind~, no_text_index=true).bdf,
    )
  }
}

///|
test "PDF flat list commit drops all marks when actual output is incomplete" {
  let a = "/Span <</MCID 0>> BDC BT /F1 12 Tf 20 180 Td (First) Tj ET EMC "
  let b = "/Span <</MCID 1>> BDC BT /F1 12 Tf 20 155 Td (Second) Tj ET EMC "
  let body = "BT /F1 12 Tf 20 165 Td (Body) Tj ET "
  for
    content in [
      b + a,
      a + body + b,
      a,
      a + a + b,
      a + "/Span <</MCID 1>> BDC BT ET EMC",
      a + "/Artifact BMC " + b + "EMC",
      a + "/Span <</MCID 1>> BDC BT /F1 12 Tf 3 Tr (Hidden) Tj ET EMC",
      "/Span <</ActualText (Both)>> BDC " + a + b + "EMC",
      "BT /F1 12 Tf /Span <</MCID 0>> BDC (First) Tj EMC /Span <</MCID 1>> BDC (Second) Tj EMC ET",
    ] {
    assert_eq(
      convert(pdf_flat_list_test_input(content~)).bdf,
      convert(pdf_flat_list_test_input(content~, tagged=false)).bdf,
    )
  }
}

///|
test "PDF flat list commit is withdrawn if extraction cannot save an index" {
  let index_budget = @render.TextExtractionBudget::new()
  let recursive = @core.ObjectBuilder::new()
  let child = recursive.add_object(
    "11111111111111111111111111111111",
    (0.0F, 0.0F, 1.0F, 1.0F),
  )
  recursive.use_object(child)
  let resources = @core.decode_object_resources(recursive.encode())
  let failure = try {
    ignore(
      @render.extract_text_with_budget(
        resources,
        _ => Some(resources),
        index_budget,
      ),
    )
    ""
  } catch {
    @render.InvalidOperands(message) => message
    _ => ""
  }
  assert_eq(failure, "objects draw objects too deep")
  let (tagged, warnings, _, _) = pdf_graphics_document_full(
    pdf_flat_list_test_input(),
    index_budget~,
  )
  let (plain, _, _, _) = pdf_graphics_document_full(
    pdf_flat_list_test_input(tagged=false),
    index_budget~,
  )
  assert_eq(warnings, ["text index: bdf: objects draw objects too deep"])
  assert_true(@core.open_single(tagged).manifest.views[0].text_index is None)
  assert_eq(tagged, plain)
}

///|
test "PDF flat list preserves ActualText across runs of a single item" {
  let content = "/Span <</MCID 0>> BDC /Span <</ActualText (First)>> BDC BT /F1 12 Tf 20 180 Td (A) Tj 0 -16 Td (B) Tj ET EMC EMC /Span <</MCID 1>> BDC BT /F1 12 Tf 20 145 Td (Second) Tj ET EMC"
  let candidate = pdf_flat_list_test_input(content~)
  let baseline = pdf_flat_list_test_input(content~, tagged=false)
  let marks = tagged_heading_marks(candidate)
  assert_eq(marks.filter(m => m.0 != 4), [(7, ""), (8, ""), (8, ""), (11, "")])
  assert_eq(marks.filter(m => m.0 == 4), tagged_heading_marks(baseline))
  assert_eq(
    @core.open_single(convert(candidate).bdf).manifest.views[0].text_index,
    @core.open_single(convert(baseline).bdf).manifest.views[0].text_index,
  )
}

///|
test "PDF flat list falls back for clipped or out-of-page text" {
  let first = "/Span <</MCID 0>> BDC BT /F1 12 Tf 20 180 Td (First item) Tj ET EMC "
  let second = "/Span <</MCID 1>> BDC BT /F1 12 Tf 20 155 Td (Second item) Tj ET EMC "
  for
    content in [
      first + "q 0 0 1 1 re W n " + second + "Q",
      first + "q 20 150 12 20 re W n " + second + "Q",
      first + "q 0 0 m 200 0 l 200 200 l 0 200 l h W n " + second + "Q",
      first +
      "/Span <</MCID 1>> BDC BT /F1 12 Tf 220 155 Td (Second item) Tj ET EMC",
      first +
      "/Span <</MCID 1>> BDC BT /F1 12 Tf 1 0.1 0 1 20 155 Tm (Second item) Tj ET EMC",
    ] {
    for kind in ["fixed", "flow"] {
      assert_eq(
        convert(pdf_flat_list_test_input(content~), kind~).bdf,
        convert(pdf_flat_list_test_input(content~, tagged=false), kind~).bdf,
      )
    }
  }
  for
    content in [
      "q 10 140 110 55 re W n " + first + second + "Q",
      first + "q 0 0 1 1 re W n Q " + second,
    ] {
    assert_eq(tagged_heading_marks(pdf_flat_list_test_input(content~)), [
      (7, ""),
      (8, ""),
      (8, ""),
      (11, ""),
    ])
  }
}

///|
test "PDF flat list visibility keeps another list on the same page" {
  let builder = @core.ObjectBuilder::new()
  builder.set_bbox(0.0F, 0.0F, 200.0F, 200.0F)
  for x in [220.0F, 20.0F] {
    builder.mark(@core.MARK_LIST, "")
    builder.mark(@core.MARK_LIST_ITEM, "")
    builder.fill_text("Item", x, 45.0F, 20.0F)
    builder.mark(@core.MARK_END, "")
  }
  let marks : Array[PdfListMark] = [
    { list: 1L, offset: 0, kind: @core.MARK_LIST, },
    { list: 1L, offset: 0, kind: @core.MARK_LIST_ITEM, },
    { list: 1L, offset: 0, kind: @core.MARK_END, },
    { list: 2L, offset: 0, kind: @core.MARK_LIST, },
    { list: 2L, offset: 0, kind: @core.MARK_LIST_ITEM, },
    { list: 2L, offset: 0, kind: @core.MARK_END, },
  ]
  let resources = @core.decode_object_resources(builder.encode())
  assert_eq(pdf_list_visible_marks(resources, marks).map(m => m.list), [
    2L, 2L, 2L,
  ])
}

///|
test "PDF flat list requires nonblank drawing for each ActualText item" {
  let first = "/Span <</MCID 0>> BDC BT /F1 12 Tf 20 180 Td (First item) Tj ET EMC "
  let open_item = "/Span <</MCID 1 /ActualText (Second item)>> BDC "
  let blank = "BT /F1 12 Tf 20 155 Td (   ) Tj ET "
  for
    content in [
      first + open_item + blank + "EMC",
      first + open_item + "q 0 0 1 1 re W n " + blank + "Q EMC",
      first + open_item + "BT /F1 12 Tf 240 155 Td (   ) Tj ET EMC",
      "/Span <</MCID 0 /ActualText (First item)>> BDC " +
      blank +
      "EMC " +
      open_item +
      "BT /F1 12 Tf 20 140 Td (Painted) Tj ET EMC",
    ] {
    for kind in ["fixed", "flow"] {
      let candidate = convert(pdf_flat_list_test_input(content~), kind~)
      let baseline = convert(
        pdf_flat_list_test_input(content~, tagged=false),
        kind~,
      )
      assert_eq(candidate.bdf, baseline.bdf)
    }
  }
  let content = first +
    open_item +
    "BT /F1 12 Tf 20 155 Td (   ) Tj (Painted) Tj ET EMC"
  let candidate = pdf_flat_list_test_input(content~)
  let baseline = pdf_flat_list_test_input(content~, tagged=false)
  let marks = tagged_heading_marks(candidate)
  assert_eq(marks.filter(mark => mark.0 != 4), [
    (7, ""),
    (8, ""),
    (8, ""),
    (11, ""),
  ])
  assert_eq(marks.filter(mark => mark.0 == 4), tagged_heading_marks(baseline))
  assert_eq(
    @core.open_single(convert(candidate).bdf).manifest.views[0].text_index,
    @core.open_single(convert(baseline).bdf).manifest.views[0].text_index,
  )
}
