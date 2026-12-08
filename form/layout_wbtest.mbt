///|
fn wb_extract_all_text(bdf : Bytes) -> String raise {
  let doc = @core.open_single(bdf)
  let out = StringBuilder()
  for view in doc.manifest.views {
    for page in view.pages {
      for layer in page.layers {
        let res = @core.decode_object_resources(doc.part(layer.object))
        let content = @render.extract_text(res, (hash) => {
          Some(@core.decode_object_resources(doc.part(hash)))
        })
        out.write_string(@render.join_text(content.runs))
        out.write_char('\n')
      }
    }
  }
  out.to_string()
}

///|
fn wb_make_docx(body_xml : String) -> Bytes raise {
  let content_types =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
    #|  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
    #|  <Default Extension="xml" ContentType="application/xml"/>
    #|  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
    #|</Types>
  let root_rels =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    #|  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
    #|</Relationships>
  let doc_rels =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>
  let head =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
    #|  <w:body>
  let tail =
    #|    <w:sectPr><w:pgSz w:w="11906" w:h="16838"/></w:sectPr>
    #|  </w:body>
    #|</w:document>
  let document_xml = head + body_xml + tail
  @ooxml.stored_zip([
    ("[Content_Types].xml", @utf8.encode(content_types)),
    ("_rels/.rels", @utf8.encode(root_rels)),
    ("word/_rels/document.xml.rels", @utf8.encode(doc_rels)),
    ("word/document.xml", @utf8.encode(document_xml)),
  ])
}

///|
test "layout pdfme extracts exact pt coordinates, expanded kinds, and table slots" {
  let template =
    #|{
    #|  "basePdf": { "width": 210, "height": 297, "padding": [10, 10, 10, 10] },
    #|  "schemas": [[
    #|    { "name": "static_title", "type": "text", "readOnly": true, "content": "Invoice", "position": { "x": 10, "y": 10 }, "width": 50, "height": 8, "fontSize": 14 },
    #|    { "name": "customer", "type": "text", "content": "SampleCorp", "position": { "x": 20, "y": 30 }, "width": 60, "height": 8, "fontSize": 12 },
    #|    { "name": "notes", "type": "multiline", "position": { "x": 20, "y": 45 }, "width": 80, "height": 20, "fontSize": 10 },
    #|    { "name": "amount", "type": "number", "position": { "x": 20, "y": 70 }, "width": 40, "height": 8, "fontSize": 10 },
    #|    { "name": "approved", "type": "checkbox", "position": { "x": 110, "y": 30 }, "width": 6, "height": 8 },
    #|    { "name": "sig", "type": "signature", "position": { "x": 120, "y": 60 }, "width": 40, "height": 15 },
    #|    { "name": "stamp", "type": "seal", "position": { "x": 165, "y": 60 }, "width": 15, "height": 15 },
    #|    { "name": "items", "type": "table", "position": { "x": 20, "y": 100 }, "width": 160, "height": 40, "head": ["item", "qty"], "headWidthPercentages": [70, 30], "rowHeight": 10 }
    #|  ]]
    #|}
  let data = @json.parse("{\"items\":[{\"item\":\"A\",\"qty\":\"1\"},{\"item\":\"B\",\"qty\":\"2\"}]}")
  let res = layout(@utf8.encode(template), LayoutOptions::new(data~))
  assert_eq(res.format, FORMAT_PDFME)
  assert_eq(res.pages.length(), 1)
  // 6 scalar slots + 2 rows * 2 cols = 10 slots
  assert_eq(res.slots.length(), 10)
  assert_eq(res.slots[0].name, "customer")
  assert_eq(res.slots[0].kind, "text")
  assert_true((res.slots[0].x - 20.0 * 72.0 / 25.4).abs() < 0.05)
  assert_true((res.slots[0].y - 30.0 * 72.0 / 25.4).abs() < 0.05)
  assert_eq(res.slots[1].kind, "multiline")
  assert_eq(res.slots[2].kind, "number")
  assert_eq(res.slots[3].kind, "checkbox")
  assert_eq(res.slots[4].kind, "signature")
  assert_eq(res.slots[5].kind, "seal")
  assert_eq(res.sections.length(), 1)
  assert_eq(res.sections[0].name, "items")
  assert_eq(res.sections[0].row_count, 2)
  assert_eq(res.sections[0].columns, ["item", "qty"])
  // Static readOnly label remains in background BDF, dynamic content is hidden.
  let bg_text = wb_extract_all_text(res.bdf)
  assert_true(bg_text.contains("Invoice"))
  assert_false(bg_text.contains("SampleCorp"))
}

