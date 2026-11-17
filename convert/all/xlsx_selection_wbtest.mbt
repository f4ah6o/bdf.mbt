///|
// Entirely synthetic OOXML: visible, hidden, very-hidden and chart sheets.
fn selection_xlsx_package(
  padded~ : Bool = false,
  list_table~ : Bool = false,
) -> Bytes raise {
  let ns = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
  let entries : Array[(String, Bytes)] = [
    (
      "[Content_Types].xml",
      @utf8.encode(
        "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"xml\" ContentType=\"application/xml\"/></Types>",
      ),
    ),
    (
      "_rels/.rels",
      @utf8.encode(
        "<Relationships><Relationship Id=\"rId1\" Type=\"\{ns}/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>",
      ),
    ),
    (
      "xl/workbook.xml",
      @utf8.encode(
        "<workbook xmlns:r=\"\{ns}\"><sheets><sheet name=\"Visible\" r:id=\"s1\"/><sheet name=\"Hidden\" state=\"hidden\" r:id=\"s2\"/><sheet name=\"VeryHidden\" state=\"veryHidden\" r:id=\"s3\"/><sheet name=\"Chart\" r:id=\"s4\"/></sheets></workbook>",
      ),
    ),
    (
      "xl/_rels/workbook.xml.rels",
      @utf8.encode(
        "<Relationships><Relationship Id=\"s1\" Type=\"\{ns}/worksheet\" Target=\"worksheets/s1.xml\"/><Relationship Id=\"s2\" Type=\"\{ns}/worksheet\" Target=\"worksheets/s2.xml\"/><Relationship Id=\"s3\" Type=\"\{ns}/worksheet\" Target=\"worksheets/s3.xml\"/><Relationship Id=\"s4\" Type=\"\{ns}/chartsheet\" Target=\"chartsheets/s4.xml\"/></Relationships>",
      ),
    ),
    ("xl/chartsheets/s4.xml", @utf8.encode("<chartsheet/>")),
  ]
  let padding = if padded { "<!--" + "x".repeat(1048576) + "-->" } else { "" }
  if list_table {
    entries.push(
      (
        "xl/worksheets/_rels/s1.xml.rels",
        @utf8.encode(
          "<Relationships><Relationship Id=\"table\" Type=\"\{ns}/table\" Target=\"../tables/t1.xml\"/></Relationships>",
        ),
      ),
    )
    entries.push(
      (
        "xl/tables/t1.xml",
        @utf8.encode(
          "<table name=\"Values\" ref=\"A1:A1\" headerRowCount=\"0\"><tableColumns><tableColumn name=\"Value\"/></tableColumns></table>",
        ),
      ),
    )
  }
  for n in 1..<=3 {
    let table = if list_table && n == 1 {
      "<tableParts><tablePart xmlns:r=\"\{ns}\" r:id=\"table\"/></tableParts>"
    } else {
      ""
    }

    entries.push(
      (
        "xl/worksheets/s\{n}.xml",
        @utf8.encode(
          "<worksheet><sheetData><row r=\"1\"><c r=\"A1\" t=\"inlineStr\"><is><t>Sheet \{n}</t></is></c></row></sheetData>\{padding}\{table}</worksheet>",
        ),
      ),
    )
  }
  @ooxml.stored_zip(entries)
}

///|
fn selection_view_ids(bdf : Bytes) -> Array[String] raise {
  @core.open_single(bdf).manifest.views.map(v => v.id)
}

///|
test "XLSX selection API includes hidden only by opt-in or explicit selection" {
  let data = selection_xlsx_package()
  let default = @xlsx.convert_plain_no_fonts(data)
  assert_eq(default.sheets, 2)
  assert_eq(selection_view_ids(default.bdf), ["sheet1", "sheet4"])
  assert_eq(
    selection_view_ids(
      @xlsx.convert_plain_no_fonts(data, include_hidden=true).bdf,
    ),
    ["sheet1", "sheet2", "sheet3", "sheet4"],
  )
  assert_eq(
    selection_view_ids(@xlsx.convert_plain_no_fonts(data, pages="2-3").bdf),
    ["sheet2", "sheet3"],
  )
  assert_eq(
    selection_view_ids(@xlsx.convert_plain_no_fonts(data, pages="4,1").bdf),
    ["sheet4", "sheet1"],
  )
  assert_eq(
    selection_view_ids(@xlsx.convert_plain_no_fonts(data, pages="3-").bdf),
    ["sheet3", "sheet4"],
  )
  for spec in ["bad", "0", "3-1", "5", "1-5"] {
    assert_true(
      try {
        ignore(@xlsx.convert_plain_no_fonts(data, pages=spec))
        false
      } catch {
        _ => true
      },
    )
  }
}

