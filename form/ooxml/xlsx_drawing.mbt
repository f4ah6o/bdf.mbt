///|
priv struct DrawingRun {
  start : Int32
  end : Int32
  prefix : String
  suffix : String
  text : String
}

///|
priv struct DrawingParagraph {
  shape : String
  runs : Array[DrawingRun]
}

///|
fn drawing_name(
  name : @xml.XmlName,
  uri_path : String,
  local_name : String,
) -> Bool {
  name.local_name == local_name &&
  (
    name.namespace_uri == Some("http://schemas.openxmlformats.org/" + uri_path) ||
    name.namespace_uri ==
    Some("http://purl.oclc.org/ooxml/" + uri_path.replace(old="2006/", new=""))
  )
}

///|
fn xlsx_drawing_relationship(kind : String, external : Bool) -> Bool {
  !external && kind.has_suffix("/drawing")
}

///|
fn xlsx_drawing_targets(
  book : @xlsx.XlsxWorkbook,
  sheet : @xlsx.XlsxSheetRef,
) -> Array[String] {
  if sheet.chart ||
    !book.ooxml_package
    .relationships(sheet.part)
    .any(fn(rel) { xlsx_drawing_relationship(rel.kind, rel.external) }) {
    return []
  }
  let bytes = book.ooxml_package.read(sheet.part) catch { _ => return [] }
  let reader = @xml.NamespaceReader::from_string(@utf8.decode_lossy(bytes[:]))
  let targets : Array[String] = []
  let mut depth = 0
  while true {
    let event = reader.read_event() catch { _ => return targets }
    match event.kind {
      Start(element) | Empty(element) => {
        if depth == 1 &&
          drawing_name(element.name, "spreadsheetml/2006/main", "drawing") {
          for attr in element.attributes {
            if drawing_name(
                attr.name,
                "officeDocument/2006/relationships",
                "id",
              ) &&
              book.ooxml_package.target(sheet.part, attr.value) is Some(rel) &&
              xlsx_drawing_relationship(rel.kind, rel.external) &&
              book.ooxml_package.has(rel.target) &&
              !targets.contains(rel.target) {
              targets.push(rel.target)
            }
          }
        }
        if event.kind is Start(_) {
          depth += 1
        }
      }
      End(_) => depth -= 1
      Eof => break
      _ => ()
    }
  }
  targets
}

///|
fn xlsx_drawing_paragraphs(
  xml : String,
) -> Array[DrawingParagraph] raise OoxmlError {
  let out : Array[DrawingParagraph] = []
  // A delimiter can be split across runs or written as character references.
  if !xml.contains("{") && !xml.contains("｛") && !xml.contains("&#") {
    return out
  }
  let reader = @xml.NamespaceReader::from_string(xml)
  let sheet_drawing = "drawingml/2006/spreadsheetDrawing"
  let drawing = "drawingml/2006/main"
  let mut depth = 0
  let mut shape_depth = -1
  let mut body_depth = -1
  let mut paragraph_depth = -1
  let mut run_depth = -1
  let mut text_depth = -1
  let mut shape = ""
  let mut runs : Array[DrawingRun] = []
  let mut run_start = 0
  let mut text_start = 0
  let mut text_end = 0
  let text = StringBuilder()
  while true {
    let event = reader.read_event() catch {
      _ => raise OoxmlError("the drawing XML cannot be read")
    }
    match event.kind {
      Start(element) | Empty(element) => {
        let name = element.name
        if drawing_name(name, sheet_drawing, "sp") && event.kind is Start(_) {
          shape_depth = depth
          shape = "shape"
        } else if shape_depth >= 0 &&
          depth == shape_depth + 2 &&
          drawing_name(name, sheet_drawing, "cNvPr") {
          for attr in element.attributes {
            if attr.name.local_name == "name" && attr.value != "" {
              shape = attr.value
            }
          }
        } else if shape_depth >= 0 &&
          depth == shape_depth + 1 &&
          drawing_name(name, sheet_drawing, "txBody") &&
          event.kind is Start(_) {
          body_depth = depth
        } else if body_depth >= 0 &&
          depth == body_depth + 1 &&
          drawing_name(name, drawing, "p") &&
          event.kind is Start(_) {
          paragraph_depth = depth
          runs = []
        } else if paragraph_depth >= 0 &&
          depth == paragraph_depth + 1 &&
          drawing_name(name, drawing, "r") &&
          event.kind is Start(_) {
          run_depth = depth
          run_start = event.span.start.offset
          text_start = -1
          text.reset()
        } else if run_depth >= 0 &&
          depth == run_depth + 1 &&
          drawing_name(name, drawing, "t") &&
          event.kind is Start(_) {
          text_depth = depth
          text_start = event.span.end.offset
        }
        if event.kind is Start(_) {
          depth += 1
        }
      }
      End(_) => {
        depth -= 1
        if depth == text_depth {
          text_end = event.span.start.offset
          text_depth = -1
        } else if depth == run_depth {
          let end = event.span.end.offset
          if text_start >= 0 {
            runs.push({
              start: run_start,
              end,
              prefix: xml[run_start:text_start].to_owned(),
              suffix: xml[text_end:end].to_owned(),
              text: text.to_string(),
            })
          }
          run_depth = -1
        } else if depth == paragraph_depth {
          if !runs.is_empty() {
            out.push({ shape, runs, })
          }
          paragraph_depth = -1
        } else if depth == body_depth {
          body_depth = -1
        } else if depth == shape_depth {
          shape_depth = -1
        }
      }
      Text(value) | CData(value) =>
        if text_depth >= 0 {
          text.write_string(value)
        }
      Eof => break
      _ => ()
    }
  }
  out
}

