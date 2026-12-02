// Print semantics ported from shibukawa/bdf a5e4d7a (MIT), converter/xlsx/print.go.
///|
fn xlsx_print_split_refs(text : String) -> Array[String] {
  let result : Array[String] = []
  let current = StringBuilder()
  let mut quoted = false
  for c in text {
    if c == '\'' {
      quoted = !quoted
    }
    if c == ',' && !quoted {
      let reference = xlsx_trim(current.to_string())
      if reference != "" {
        result.push(reference)
      }
      current.reset()
    } else if c == '!' && !quoted {
      current.reset()
    } else {
      current.write_char(c)
    }
  }
  let reference = xlsx_trim(current.to_string())
  if reference != "" {
    result.push(reference)
  }
  result
}

///|
fn xlsx_print_names_new() -> XlsxPrintNames {
  {
    areas: [],
    title_rows: None,
    title_columns: None,
    title_scope: None,
    keep_rows: [],
  }
}

///|
fn xlsx_read_print_names(text : String) -> Map[Int32, XlsxPrintNames] raise {
  if text.contains("<!ENTITY") {
    raise InvalidXlsxInput("xlsx: the part declares entities")
  }
  let result : Map[Int32, XlsxPrintNames] = Map([])
  let reader = @xml.NamespaceReader::from_string(text)
  let content = StringBuilder()
  let mut name = ""
  let mut index = -1
  let mut depth = 0
  let mut names_depth = -1
  let mut capture_depth = -1
  let consume = fn() {
    if index < 0 {
      return
    }
    let previous = result.get(index).unwrap_or(xlsx_print_names_new())
    let mut title_rows = previous.title_rows
    let mut title_columns = previous.title_columns
    let mut title_scope = previous.title_scope
    for reference in xlsx_print_split_refs(content.to_string()) {
      match xlsx_parse_range(reference) {
        None => ()
        Some(rg) =>
          match name {
            "_xlnm.print_area" =>
              if previous.areas.length() < 256 {
                previous.areas.push(rg)
              }
            "_bdf.print_titlescope" => title_scope = Some(rg)
            "_bdf.print_keeptogether" =>
              if previous.keep_rows.length() < 256 {
                previous.keep_rows.push(
                  (rg.row_start.to_int(), rg.row_end.to_int()),
                )
              }
            "_xlnm.print_titles" =>
              if rg.column_start == 0 && rg.column_end == 16383 {
                title_rows = Some((rg.row_start.to_int(), rg.row_end.to_int()))
              } else if rg.row_start == 0L && rg.row_end == 1048575L {
                title_columns = Some((rg.column_start, rg.column_end))
              }
            _ => ()
          }
      }
    }
    result[index] = { ..previous, title_rows, title_columns, title_scope, }
  }
  while true {
    let event = reader.read_event()
    match event.kind {
      Start(element) | Empty(element) => {
        let tag_name = element.name.local_name
        if depth == 1 && tag_name == "definedNames" {
          names_depth = depth + 1
        } else if depth == names_depth && tag_name == "definedName" {
          name = xlsx_attr(element, "name", "").to_lower()
          index = @string.parse_int(
            xlsx_trim(xlsx_attr(element, "localSheetId", "")),
          ) catch {
            _ => -1
          }
          content.reset()
          capture_depth = depth + 1
          if event.kind is Empty(_) {
            consume()
            capture_depth = -1
          }
        }
        if event.kind is Start(_) {
          depth += 1
        }
      }
      Text(value) | CData(value) =>
        if depth == capture_depth {
          content.write_string(value)
        }
      End(_) => {
        if depth == capture_depth {
          consume()
          capture_depth = -1
        }
        if depth == names_depth {
          names_depth = -1
        }
        depth -= 1
      }
      Eof => {
        if depth != 0 {
          raise InvalidXlsxInput("xlsx: unexpected EOF")
        }
        break
      }
      _ => ()
    }
  }
  result
}
