///|
fn xlsx_text_element(reader : @xml.NamespaceReader) -> String raise {
  let text = StringBuilder()
  let mut depth = 1
  while depth > 0 {
    let event = reader.read_event()
    match event.kind {
      Start(_) => depth += 1
      End(_) => depth -= 1
      Text(value) | CData(value) => if depth == 1 { text.write_string(value) }
      Eof => raise InvalidXlsxInput("xlsx: unexpected EOF")
      _ => ()
    }
  }
  text.to_string()
}

///|
priv struct XlsxPlainRun {
  text : String
  font : XlsxFont?
  segments : Array[XlsxRunSegment]
}

///|
priv struct XlsxRunSegment {
  text : String
  font : XlsxFont?
}

///|
fn xlsx_rich_text(reader : @xml.NamespaceReader) -> String raise {
  let (plain, _) = xlsx_rich_text_info(reader)
  plain
}

///|
// Keep the plain value for formulas and data extraction, and the run-only
// text for drawing when the source contains multiple runs.
fn xlsx_rich_text_info(
  reader : @xml.NamespaceReader,
  plain_error~ : Ref[String?]? = None,
) -> (String, XlsxPlainRun?) raise {
  let mut single_plain : String? = None
  let mut out : StringBuilder? = None
  let mut runs : StringBuilder? = None
  let mut depth = 1
  let mut run_depth = -1
  let mut run_count = 0
  let mut run_font : XlsxFont? = None
  let mut run_props_seen = false
  let mut run_text_seen = false
  let mut run_text : StringBuilder? = None
  let segments : Array[XlsxRunSegment] = []
  let mut has_font = false
  while depth > 0 {
    let event = reader.read_event()
    match event.kind {
      Start(element) | Empty(element) => {
        let name = element.name.local_name
        if name == "r" && depth == 1 {
          if event.kind is Start(_) {
            run_depth = 2
            run_count += 1
            run_font = None
            run_props_seen = false
            run_text_seen = false
            run_text = Some(StringBuilder())
            if runs is None {
              runs = Some(StringBuilder())
            }
          } else if plain_error is Some(err) && err.val is None {
            err.val = Some("xlsx: plain conversion does not support rich text")
          }
        }
        if name == "rPr" && depth == run_depth {
          let font = { ..xlsx_default_font(), name: "", size: 0.0, }
          if event.kind is Start(_) {
            xlsx_read_run_font(
              reader,
              font,
              plain_error=if !run_props_seen { plain_error } else { None },
            )
          }
          if !run_props_seen {
            run_font = Some(font)
            has_font = true
          }
          run_props_seen = true
        } else if name == "t" && (depth == 1 || depth == run_depth) {
          let text = if event.kind is Start(_) {
            xlsx_text_element(reader)
          } else {
            ""
          }
          let text = xlsx_decode_string(text)
          if depth != run_depth || !run_text_seen {
            match out {
              Some(buf) => buf.write_string(text)
              None =>
                match single_plain {
                  None => single_plain = Some(text)
                  Some(prev) => {
                    let buf = StringBuilder()
                    buf.write_string(prev)
                    buf.write_string(text)
                    out = Some(buf)
                  }
                }
            }
            if depth == run_depth {
              if runs is Some(r) {
                r.write_string(text)
              }
              if run_text is Some(rt) {
                rt.write_string(text)
              }
            }
          }
          if depth == run_depth {
            run_text_seen = true
          }
        } else if event.kind is Start(_) {
          depth += 1
        }
      }
      End(_) => {
        depth -= 1
        if depth < run_depth {
          if !run_text_seen && plain_error is Some(err) && err.val is None {
            err.val = Some("xlsx: plain conversion does not support rich text")
          }
          segments.push({
            text: match run_text {
              Some(rt) => rt.to_string()
              None => ""
            },
            font: run_font,
          })
          run_depth = -1
        }
      }
      Eof => raise InvalidXlsxInput("xlsx: unexpected EOF")
      _ => ()
    }
  }
  let plain = match out {
    Some(buf) => buf.to_string()
    None => single_plain.unwrap_or("")
  }
  (
    plain,
    if run_count > 1 || has_font {
      Some({
        text: match runs {
          Some(r) => r.to_string()
          None => ""
        },
        font: if run_count == 1 {
          segments[0].font
        } else {
          None
        },
        segments: if run_count > 1 && has_font {
          segments
        } else {
          []
        },
      })
    } else {
      None
    },
  )
}

