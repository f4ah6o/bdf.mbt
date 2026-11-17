// Generated from observed plans of shibukawa/bdf a5e4d7a (MIT), TestPrintView.
// Public print.xlsx SHA256: 4736809ebb768729c9e8c0cb82d9700042f7b4e37c964b5b4a2de4b7db6cf645.
// Go testOptions font metrics: row/column sizes and mdw are inputs, not Moon output.
// These tests isolate pure pagination from the later drawing/metric integration.

///|
fn print_oracle_axis(
  sizes : Array[Double],
  default_size : Double,
) -> XlsxPrintAxis {
  let positions : Array[Double] = [0.0]
  for size in sizes {
    positions.push(positions.last().unwrap() + size)
  }
  { positions, default_size, }
}

///|
test "XLSX print plan fixed upstream Report" {
  let names = xlsx_read_print_names(
    "<workbook><ns0:definedNames xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><ns0:definedName name=\"_xlnm.Print_Titles\" localSheetId=\"0\">'Report'!$1:$2</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Area\" localSheetId=\"0\">'Report'!$A$1:$F$90</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Titles\" localSheetId=\"1\">'Wide'!$1:$1,'Wide'!$A:$A</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Area\" localSheetId=\"3\">'Areas'!$A$1:$C$6,'Areas'!$E$1:$G$6</ns0:definedName></ns0:definedNames></workbook>",
  )
  let plan = xlsx_plan_print(
    xlsx_read_print_setup(
      "<worksheet><ns0:sheetPr xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><ns0:outlinePr summaryBelow=\"1\" summaryRight=\"1\" /><ns0:pageSetUpPr /></ns0:sheetPr><ns0:printOptions xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" gridLines=\"1\" /><ns0:pageMargins xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" left=\"0.5\" right=\"0.5\" top=\"0.9\" bottom=\"0.8\" header=\"0.4\" footer=\"0.35\" /><ns0:pageSetup xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" paperSize=\"9\" /><ns0:rowBreaks xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" count=\"1\" manualBreakCount=\"1\"><ns0:brk id=\"30\" min=\"0\" max=\"16383\" man=\"1\" /></ns0:rowBreaks></worksheet>",
    ),
    names.get(0).unwrap_or(xlsx_print_names_new()),
    print_oracle_axis(
      [
        24.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
      ],
      15.0,
    ),
    print_oracle_axis(
      [40.5, 121.5, 47.25, 67.5, 81.0, 87.75, 60.0, 60.0, 60.0],
      60.0,
    ),
    89,
    8,
    9.0,
    "",
    "",
  )
  assert_eq(
    (plan.paper_width, plan.paper_height),
    (595.2755905511812, 841.8897637795276),
  )
  assert_eq(plan.margins, [36.0, 36.0, 64.8, 57.6, 28.8, 25.2])
  assert_eq(plan.scale, 1.0)
  assert_eq((plan.header_width, plan.header_height), (0.0, 0.0))
  assert_eq(plan.pages, [(0, 0, 0), (0, 1, 0), (0, 2, 0)])
  assert_eq(plan.areas.length(), 1)
  assert_eq(plan.areas[0].rows, [(0, 30), (30, 75), (75, 90)])
  assert_eq(plan.areas[0].columns, [(0, 6)])
  assert_eq(plan.rows.pos(0), 0.0)
  assert_eq(plan.rows.pos(30), 459.0)
  assert_eq(plan.rows.pos(75), 1134.0)
  assert_eq(plan.rows.pos(90), 1359.0)
  assert_eq(plan.columns.pos(0), 0.0)
  assert_eq(plan.columns.pos(6), 445.5)
}

