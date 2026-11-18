///|
// Explicit selection includes hidden sheets and preserves workbook indices.
fn xlsx_selected_sheets(
  sheets : Array[XlsxSheetRef],
  pages : String,
  include_hidden : Bool,
) -> Array[XlsxSheetRef] raise {
  // Workbook references can omit unresolved relationships. Number the resolved
  // sheets exactly as the conversion loop and upstream do.
  let numbered : Array[XlsxSheetRef] = []
  for index, sheet in sheets {
    numbered.push({ ..sheet, index, })
  }
  let sheets = numbered
  let spans = @convert.parse_pages(pages) catch {
    @convert.InvalidInput(message) => raise InvalidXlsxInput("xlsx: " + message)
    error => raise error
  }
  match @convert.page_numbers(spans, sheets.length().to_int64()) {
    None => sheets.filter(sheet => include_hidden || !sheet.hidden)
    Some(numbers) => {
      let selected : Array[XlsxSheetRef] = []
      for number in numbers {
        if number < 1L || number > sheets.length().to_int64() {
          raise InvalidXlsxInput(
            "xlsx: sheet \{number} out of range (1-\{sheets.length()})",
          )
        }
        selected.push(sheets[number.to_int() - 1])
      }
      selected
    }
  }
}