///|
test "XLSX entrypoints forward hidden and pages consistently" {
  let data = selection_xlsx_package()
  for name in ["book.xlsx", "book.xlsm", ""] {
    for
      (params, expected) in [
        ({}, ["sheet1", "sheet4"]),
        ({ "hidden": "true" }, ["sheet1", "sheet2", "sheet3", "sheet4"]),
        ({ "pages": "2" }, ["sheet2"]),
        ({ "pages": "4,1" }, ["sheet4", "sheet1"]),
      ] {
      let result = convert(data, name~, params~)
      assert_eq(selection_view_ids(result.bdf), expected)
      assert_eq(
        result.summary,
        "\{expected.length()} sheet(s), 0 embedded font(s)",
      )
    }
  }
}

///|
test "XLSX explicit repeats retain sheet identifiers in the manifest" {
  let result = @xlsx.convert_plain_no_fonts(
    selection_xlsx_package(),
    pages="4,1,1",
  )
  assert_eq(result.sheets, 3)
  let document = @core.open_single(result.bdf)
  assert_eq(document.manifest.views.map(v => v.id), [
    "sheet4", "sheet1", "sheet1",
  ])
  assert_eq(document.manifest.tables.length(), 1)
  assert_true(
    result.warnings.contains(
      "sheet \"Visible\": the values are not stored as the table sheet1: bdf: a table \"sheet1\" already",
    ),
  )

  let manifest = @core.manifest_json(result.bdf)
  let views = match manifest {
    { "views": Array(views), .. } => views
    _ => fail("missing views")
  }
  assert_eq(views.length(), 3)
  assert_true(views[0] is { "id": String("sheet4"), .. })
  assert_true(views[1] is { "id": String("sheet1"), .. })
  assert_true(views[2] is { "id": String("sheet1"), .. })
}

///|
test "XLSX hidden boolean follows upstream spellings and rejects invalid values" {
  let data = selection_xlsx_package()
  for hidden in ["1", "t", "T", "true", "TRUE", "True"] {
    assert_eq(
      selection_view_ids(
        convert(data, name="a.xlsx", params={ "hidden": hidden }).bdf,
      ).length(),
      4,
    )
  }
  for hidden in ["", "0", "f", "F", "false", "FALSE", "False"] {
    assert_eq(
      selection_view_ids(
        convert(data, name="a.xlsx", params={ "hidden": hidden }).bdf,
      ).length(),
      2,
    )
  }
  for hidden in ["yes", " true ", "TrUe"] {
    assert_true(
      try {
        ignore(convert(data, name="a.xlsx", params={ "hidden": hidden }))
        false
      } catch {
        _ => true
      },
    )
  }
}

///|
test "XLSX font API and registered font path preserve sheet selection" {
  let data = selection_xlsx_package()
  let font = read_fixture("visual/synthetic.ttf")
  let direct = @xlsx.convert_plain_with_font(data, font, pages="2,4")
  assert_eq(selection_view_ids(direct.bdf), ["sheet2", "sheet4"])
  let database = @fontdb.Database::new()
  assert_eq(database.add_file("synthetic.ttf", font), 1)
  let registered = convert(
    data,
    name="a.xlsx",
    params={ "pages": "2,4" },
    database~,
  )
  assert_eq(selection_view_ids(registered.bdf), ["sheet2", "sheet4"])
  assert_eq(registered.summary, "2 sheet(s), 1 embedded font(s)")
}

///|
test "XLSX selected large sheets preserve output across batch threshold" {
  let small = selection_xlsx_package()
  let large = selection_xlsx_package(padded=true)
  for pages in ["1", "2-3", "4,2,1"] {
    let expected = @xlsx.convert_plain_no_fonts(small, pages~)
    let actual = @xlsx.convert_plain_no_fonts(large, pages~)
    // Batching changes part storage order, not views or attached tables.
    let actual_manifest = @core.manifest_json(actual.bdf)
    let expected_manifest = @core.manifest_json(expected.bdf)
    match (actual_manifest, expected_manifest) {
      ({ "views": av, "tables": at, .. }, { "views": ev, "tables": et, .. }) => {
        assert_eq(av, ev)
        assert_eq(at, et)
      }
      _ => fail("missing workbook output")
    }
    let actual_parts = @core.open_single(actual.bdf).manifest.parts.map(p => {
      p.kind + ":" + p.hash
    })
    let expected_parts = @core.open_single(expected.bdf).manifest.parts.map(p => {
      p.kind + ":" + p.hash
    })
    actual_parts.sort()
    expected_parts.sort()
    assert_eq(actual_parts, expected_parts)
    assert_eq(selection_view_ids(actual.bdf), selection_view_ids(expected.bdf))
    assert_eq(actual.sheets, expected.sheets)
  }
}

///|
test "XLSX repeated selection skips duplicate sheet table but keeps ListObjects" {
  let result = @xlsx.convert_plain_no_fonts(
    selection_xlsx_package(list_table=true),
    pages="1,1",
  )
  let document = @core.open_single(result.bdf)
  assert_eq(document.manifest.views.map(v => v.id), ["sheet1", "sheet1"])
  assert_eq(document.manifest.tables.map(t => t.id), [
    "sheet1", "table-1", "table-2",
  ])
}