///|
test "XLSX print plan fixed upstream Wide" {
  let names = xlsx_read_print_names(
    "<workbook><ns0:definedNames xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><ns0:definedName name=\"_xlnm.Print_Titles\" localSheetId=\"0\">'Report'!$1:$2</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Area\" localSheetId=\"0\">'Report'!$A$1:$F$90</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Titles\" localSheetId=\"1\">'Wide'!$1:$1,'Wide'!$A:$A</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Area\" localSheetId=\"3\">'Areas'!$A$1:$C$6,'Areas'!$E$1:$G$6</ns0:definedName></ns0:definedNames></workbook>",
  )
  let plan = xlsx_plan_print(
    xlsx_read_print_setup(
      "<worksheet><ns0:sheetPr xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><ns0:outlinePr summaryBelow=\"1\" summaryRight=\"1\" /><ns0:pageSetUpPr /></ns0:sheetPr><ns0:printOptions xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" horizontalCentered=\"1\" headings=\"1\" /><ns0:pageMargins xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" left=\"0.75\" right=\"0.75\" top=\"1\" bottom=\"1\" header=\"0.5\" footer=\"0.5\" /><ns0:pageSetup xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" orientation=\"landscape\" paperSize=\"9\" scale=\"150\" pageOrder=\"overThenDown\" /><ns0:colBreaks xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" count=\"1\" manualBreakCount=\"1\"><ns0:brk id=\"7\" min=\"0\" max=\"16383\" man=\"1\" /></ns0:colBreaks></worksheet>",
    ),
    names.get(1).unwrap_or(xlsx_print_names_new()),
    print_oracle_axis(
      [
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0,
      ],
      15.0,
    ),
    print_oracle_axis(
      [
        81.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0,
        60.0,
      ],
      60.0,
    ),
    40,
    13,
    9.0,
    "",
    "",
  )
  assert_eq(
    (plan.paper_width, plan.paper_height),
    (841.8897637795276, 595.2755905511812),
  )
  assert_eq(plan.margins, [54.0, 54.0, 72.0, 72.0, 36.0, 36.0])
  assert_eq(plan.scale, 1.5)
  assert_eq((plan.header_width, plan.header_height), (29.25, 15.0))
  assert_eq(plan.pages, [
    (0, 0, 0),
    (0, 0, 1),
    (0, 0, 2),
    (0, 1, 0),
    (0, 1, 1),
    (0, 1, 2),
    (0, 2, 0),
    (0, 2, 1),
    (0, 2, 2),
  ])
  assert_eq(plan.areas.length(), 1)
  assert_eq(plan.areas[0].rows, [(0, 19), (19, 37), (37, 41)])
  assert_eq(plan.areas[0].columns, [(0, 7), (7, 13), (13, 14)])
  assert_eq(plan.rows.pos(0), 0.0)
  assert_eq(plan.rows.pos(19), 285.0)
  assert_eq(plan.rows.pos(37), 555.0)
  assert_eq(plan.rows.pos(41), 615.0)
  assert_eq(plan.columns.pos(0), 0.0)
  assert_eq(plan.columns.pos(7), 441.0)
  assert_eq(plan.columns.pos(13), 801.0)
  assert_eq(plan.columns.pos(14), 861.0)
}

///|
test "XLSX print plan fixed upstream Fit" {
  let names = xlsx_read_print_names(
    "<workbook><ns0:definedNames xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><ns0:definedName name=\"_xlnm.Print_Titles\" localSheetId=\"0\">'Report'!$1:$2</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Area\" localSheetId=\"0\">'Report'!$A$1:$F$90</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Titles\" localSheetId=\"1\">'Wide'!$1:$1,'Wide'!$A:$A</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Area\" localSheetId=\"3\">'Areas'!$A$1:$C$6,'Areas'!$E$1:$G$6</ns0:definedName></ns0:definedNames></workbook>",
  )
  let plan = xlsx_plan_print(
    xlsx_read_print_setup(
      "<worksheet><ns0:sheetPr xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><ns0:outlinePr summaryBelow=\"1\" summaryRight=\"1\" /><ns0:pageSetUpPr fitToPage=\"1\" /></ns0:sheetPr><ns0:pageMargins xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" left=\"0.75\" right=\"0.75\" top=\"1\" bottom=\"1\" header=\"0.5\" footer=\"0.5\" /><ns0:pageSetup xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" paperSize=\"1\" fitToHeight=\"0\" /></worksheet>",
    ),
    names.get(2).unwrap_or(xlsx_print_names_new()),
    print_oracle_axis(
      [
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
        15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0,
      ],
      15.0,
    ),
    print_oracle_axis(
      [
        87.75, 87.75, 87.75, 87.75, 87.75, 87.75, 87.75, 87.75, 87.75, 87.75, 87.75,
        87.75,
      ],
      60.0,
    ),
    60,
    11,
    9.0,
    "",
    "",
  )
  assert_eq((plan.paper_width, plan.paper_height), (612.0, 792.0))
  assert_eq(plan.margins, [54.0, 54.0, 72.0, 72.0, 36.0, 36.0])
  assert_eq(plan.scale, 0.47)
  assert_eq((plan.header_width, plan.header_height), (0.0, 0.0))
  assert_eq(plan.pages, [(0, 0, 0)])
  assert_eq(plan.areas.length(), 1)
  assert_eq(plan.areas[0].rows, [(0, 61)])
  assert_eq(plan.areas[0].columns, [(0, 12)])
  assert_eq(plan.rows.pos(0), 0.0)
  assert_eq(plan.rows.pos(61), 915.0)
  assert_eq(plan.columns.pos(0), 0.0)
  assert_eq(plan.columns.pos(12), 1053.0)
}