///|
test "layout docx locates scalar and subtable slots and blanks sentinels" {
  let body =
    #|    <w:p><w:r><w:t>Customer: {{customer}} End</w:t></w:r></w:p>
    #|    <w:tbl>
    #|      <w:tr>
    #|        <w:tc><w:p><w:r><w:t>{{#items}}{{item_name}}</w:t></w:r></w:p></w:tc>
    #|        <w:tc><w:p><w:r><w:t>{{qty}}{{/items}}</w:t></w:r></w:p></w:tc>
    #|      </w:tr>
    #|    </w:tbl>
  let docx = wb_make_docx(body)
  let data = @json.parse("{\"items\":[{},{}]}")
  let res = layout(docx, LayoutOptions::new(data~))
  assert_eq(res.format, FORMAT_DOCX)
  assert_true(res.pages.length() >= 1)
  // customer + 2 rows * 2 cols = 5 slots
  assert_eq(res.slots.length(), 5)
  assert_eq(res.slots[0].name, "customer")
  assert_true(res.slots[0].width >= 36.0)
  assert_eq(res.sections.length(), 1)
  assert_eq(res.sections[0].name, "items")
  assert_eq(res.sections[0].row_count, 2)
  // Background BDF must preserve static text and contain zero sentinel tokens.
  let bg_text = wb_extract_all_text(res.bdf)
  assert_true(bg_text.contains("Customer:"))
  assert_true(bg_text.contains("End"))
  assert_false(bg_text.contains("BDFS"))
}

///|
test "layout docx with empty subtable still emits section anchor without row slots" {
  let body =
    #|    <w:p><w:r><w:t>Title: {{title}}</w:t></w:r></w:p>
    #|    <w:tbl>
    #|      <w:tr>
    #|        <w:tc><w:p><w:r><w:t>{{#items}}{{item_name}}{{/items}}</w:t></w:r></w:p></w:tc>
    #|      </w:tr>
    #|    </w:tbl>
  let docx = wb_make_docx(body)
  let data = @json.parse("{\"items\":[]}")
  let res = layout(docx, LayoutOptions::new(data~))
  assert_eq(res.slots.length(), 1)
  assert_eq(res.slots[0].name, "title")
  assert_eq(res.sections.length(), 1)
  assert_eq(res.sections[0].name, "items")
  assert_eq(res.sections[0].row_count, 0)
  let bg_text = wb_extract_all_text(res.bdf)
  assert_false(bg_text.contains("BDFS"))
}

///|
test "layout xlsx print locates cell slots and blanks sentinels" {
  let xlsx = form_test_fixed_xlsx()
  let data = @json.parse("{\"items\":[{},{}]}")
  let res = layout(xlsx, LayoutOptions::new(data~, xlsx_print=true))
  assert_eq(res.format, FORMAT_XLSX)
  assert_true(res.pages.length() >= 1)
  assert_true(res.slots.length() >= 1)
  assert_true(res.slots[0].height <= 48.0)
  let bg_text = wb_extract_all_text(res.bdf)
  assert_false(bg_text.contains("BDFS"))
}

