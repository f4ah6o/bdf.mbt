///|
test "XLSX selection defaults, hidden sheets, ranges, order and duplicates" {
  let sheets : Array[XlsxSheetRef] = [
    { name: "Visible", part: "a", chart: false, hidden: false, index: 0, },
    { name: "Hidden", part: "b", chart: false, hidden: true, index: 1, },
    { name: "Chart", part: "c", chart: true, hidden: false, index: 2, },
  ]
  assert_eq(xlsx_selected_sheets(sheets, "", false).map(s => s.name), [
    "Visible", "Chart",
  ])
  assert_eq(xlsx_selected_sheets(sheets, " , ", true).length(), 3)
  assert_eq(xlsx_selected_sheets(sheets, "2-", false).map(s => s.name), [
    "Hidden", "Chart",
  ])
  assert_eq(xlsx_selected_sheets(sheets, "3,1,1", false).map(s => s.index), [
    2, 0, 0,
  ])
  for spec in ["0", "2-1", "bad", "4", "1-4", "9999999999999999999"] {
    assert_true(
      try {
        ignore(xlsx_selected_sheets(sheets, spec, false))
        false
      } catch {
        _ => true
      },
    )
  }
}
