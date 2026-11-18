// Print semantics ported from shibukawa/bdf a5e4d7a (MIT), converter/xlsx/print.go.

///|
// XLSX-local print configuration, in points; not the sheet-view geometry.
#derive(Debug)
struct XlsxPrintSetup {
  mut paper : Int32
  mut paper_width : Double
  mut paper_height : Double
  mut landscape : Bool
  mut scale : Double
  mut fit : Bool
  mut fit_width : Int32
  mut fit_height : Int32
  mut first_page : Int32
  mut use_first_page : Bool
  mut over_then_down : Bool
  mut margins : Array[Double]
  mut gridlines : Bool
  mut headings : Bool
  mut horizontal_center : Bool
  mut vertical_center : Bool
  row_breaks : Array[Int32]
  column_breaks : Array[Int32]
  mut has_setup : Bool
}

///|
fn xlsx_print_setup_new() -> XlsxPrintSetup {
  {
    paper: 0,
    paper_width: 0,
    paper_height: 0,
    landscape: false,
    scale: 0,
    fit: false,
    fit_width: 0,
    fit_height: 0,
    first_page: 0,
    use_first_page: false,
    over_then_down: false,
    margins: [50.4, 50.4, 54, 54, 21.6, 21.6],
    gridlines: false,
    headings: false,
    horizontal_center: false,
    vertical_center: false,
    row_breaks: [],
    column_breaks: [],
    has_setup: false,
  }
}

///|
fn xlsx_print_measure(text : String) -> Double {
  let text = xlsx_trim(text)
  for
    (suffix, factor) in [
      ("mm", 72.0 / 25.4),
      ("cm", 72.0 / 2.54),
      ("in", 72.0),
      ("pt", 1.0),
      ("pc", 12.0),
      ("pi", 12.0),
    ] {
    if text.has_suffix(suffix) {
      let value = @string.parse_double(
        text.substring(start=0, end=text.length() - suffix.length()),
      ) catch {
        _ => return 0.0
      }
      return if value.is_nan() || value.is_inf() || value <= 0 {
        0.0
      } else {
        value * factor
      }
    }
  }
  0.0
}

///|
fn xlsx_read_print_setup(text : String) -> XlsxPrintSetup raise {
  if text.contains("<!ENTITY") {
    raise InvalidXlsxInput("xlsx: the part declares entities")
  }
  let result = xlsx_print_setup_new()
  let reader = @xml.NamespaceReader::from_string(text)
  let mut depth = 0
  let mut parent = ""
  while true {
    let event = reader.read_event()
    match event.kind {
      Start(element) | Empty(element) => {
        let name = element.name.local_name
        if depth == 1 {
          parent = name
          match name {
            "pageMargins" =>
              result.margins = [
                ("left", 0.7),
                ("right", 0.7),
                ("top", 0.75),
                ("bottom", 0.75),
                ("header", 0.3),
                ("footer", 0.3),
              ].map(fn(pair) {
                let (key, default) = pair
                let value = xlsx_float_or(element, key, default)
                Double::min(
                  if value.is_nan() || value.is_inf() || value < 0 {
                    default
                  } else {
                    value
                  },
                  100.0,
                ) *
                72.0
              })
            "pageSetup" => {
              result.paper = xlsx_node_int(element, "paperSize", 0)
              result.paper_width = xlsx_print_measure(
                xlsx_attr(element, "paperWidth", ""),
              )
              result.paper_height = xlsx_print_measure(
                xlsx_attr(element, "paperHeight", ""),
              )
              result.landscape = xlsx_attr(element, "orientation", "") ==
                "landscape"
              let scale = xlsx_float_or(element, "scale", 0)
              if scale > 0 && !scale.is_inf() {
                result.scale = scale
              }
              result.fit_width = xlsx_print_clamped_int(
                element, "fitToWidth", 1L, 0L, 16384L,
              )
              result.fit_height = xlsx_print_clamped_int(
                element, "fitToHeight", 1L, 0L, 16384L,
              )
              result.first_page = xlsx_print_clamped_int(
                element, "firstPageNumber", 1L, -1048576L, 1048576L,
              )
              result.use_first_page = xlsx_bool_or(
                element, "useFirstPageNumber", false,
              )
              result.over_then_down = xlsx_attr(element, "pageOrder", "") ==
                "overThenDown"
              result.has_setup = true
            }
            "printOptions" => {
              result.gridlines = xlsx_bool_or(element, "gridLines", false) &&
                xlsx_bool_or(element, "gridLinesSet", true)
              result.headings = xlsx_bool_or(element, "headings", false)
              result.horizontal_center = xlsx_bool_or(
                element, "horizontalCentered", false,
              )
              result.vertical_center = xlsx_bool_or(
                element, "verticalCentered", false,
              )
            }
            _ => ()
          }
        } else if depth == 2 {
          if parent == "sheetPr" && name == "pageSetUpPr" {
            result.fit = xlsx_bool_or(element, "fitToPage", false)
          } else if (parent == "rowBreaks" || parent == "colBreaks") &&
            name == "brk" {
            let id = xlsx_node_int(element, "id", 0)
            let limit = if parent == "rowBreaks" { 1048576 } else { 16384 }
            if id > 0 && id < limit && xlsx_bool_or(element, "man", false) {
              if parent == "rowBreaks" {
                result.row_breaks.push(id)
              } else {
                result.column_breaks.push(id)
              }
            }
          }
        }
        if event.kind is Start(_) {
          depth += 1
        }
      }
      End(_) => depth -= 1
      Eof => {
        if depth != 0 {
          raise InvalidXlsxInput("xlsx: unexpected EOF")
        }
        break
      }
      _ => ()
    }
  }
  result.row_breaks.sort()
  result.column_breaks.sort()
  result
}

///|
// Clamp the parsed 64-bit OOXML value before narrowing to the plan's indices.
fn xlsx_print_clamped_int(
  element : @xml.NamespaceElement,
  name : String,
  default : Int64,
  low : Int64,
  high : Int64,
) -> Int32 {
  let text = xlsx_trim(xlsx_attr(element, name, ""))
  let value = match xlsx_int(text) {
    Some(value) => value
    None => {
      let number = @string.parse_double(text) catch {
        _ => return default.to_int()
      }
      if number.is_nan() || number.is_inf() {
        return default.to_int()
      }
      // The upstream attribute reader also accepts finite decimal/exponent forms.
      Double::min(Double::max(number, low.to_double()), high.to_double()).to_int64()
    }
  }
  Int64::min(Int64::max(value, low), high).to_int()
}