///|
fn wb_make_two_sheet_xlsx() -> Bytes raise {
  let content_types =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
    #|  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
    #|  <Default Extension="xml" ContentType="application/xml"/>
    #|  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
    #|  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
    #|  <Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
    #|</Types>
  let root_rels =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    #|  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
    #|</Relationships>
  let wb_xml =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
    #|  <sheets>
    #|    <sheet name="SheetA" sheetId="1" r:id="rId1"/>
    #|    <sheet name="SheetB" sheetId="2" r:id="rId2"/>
    #|  </sheets>
    #|</workbook>
  let wb_rels =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    #|  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
    #|  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>
    #|</Relationships>
  let sheet1 =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
    #|  <cols>
    #|    <col min="1" max="1" width="4" customWidth="1"/>
    #|    <col min="2" max="4" width="18" customWidth="1"/>
    #|  </cols>
    #|  <sheetData>
    #|    <row r="1" ht="18" customHeight="1">
    #|      <c r="A1" t="inlineStr"><is><t>Flag</t></is></c>
    #|      <c r="B1" t="inlineStr"><is><t>Notes</t></is></c>
    #|    </row>
    #|    <row r="2" ht="20" customHeight="1">
    #|      <c r="A2" t="inlineStr"><is><t>{{flag}}</t></is></c>
    #|      <c r="B2" t="inlineStr"><is><t>{{notes}}</t></is></c>
    #|    </row>
    #|    <row r="3" ht="20" customHeight="1"/>
    #|    <row r="4" ht="20" customHeight="1"/>
    #|  </sheetData>
    #|  <mergeCells count="1">
    #|    <mergeCell ref="B2:D4"/>
    #|  </mergeCells>
    #|</worksheet>
  let sheet2 =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
    #|  <sheetData>
    #|    <row r="1" ht="18" customHeight="1">
    #|      <c r="A1" t="inlineStr"><is><t>Detail</t></is></c>
    #|      <c r="B1" t="inlineStr"><is><t>{{detail}}</t></is></c>
    #|    </row>
    #|  </sheetData>
    #|</worksheet>
  @ooxml.stored_zip([
    ("[Content_Types].xml", @utf8.encode(content_types)),
    ("_rels/.rels", @utf8.encode(root_rels)),
    ("xl/workbook.xml", @utf8.encode(wb_xml)),
    ("xl/_rels/workbook.xml.rels", @utf8.encode(wb_rels)),
    ("xl/worksheets/sheet1.xml", @utf8.encode(sheet1)),
    ("xl/worksheets/sheet2.xml", @utf8.encode(sheet2)),
  ])
}

///|
test "layout xlsx multi-sheet scans all views and snaps merged and small cells" {
  let xlsx = wb_make_two_sheet_xlsx()
  let res = layout(xlsx, LayoutOptions::new(xlsx_print=true))
  assert_eq(res.format, FORMAT_XLSX)
  assert_eq(res.views.length(), 2)
  assert_eq(res.views[0].title, "SheetA")
  assert_eq(res.views[1].title, "SheetB")
  let mut flag_slot : @tag.FormSlot? = None
  let mut notes_slot : @tag.FormSlot? = None
  let mut detail_slot : @tag.FormSlot? = None
  for slot in res.slots {
    if slot.name == "flag" {
      flag_slot = Some(slot)
    } else if slot.name == "notes" {
      notes_slot = Some(slot)
    } else if slot.name == "detail" {
      detail_slot = Some(slot)
    }
  }
  guard flag_slot is Some(fs) else { fail("missing flag slot") }
  guard notes_slot is Some(ns) else { fail("missing notes slot") }
  guard detail_slot is Some(ds) else { fail("missing detail slot") }
  // Flag is a narrow single cell (~24pt wide, ~20pt tall), notes is a wide 3-row merged cell (>200pt wide, ~60pt tall).
  assert_eq(fs.view, res.views[0].id)
  assert_true(fs.width < 40.0)
  assert_true(fs.height >= 14.0 && fs.height <= 26.0)
  assert_eq(ns.view, res.views[0].id)
  assert_true(ns.width > 180.0)
  assert_true(ns.height >= 50.0 && ns.height <= 70.0)
  // Detail lives on SheetB's view.
  assert_eq(ds.view, res.views[1].id)
  let bg_text = wb_extract_all_text(res.bdf)
  assert_false(bg_text.contains("BDFS"))
}