///|
test "XLSX print plan fixed upstream Areas" {
  let names = xlsx_read_print_names(
    "<workbook><ns0:definedNames xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><ns0:definedName name=\"_xlnm.Print_Titles\" localSheetId=\"0\">'Report'!$1:$2</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Area\" localSheetId=\"0\">'Report'!$A$1:$F$90</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Titles\" localSheetId=\"1\">'Wide'!$1:$1,'Wide'!$A:$A</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Area\" localSheetId=\"3\">'Areas'!$A$1:$C$6,'Areas'!$E$1:$G$6</ns0:definedName></ns0:definedNames></workbook>",
  )
  let plan = xlsx_plan_print(
    xlsx_read_print_setup(
      "<worksheet><ns0:sheetPr xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><ns0:outlinePr summaryBelow=\"1\" summaryRight=\"1\" /><ns0:pageSetUpPr /></ns0:sheetPr><ns0:printOptions xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" horizontalCentered=\"1\" verticalCentered=\"1\" /><ns0:pageMargins xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" left=\"0.75\" right=\"0.75\" top=\"1\" bottom=\"1\" header=\"0.5\" footer=\"0.5\" /><ns0:pageSetup xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" paperSize=\"11\" firstPageNumber=\"5\" useFirstPageNumber=\"1\" /></worksheet>",
    ),
    names.get(3).unwrap_or(xlsx_print_names_new()),
    print_oracle_axis([15.0, 15.0, 15.0, 15.0, 15.0, 15.0], 15.0),
    print_oracle_axis([60.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0], 60.0),
    5,
    6,
    9.0,
    "",
    "",
  )
  assert_eq(
    (plan.paper_width, plan.paper_height),
    (419.5275590551181, 595.2755905511812),
  )
  assert_eq(plan.margins, [54.0, 54.0, 72.0, 72.0, 36.0, 36.0])
  assert_eq(plan.scale, 1.0)
  assert_eq((plan.header_width, plan.header_height), (0.0, 0.0))
  assert_eq(plan.pages, [(0, 0, 0), (1, 0, 0)])
  assert_eq(plan.areas.length(), 2)
  assert_eq(plan.areas[0].rows, [(0, 6)])
  assert_eq(plan.areas[0].columns, [(0, 3)])
  assert_eq(plan.rows.pos(0), 0.0)
  assert_eq(plan.rows.pos(6), 90.0)
  assert_eq(plan.columns.pos(0), 0.0)
  assert_eq(plan.columns.pos(3), 180.0)
  assert_eq(plan.areas[1].rows, [(0, 6)])
  assert_eq(plan.areas[1].columns, [(4, 7)])
  assert_eq(plan.rows.pos(0), 0.0)
  assert_eq(plan.rows.pos(6), 90.0)
  assert_eq(plan.columns.pos(4), 240.0)
  assert_eq(plan.columns.pos(7), 420.0)
}

///|
test "XLSX print plan fixed upstream Used" {
  let names = xlsx_read_print_names(
    "<workbook><ns0:definedNames xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><ns0:definedName name=\"_xlnm.Print_Titles\" localSheetId=\"0\">'Report'!$1:$2</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Area\" localSheetId=\"0\">'Report'!$A$1:$F$90</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Titles\" localSheetId=\"1\">'Wide'!$1:$1,'Wide'!$A:$A</ns0:definedName><ns0:definedName name=\"_xlnm.Print_Area\" localSheetId=\"3\">'Areas'!$A$1:$C$6,'Areas'!$E$1:$G$6</ns0:definedName></ns0:definedNames></workbook>",
  )
  let plan = xlsx_plan_print(
    xlsx_read_print_setup(
      "<worksheet><ns0:sheetPr xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><ns0:outlinePr summaryBelow=\"1\" summaryRight=\"1\" /><ns0:pageSetUpPr /></ns0:sheetPr><ns0:printOptions xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" gridLines=\"1\" /><ns0:pageMargins xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" left=\"0.75\" right=\"0.75\" top=\"1\" bottom=\"1\" header=\"0.5\" footer=\"0.5\" /><ns0:pageSetup xmlns:ns0=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" paperSize=\"13\" /></worksheet>",
    ),
    names.get(4).unwrap_or(xlsx_print_names_new()),
    print_oracle_axis([15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0], 15.0),
    print_oracle_axis(
      [60.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0, 60.0],
      60.0,
    ),
    6,
    9,
    9.0,
    "",
    "",
  )
  assert_eq(
    (plan.paper_width, plan.paper_height),
    (515.9055118110236, 728.503937007874),
  )
  assert_eq(plan.margins, [54.0, 54.0, 72.0, 72.0, 36.0, 36.0])
  assert_eq(plan.scale, 1.0)
  assert_eq((plan.header_width, plan.header_height), (0.0, 0.0))
  assert_eq(plan.pages, [(0, 0, 0), (0, 0, 1)])
  assert_eq(plan.areas.length(), 1)
  assert_eq(plan.areas[0].rows, [(0, 7)])
  assert_eq(plan.areas[0].columns, [(0, 6), (6, 10)])
  assert_eq(plan.rows.pos(0), 0.0)
  assert_eq(plan.rows.pos(7), 105.0)
  assert_eq(plan.columns.pos(0), 0.0)
  assert_eq(plan.columns.pos(6), 360.0)
  assert_eq(plan.columns.pos(10), 600.0)
}
