///|
test "XLSX print options match direct API through the all-format entrypoint" {
  let data = selection_xlsx_package()
  for views in ["sheet", "print", "both"] {
    let params : Map[String, String] = {
      "views": views, "paper": "A4", "pages": "2,1", "name": "sample.xlsx",
    }
    let direct = @xlsx.convert_plain_no_fonts(
      data, views~, paper="A4", pages="2,1", file_name="sample.xlsx",
    )
    assert_eq(convert(data, format="xlsx", params~).bdf, direct.bdf)
  }
  let message = try {
    ignore(convert(data, format="xlsx", params={ "views": "invalid" }))
    ""
  } catch { AllFailure(message) => message }
  assert_eq(message, "xlsx: views \"invalid\": want sheet, print or both")
}