///|
test "layout xlsx mixed multi-tag cell separates tokens horizontally and skips diagonal-slash cells" {
  let content_types =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
    #|  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
    #|  <Default Extension="xml" ContentType="application/xml"/>
    #|  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
    #|  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
    #|  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
    #|</Types>
  let root_rels =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    #|  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
    #|</Relationships>
  let wb_xml =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
    #|  <sheets><sheet name="Main" sheetId="1" r:id="rId1"/></sheets>
    #|</workbook>
  let wb_rels =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    #|  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
    #|  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
    #|</Relationships>
  let styles_xml =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
    #|  <fonts count="1"><font><sz val="11"/><name val="Arial"/></font></fonts>
    #|  <fills count="1"><fill><patternFill patternType="none"/></fill></fills>
    #|  <borders count="2">
    #|    <border><left/><right/><top/><bottom/><diagonal/></border>
    #|    <border diagonalUp="1"><left/><right/><top/><bottom/><diagonal style="thin"/></border>
    #|  </borders>
    #|  <cellXfs count="2">
    #|    <xf fontId="0" fillId="0" borderId="0"/>
    #|    <xf fontId="0" fillId="0" borderId="1" applyBorder="1"/>
    #|  </cellXfs>
    #|</styleSheet>
  let sheet1 =
    #|<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    #|<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
    #|  <cols>
    #|    <col min="1" max="1" width="42" customWidth="1"/>
    #|    <col min="2" max="2" width="14" customWidth="1"/>
    #|  </cols>
    #|  <sheetData>
    #|    <row r="1" ht="20" customHeight="1">
    #|      <c r="A1" t="inlineStr"><is><t>期間：{{start_date}} ～ {{end_date}}</t></is></c>
    #|      <c r="B1" s="1" t="inlineStr"><is><t>{{excluded_cell}}</t></is></c>
    #|    </row>
    #|  </sheetData>
    #|</worksheet>
  let xlsx = @ooxml.stored_zip([
    ("[Content_Types].xml", @utf8.encode(content_types)),
    ("_rels/.rels", @utf8.encode(root_rels)),
    ("xl/workbook.xml", @utf8.encode(wb_xml)),
    ("xl/_rels/workbook.xml.rels", @utf8.encode(wb_rels)),
    ("xl/styles.xml", @utf8.encode(styles_xml)),
    ("xl/worksheets/sheet1.xml", @utf8.encode(sheet1)),
  ])
  let res = layout(xlsx, LayoutOptions::new(xlsx_print=true))
  let mut s_slot : @tag.FormSlot? = None
  let mut e_slot : @tag.FormSlot? = None
  let mut diag_slot : @tag.FormSlot? = None
  for slot in res.slots {
    if slot.name == "start_date" {
      s_slot = Some(slot)
    } else if slot.name == "end_date" {
      e_slot = Some(slot)
    } else if slot.name == "excluded_cell" {
      diag_slot = Some(slot)
    }
  }
  guard s_slot is Some(ss) else { fail("missing start_date slot") }
  guard e_slot is Some(es) else { fail("missing end_date slot") }
  // Diagonal-slashed cell must not emit an interactive slot.
  assert_true(diag_slot is None)
  // Both tokens align vertically to the row and never overlap horizontally.
  assert_true((ss.y - es.y).abs() < 0.05)
  assert_true((ss.height - es.height).abs() < 0.05)
  assert_true(es.x > ss.x + 20.0)
}
