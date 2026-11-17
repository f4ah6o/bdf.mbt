///|
fn print_test_plan(
  text : String,
  names~ : XlsxPrintNames = xlsx_print_names_new(),
  used_row~ : Int32 = 89,
  used_column~ : Int32 = 5,
  locale~ : String = "",
  paper~ : String = "",
) -> XlsxPrintPlan raise {
  xlsx_plan_print(
    xlsx_read_print_setup(text),
    names,
    { positions: [0.0], default_size: 15.0, },
    { positions: [0.0], default_size: 60.0, },
    used_row,
    used_column,
    7.0,
    locale,
    paper,
  )
}

///|
test "XLSX print setup paper precedence measures and margins" {
  assert_eq(xlsx_print_measure(" 210mm "), 210.0 * 72.0 / 25.4)
  assert_eq(xlsx_print_measure("8.5in"), 612.0)
  for value in ["nanpt", "infpt", "-1pt", "3", "1PX"] {
    assert_eq(xlsx_print_measure(value), 0.0)
  }
  let ja = print_test_plan("<worksheet/>", locale="ja")
  assert_eq(ja.paper_width, 210.0 * (72.0 / 25.4))
  assert_eq(print_test_plan("<worksheet/>", paper="legal").paper_height, 1008.0)
  let known = print_test_plan(
    "<worksheet><pageSetup paperSize=\"1\" orientation=\"landscape\"/></worksheet>",
    paper="a4",
  )
  assert_eq((known.paper_width, known.paper_height), (792.0, 612.0))
  let custom = print_test_plan(
    "<worksheet><pageMargins left=\"100\" right=\"100\"/><pageSetup paperWidth=\"20000pt\" paperHeight=\"100pt\"/></worksheet>",
  )
  assert_eq(custom.paper_width, 14400.0)
  assert_eq(custom.margins[0], 0.0)
  assert_eq(custom.margins[2], 0.0)
}

///|
test "XLSX print names split quoted sheets and bounded titles" {
  assert_eq(xlsx_print_split_refs("'a,b'!$A$1:$C$5,'it''s!'!$E:$F"), [
    "$A$1:$C$5", "$E:$F",
  ])
  let parsed = xlsx_read_print_names(
    "<workbook><definedNames><definedName name=\"_xlnm.Print_Titles\" localSheetId=\"0\">'s'!$1:$2,'s'!$A:$A</definedName><definedName name=\"_xlnm.Print_Area\" localSheetId=\"0\">'s'!$A$1:$F$90</definedName></definedNames></workbook>",
  )
  let names = parsed[0]
  assert_eq(names.title_rows, Some((0, 1)))
  assert_eq(names.title_columns, Some((0, 0)))
  assert_eq(names.areas.length(), 1)
  let plan = print_test_plan(
    "<worksheet><pageSetup paperSize=\"9\"/><rowBreaks><brk id=\"30\" man=\"1\"/></rowBreaks></worksheet>",
    names~,
  )
  assert_eq(plan.areas[0].rows, [(0, 30), (30, 76), (76, 90)])
  assert_eq(plan.areas[0].columns, [(0, 6)])
}

///|
test "XLSX print fit scale order and keep-together boundaries" {
  let fit = print_test_plan(
    "<worksheet><sheetPr><pageSetUpPr fitToPage=\"1\"/></sheetPr><pageSetup fitToWidth=\"1\" fitToHeight=\"0\" scale=\"400\"/></worksheet>",
    used_row=60,
    used_column=11,
  )
  assert_eq(fit.scale, 0.71)
  assert_eq(fit.areas[0].columns, [(0, 12)])
  assert_eq(fit.areas[0].rows, [(0, 61)])
  assert_eq(xlsx_print_join_keep([(3, 5), (1, 3), (6, 7), (-1, 0)]), [
    (1, 5),
    (6, 7),
  ])
  let plan = print_test_plan(
    "<worksheet><pageSetup scale=\"150\" pageOrder=\"overThenDown\"/></worksheet>",
    used_column=13,
  )
  assert_eq(plan.pages[0], (0, 0, 0))
  assert_eq(plan.pages[1], (0, 0, 1))
}

///|
test "XLSX print safety caps and scoped titles preserve manual breaks" {
  let setup = xlsx_read_print_setup(
    "<worksheet><pageSetup scale=\"999\" fitToWidth=\"999999\" fitToHeight=\"-9\"/><rowBreaks><brk id=\"4\" man=\"1\"/><brk id=\"2\" man=\"1\"/><brk id=\"3\"/><brk id=\"0\" man=\"1\"/><brk id=\"1048576\" man=\"1\"/></rowBreaks></worksheet>",
  )
  assert_eq(setup.row_breaks, [2, 4])
  assert_eq((setup.fit_width, setup.fit_height), (16384, 0))
  let unlimited = print_test_plan(
    "<worksheet><sheetPr><pageSetUpPr fitToPage=\"1\"/></sheetPr><pageSetup fitToWidth=\"0\" fitToHeight=\"0\"/></worksheet>",
  )
  assert_eq(unlimited.scale, 1.0)
  let names : XlsxPrintNames = {
    ..xlsx_print_names_new(),
    title_rows: Some((1, 2)),
    title_scope: Some({
      row_start: 1L,
      row_end: 10L,
      column_start: 0,
      column_end: 5,
    }),
  }
  let scoped = print_test_plan("<worksheet/>", names~)
  assert_false(scoped.row_titles(2))
  assert_true(scoped.row_titles(3))
  assert_false(scoped.row_titles(11))
  assert_eq(scoped.keep_rows, [(1, 3)])
  let empty = print_test_plan("<worksheet/>", used_row=-1, used_column=-1)
  assert_eq(empty.pages.length(), 0)
  let capped = print_test_plan(
    "<worksheet><pageSetup paperWidth=\"1pt\" paperHeight=\"1pt\"/></worksheet>",
    used_row=1048575,
    used_column=0,
  )
  assert_eq(capped.pages.length(), 16384)
  assert_eq(capped.warnings.length(), 1)
}

///|
test "XLSX print unsignedInt values clamp before narrowing" {
  let plan = print_test_plan(
    "<worksheet><sheetPr><pageSetUpPr fitToPage=\"1\"/></sheetPr><pageSetup fitToWidth=\"4294967295\" fitToHeight=\"0\" firstPageNumber=\"4294967295\"/></worksheet>",
    used_column=13,
  )
  assert_eq(plan.setup.fit_width, 16384)
  assert_eq(plan.setup.first_page, 1048576)
  assert_eq(plan.scale, 1.0)
  let setup = xlsx_read_print_setup(
    "<worksheet><pageSetup fitToWidth=\"2147483648\" fitToHeight=\"4294967295\" firstPageNumber=\"-2147483649\"/></worksheet>",
  )
  assert_eq(
    (setup.fit_width, setup.fit_height, setup.first_page),
    (16384, 16384, -1048576),
  )
}
