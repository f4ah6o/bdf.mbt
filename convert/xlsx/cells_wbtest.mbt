///|
test "sorted_rows copies cell arrays even when rows are already sorted" {
  let original_cell : XlsxCell = {
    column: 0,
    style: 0,
    kind: 1,
    number: 42.0,
    text: "",
  }
  let sheet : XlsxSheetCells = {
    rows: [
      {
        index: 0,
        height: -1.0,
        custom_height: false,
        hidden: false,
        style: -1,
        cells: [original_cell],
      },
      {
        index: 2,
        height: 18.0,
        custom_height: true,
        hidden: false,
        style: 1,
        cells: [
          { column: 1, style: 0, kind: 2, number: 0.0, text: "b" },
          { column: 3, style: 0, kind: 2, number: 0.0, text: "d" },
        ],
      },
    ],
    missing_formula_values: 0,
  }
  let sorted = sheet.sorted_rows()
  assert_eq(sorted.length(), 2)
  sorted[0].cells.push({
    column: 5,
    style: 0,
    kind: 1,
    number: 99.0,
    text: "",
  })
  sorted[1].cells[0] = { column: 1, style: 0, kind: 2, number: 0.0, text: "x" }
  assert_eq(sheet.rows[0].cells.length(), 1)
  assert_eq(sheet.rows[0].cells[0].number, 42.0)
  assert_eq(sheet.rows[1].cells[0].text, "b")
}
