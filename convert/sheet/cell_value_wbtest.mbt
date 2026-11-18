///|
test "grid copy retains full values before wrapping and display truncation" {
  let values = ["line\r\nbreak", "tab\there", "\ufeff<&>\"", "long word ".repeat(250)]
  let grid = draw_grid_no_fonts([values.map(text => { text, number: false })])
  let seen : Map[Int32, String] = {}
  for tile in grid.tiles {
    let content = @render.extract_text(@core.decode_object_resources(tile.object), _ => None)
    for cell in @render.table_cells(content) {
      seen[cell.col] = cell.text
    }
  }
  for i, value in values { assert_eq(seen.get(i), Some(value)) }
}

///|
test "sized XLSX grid preserves formatted text but excludes hidden values" {
  let geometry : GridGeometry = {
    columns: [{ count: 3, size: 80.0F }],
    rows: [{ count: 1, size: 40.0F }], frozen_rows: 0,
  }
  let rows : Array[SizedGridRow] = [{ index: 0, cells: [
    { column: 0, cell: { text: "$1,234.00\nvalue", number: true }, center: false, visible: true, occupied: true, color: 0x000000ffU },
    { column: 1, cell: { text: "hidden format", number: false }, center: false, visible: true, occupied: true, color: 0x000000ffU },
    { column: 2, cell: { text: "not visible", number: false }, center: false, visible: false, occupied: true, color: 0x000000ffU },
  ] }]
  let grid = draw_sized_grid_no_fonts(rows, geometry, [{ count: 16384, size: 80.0F }], "", "", hidden_values=Map([(0, Map([(1, true)]))]))
  let values : Map[Int32, String] = {}
  for tile in grid.tiles {
    let content = @render.extract_text(@core.decode_object_resources(tile.object), _ => None)
    for cell in @render.table_cells(content) { values[cell.col] = cell.text }
  }
  assert_eq(values.get(0), Some("$1,234.00\nvalue"))
  assert_true(values.get(1) is None || values.get(1) == Some(""))
  assert_eq(values.get(2), None)
}
