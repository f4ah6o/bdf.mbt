///|
fn sheet_value_test_state(values : Array[@render.CellValue]) -> SheetCellData {
  let tiles : Array[@core.Tile] = []
  let cells : Map[String, Array[@render.CellValue]] = Map([])
  for x, value in values {
    tiles.push({ x, y: 0, object: x.to_string(), })
    cells[sheet_tile_key(x, 0)] = [value]
  }
  let view : @core.View = {
    id: "sheet",
    kind: "sheet",
    title: "",
    direction: "",
    continuous_gap: None,
    text_index: None,
    pages: [],
    tile_size: 100.0,
    tiles,
    tiles_ref: None,
    cols: [],
    rows: [],
    frozen_cols: 0,
    frozen_rows: 0,
    gridlines: true,
    play: None,
  }
  { view, tiles, cells, }
}

///|
fn sheet_value_test_cell(text : String, complete : Bool) -> @render.CellValue {
  { cell: { row: 0, col: 0, rows: 1, cols: 2, text, scope: None, }, complete, }
}

///|
test "sheet complete values supersede tile fragments without duplication" {
  let exact = "\uFEFFfirst\tfield\r\nsecond line"
  for
    values in [
      [
        sheet_value_test_cell("fragment", false),
        sheet_value_test_cell(exact, true),
        sheet_value_test_cell(exact, true),
      ],
      [
        sheet_value_test_cell(exact, true),
        sheet_value_test_cell("fragment", false),
        sheet_value_test_cell(exact, true),
      ],
    ] {
    let cells = sheet_all_cells(sheet_value_test_state(values))
    assert_eq(cells.length(), 1)
    assert_eq(cells[0].text, exact)
    assert_eq(cells[0].cols, 2)
  }
}

///|
test "sheet authoritative empty values replace legacy text" {
  let cells = sheet_all_cells(
    sheet_value_test_state([
      sheet_value_test_cell("must disappear", false),
      sheet_value_test_cell("", true),
      sheet_value_test_cell("must also disappear", false),
    ]),
  )
  assert_eq(cells[0].text, "")
}

///|
test "sheet legacy fragments still concatenate and complete conflicts keep first" {
  let legacy = sheet_all_cells(
    sheet_value_test_state([
      sheet_value_test_cell("first", false),
      sheet_value_test_cell("", false),
      sheet_value_test_cell("second", false),
    ]),
  )
  assert_eq(legacy[0].text, "first second")
  let conflict = sheet_all_cells(
    sheet_value_test_state([
      sheet_value_test_cell("first", true),
      sheet_value_test_cell("second", true),
    ]),
  )
  assert_eq(conflict[0].text, "first")
}