///|
fn xlsx_read_run_font(
  reader : @xml.NamespaceReader,
  font : XlsxFont,
  plain_error~ : Ref[String?]? = None,
) -> Unit raise {
  let mut depth = 1
  // Upstream reads the first rFont and sz child from the run properties.
  let mut font_seen = false
  let mut size_seen = false
  while depth > 0 {
    let event = reader.read_event()
    match event.kind {
      Start(element) | Empty(element) => {
        if depth == 1 && element.name.local_name != "name" {
          let name = element.name.local_name
          if name == "rFont" {
            if !font_seen {
              font.apply(element)
            }
            font_seen = true
          } else if name == "sz" {
            if !size_seen {
              let raw = xlsx_trim(xlsx_attr(element, "val", ""))
              if plain_error is Some(err) && err.val is None {
                let lower = raw.to_lower()
                let parsed = @string.parse_double(lower) catch { _ => 0.0 }
                if parsed.is_inf() ||
                  parsed >= 1000000.0 ||
                  lower.has_prefix("0x") ||
                  lower.has_prefix("+0x") ||
                  lower.has_prefix("-0x") {
                  err.val = Some(
                    "xlsx: plain conversion does not support rich text with this run font size",
                  )
                }
              }
              let size = @string.parse_double(raw) catch { _ => 0.0 }
              if size > 0.0 {
                font.size = size
              }
            }
            size_seen = true
          } else {
            font.apply(element)
          }
        }
        if event.kind is Start(_) {
          depth += 1
        }
      }
      End(_) => depth -= 1
      Eof => raise InvalidXlsxInput("xlsx: unexpected EOF")
      _ => ()
    }
  }
}

///|
fn XlsxWorkbook::xlsx_shared_run_texts(
  self : XlsxWorkbook,
) -> Array[XlsxPlainRun?] {
  let rel = match
    self.ooxml_package.relationship_of_type(self.part, "/sharedStrings") {
    Some(rel) => rel
    None => return []
  }
  let bytes = self.ooxml_package.read(rel.target) catch { _ => return [] }
  let text = @utf8.decode_lossy(bytes[:], ignore_bom=true)
  let reader = @xml.NamespaceReader::from_string(text)
  let result : Array[XlsxPlainRun?] = []
  let mut depth = 0
  while true {
    let event = reader.read_event() catch { _ => return [] }
    match event.kind {
      Start(element) | Empty(element) =>
        if depth == 1 && element.name.local_name == "si" {
          if event.kind is Start(_) {
            let (_, run) = xlsx_rich_text_info(reader) catch { _ => return [] }
            result.push(run)
          } else {
            result.push(None)
          }
        } else if event.kind is Start(_) {
          depth += 1
        }
      End(_) => {
        depth -= 1
        if depth == 0 {
          break
        }
      }
      Eof => if depth == 0 { break } else { return [] }
      _ => ()
    }
  }
  result
}

///|
/// Load the workbook's shared strings as displayed text.
/// A missing or invalid string table is treated as empty, as in upstream.
pub fn XlsxWorkbook::shared_strings(self : XlsxWorkbook) -> Array[String] {
  self.load_shared_strings().copy()
}

///|
fn XlsxWorkbook::load_shared_strings(self : XlsxWorkbook) -> Array[String] {
  if self.cached_shared_strings is Some(strings) {
    return strings
  }
  let strings = self.parse_shared_strings()
  self.cached_shared_strings = Some(strings)
  strings
}

///|
fn XlsxWorkbook::parse_shared_strings(self : XlsxWorkbook) -> Array[String] {
  let rel = match
    self.ooxml_package.relationship_of_type(self.part, "/sharedStrings") {
    Some(rel) => rel
    None => return []
  }
  let data = self.ooxml_package.read(rel.target) catch { _ => return [] }
  let text = @utf8.decode_lossy(data[:], ignore_bom=true)
  if text.contains("<!ENTITY") {
    return []
  }
  let reader = @xml.NamespaceReader::from_string(text)
  let result : Array[String] = []
  let mut depth = 0
  while true {
    let event = reader.read_event() catch { _ => return [] }
    match event.kind {
      Start(element) | Empty(element) =>
        if depth == 1 && element.name.local_name == "si" {
          if event.kind is Start(_) {
            result.push(xlsx_rich_text(reader) catch { _ => return [] })
          } else {
            result.push("")
          }
        } else if event.kind is Start(_) {
          depth += 1
        } else if depth == 0 {
          return result
        }
      End(_) => {
        depth -= 1
        if depth == 0 {
          return result
        }
      }
      Eof => return result
      _ => ()
    }
  }
  result
}