///|
fn drawing_paragraph_tags(
  paragraph : DrawingParagraph,
) -> (Bytes, Array[@tag.TagToken]) raise OoxmlError {
  let plain = StringBuilder()
  for run in paragraph.runs {
    plain.write_string(run.text)
  }
  let text = plain.to_string()
  let tokens = if @tag.has(text) {
    @tag.parse_with_comments(text) catch {
      @tag.TagError(message, _) => raise OoxmlError(message)
    }
  } else {
    []
  }
  for token in tokens {
    if token.mode == @tag.MODE_SLOTS {
      raise OoxmlError("slots sections are not supported in shape text")
    }
  }
  (@utf8.encode(text), tokens)
}

///|
/// Emit complete runs for literal fragments and values. Control tags can then
/// omit or repeat their fragments without cutting through DrawingML elements.
fn drawing_render_paragraph(
  xml : String,
  runs : Array[DrawingRun],
  plain : Bytes,
  tags : Array[@tag.TagToken],
  values : Json,
  strict : Bool,
  warnings : Array[String],
) -> String raise OoxmlError {
  let tokens : Array[Tok] = []
  let mut run_index = 0
  let mut run_start = 0
  let mut run_end = @utf8.encode(runs[0].text).length()
  let advance = fn(offset : Int32) {
    while run_end <= offset && run_index + 1 < runs.length() {
      let previous = runs[run_index]
      if run_start == run_end {
        tokens.push(TText(xml[previous.start:previous.end].to_owned()))
      }
      run_index += 1
      let run = runs[run_index]
      if previous.end < run.start {
        tokens.push(TText(xml[previous.end:run.start].to_owned()))
      }
      run_start = run_end
      run_end += @utf8.encode(run.text).length()
    }
  }
  for token in tags {
    advance(token.pos)
    let run = runs[run_index]
    match token.kind {
      @tag.TagKind::Text => {
        if token.text == "" {
          continue
        }
        // The parser removes the escape before an authored opening delimiter.
        let escaped = token.end - token.pos != @utf8.encode(token.text).length()
        let mut pos = token.pos
        while pos < token.end {
          advance(pos)
          let piece = runs[run_index]
          let end = @cmp.minimum(run_end, token.end)
          let literal = if escaped {
            let bytes : Array[Byte] = []
            for i in pos..<end {
              if plain[i] == b'\\' &&
                (
                  @utf8.decode_lossy(
                    plain[i + 1:@cmp.minimum(i + 3, token.end)],
                  ) ==
                  "{{" ||
                  (
                    i + 7 <= token.end &&
                    @utf8.decode_lossy(plain[i + 1:i + 7]) == "｛｛"
                  )
                ) {
                continue
              }
              bytes.push(plain[i])
            }
            @utf8.decode_lossy(Bytes::from_array(bytes)[:])
          } else {
            @utf8.decode_lossy(plain[pos:end])
          }
          if literal != "" {
            tokens.push(
              TText(piece.prefix + xml_escape(literal) + piece.suffix),
            )
          }
          pos = end
        }
      }
      _ => {
        let tag : TagTok = {
          token,
          raw: @utf8.decode_lossy(plain[token.pos:token.end]),
          wrapper: Some((run.prefix, run.suffix)),
        }
        tokens.push(
          match token.kind {
            @tag.TagKind::Open | @tag.TagKind::Inverted => TOpen(tag)
            @tag.TagKind::Close => TClose(tag)
            _ => TValue(tag)
          },
        )
      }
    }
  }
  advance(plain.length())
  let last = runs[runs.length() - 1]
  if run_start == run_end {
    tokens.push(TText(xml[last.start:last.end].to_owned()))
  }
  let layout : Layout = {
    kind: 0,
    blocks: [],
    rows: [],
    row_of: [],
    cell_of: [],
    block_of_tok: Array::make(tokens.length(), 0),
    container_of_tok: Array::make(tokens.length(), -1),
  }
  let (sections, starts_at) = ooxml_sections(tokens, layout, strict, warnings)
  let ctx = {
    tokens,
    _layout: layout,
    sections,
    starts_at,
    strict,
    sections_on: true,
    warnings,
  }
  let out = StringBuilder()
  ooxml_render_range(
    ctx,
    0,
    tokens.length() - 1,
    @tag.Scope::new(values),
    -1,
    out,
  )
  out.to_string()
}

///|
fn fill_xlsx_drawing(
  xml : String,
  sheet : String,
  values : Json,
  strict : Bool,
  warnings : Array[String],
) -> String raise OoxmlError {
  let out = StringBuilder()
  let mut offset = 0
  for paragraph in xlsx_drawing_paragraphs(xml) {
    let at = sheet + "!" + paragraph.shape
    let (plain, tags) = drawing_paragraph_tags(paragraph) catch {
      OoxmlError(message) => raise OoxmlError(at + ": " + message)
    }
    if tags.is_empty() {
      continue
    }
    let local_warnings : Array[String] = []
    let replacement = drawing_render_paragraph(
      xml,
      paragraph.runs,
      plain,
      tags,
      values,
      strict,
      local_warnings,
    ) catch {
      OoxmlError(message) => raise OoxmlError(at + ": " + message)
    }
    for warning in local_warnings {
      warnings.push(at + ": " + warning)
    }
    let runs = paragraph.runs
    out.write_stringview(xml[offset:runs[0].start])
    out.write_string(replacement)
    offset = runs[runs.length() - 1].end
  }
  out.write_stringview(xml[offset:])
  out.to_string()
}

///|
/// Fields in DrawingML shape text, with the worksheet and shape as locations.
pub fn inspect_xlsx_drawings(
  book : @xlsx.XlsxWorkbook,
  sheet : @xlsx.XlsxSheetRef,
) -> Array[@tag.Field] raise OoxmlError {
  let fields : Array[@tag.Field] = []
  for target in xlsx_drawing_targets(book, sheet) {
    let bytes = book.ooxml_package.read(target) catch {
      _ => raise OoxmlError(sheet.name + ": cannot read " + target)
    }
    let paragraphs = xlsx_drawing_paragraphs(@utf8.decode_lossy(bytes[:])) catch {
      OoxmlError(message) =>
        raise OoxmlError(sheet.name + ": " + target + ": " + message)
    }
    for paragraph in paragraphs {
      let at = sheet.name + "!" + paragraph.shape
      let (_, tags) = drawing_paragraph_tags(paragraph) catch {
        OoxmlError(message) => raise OoxmlError(at + ": " + message)
      }
      let current = @tag.fields_at(tags, tags.map(fn(_) { at })) catch {
        @tag.TagError(message, _) => raise OoxmlError(at + ": " + message)
      }
      fields.append(current)
    }
  }
  fields
}

///|
// A drawing relationship can use any valid package path. Keep inactive
// drawing parts out of the generic OOXML filler as well as the shape filler.
fn xlsx_drawings_by_part(data : Bytes) -> Map[String, String?] {
  let drawings : Map[String, String?] = Map([])
  let book = @xlsx.read_xlsx_workbook(data) catch { _ => return drawings }
  for sheet in book.sheets {
    for rel in book.ooxml_package.relationships(sheet.part) {
      if xlsx_drawing_relationship(rel.kind, rel.external) &&
        !drawings.contains(rel.target) {
        drawings[rel.target] = None
      }
    }
    for target in xlsx_drawing_targets(book, sheet) {
      if drawings.get(target) is (None | Some(None)) {
        drawings[target] = Some(sheet.name)
      }
    }
  }
  drawings
}
