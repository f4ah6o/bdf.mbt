///|
/// Layout result for an interactive pdfme template: background BDF (with
/// interactive slot content suppressed) plus exact pt coordinates for every
/// interactive field and table section.
pub(all) struct LayoutResult {
  bdf : Bytes
  pages : Array[(Double, Double)]
  slots : Array[@tag.FormSlot]
  sections : Array[@tag.SectionLayout]
  warnings : Array[String]
}

///|
fn pdfme_slot_kind(field : Json, typ : String) -> String {
  match typ {
    "multiline" => "multiline"
    "number" => "number"
    "date" => "date"
    "time" => "time"
    "dateTime" => "datetime"
    "checkbox" => "checkbox"
    "circleMark" => "circleMark"
    "radioGroup" => "radio"
    "select" => "select"
    "signature" => "signature"
    "seal" => "seal"
    "image" | "svg" =>
      if text_of(json_field(field, "input"), "") == "seal" {
        "seal"
      } else {
        "image"
      }
    _ =>
      if json_field(field, "multiline") is Some(Json::True) {
        "multiline"
      } else {
        "text"
      }
  }
}

///|
fn pdfme_table_row_count(data : Json, name : String) -> Int {
  match json_field(data, name) {
    Some(Json::Array(rows)) => rows.length()
    _ => 1
  }
}

///|
fn pdfme_table_layout(
  field : Json,
  data : Json,
  page_index : Int,
  slots : Array[@tag.FormSlot],
  sections : Array[@tag.SectionLayout],
  serial : Ref[Int],
) -> Json {
  let name = text_of(json_field(field, "name"), "")
  let pos = match json_field(field, "position") {
    Some(pos) => pos
    None => Json::null()
  }
  let x = mm_to_pt(number_of(json_field(pos, "x"), 0.0)).to_double()
  let y_top = mm_to_pt(number_of(json_field(pos, "y"), 0.0)).to_double()
  let width = mm_to_pt(number_of(json_field(field, "width"), 100.0)).to_double()
  let head = pdfme_strings(field, "head")
  let columns = if head.is_empty() { 1 } else { head.length() }
  let raw_widths = match json_field(field, "headWidthPercentages") {
    Some(Json::Array(values)) => values
    _ => []
  }
  let widths : Array[Double] = []
  let mut width_sum = 0.0
  for i in 0..<columns {
    let w = if i < raw_widths.length() {
      number_of(Some(raw_widths[i]), 0.0)
    } else {
      0.0
    }
    let v = if w > 0.0 { w } else { 100.0 / columns.to_double() }
    widths.push(v)
    width_sum += v
  }
  if width_sum <= 0.0 {
    width_sum = columns.to_double()
  }
  let edges : Array[Double] = [0.0]
  let mut edge = 0.0
  for value in widths {
    edge += width * value / width_sum
    edges.push(edge)
  }
  let raw_size = number_of(json_field(field, "fontSize"), 8.0)
  let font_size = if raw_size > 0.0 { raw_size } else { 8.0 }
  let raw_row_h = number_of(json_field(field, "rowHeight"), 6.0)
  let row_height = if raw_row_h > 0.0 { raw_row_h } else { 6.0 }
  let head_height = match json_field(field, "headStyles") {
    Some(Json::Object(styles)) => {
      let raw = number_of(styles.get("height"), row_height)
      if raw > 0.0 { raw } else { row_height }
    }
    _ => row_height
  }
  let show_head = match json_field(field, "showHead") {
    Some(Json::False) => false
    _ => true
  }
  let body_top = if show_head { y_top + head_height } else { y_top }
  let row_count = pdfme_table_row_count(data, name)
  let blank_rows : Array[Json] = []
  for r in 0..<row_count {
    let row_y = body_top + r.to_double() * row_height
    let blank_row : Map[String, Json] = Map([])
    for c in 0..<columns {
      let col_name = if c < head.length() {
        head[c]
      } else {
        "col" + (c + 1).to_string()
      }
      blank_row[col_name] = Json::string("")
      let idx = serial.val
      serial.val = idx + 1
      let cell_x = x + edges[c]
      let cell_w = edges[c + 1] - edges[c]
      slots.push(
        @tag.FormSlot::new(
          id="p" + page_index.to_string() + ":" + name + "[" + r.to_string() + "]." + col_name + ":" + idx.to_string(),
          name=name + "[]." + col_name,
          path=[name, r.to_string(), col_name],
          section=name,
          row_index=r,
          kind="text",
          view="pages",
          page=page_index,
          x=cell_x,
          y=row_y,
          width=cell_w,
          height=row_height,
          font_size~,
          label=col_name,
        ),
      )
    }
    blank_rows.push(Json::object(blank_row))
  }
  let total_height = (if show_head { head_height } else { 0.0 }) +
    row_count.to_double() * row_height
  sections.push({
    name,
    mode: @tag.MODE_ROWS,
    row_count,
    max_rows: 0,
    view: "pages",
    page: page_index,
    x,
    y: y_top,
    width,
    height: total_height,
    columns: head,
  })
  Json::array(blank_rows)
}

///|
/// Extract interactive form slots and a clean background BDF for a pdfme template.
pub fn layout(
  template_bytes : Bytes,
  data_bytes : Bytes,
  hide_interactive~ : Bool = true,
) -> LayoutResult raise PdfmeError {
  let template = @json.parse(@utf8.decode_lossy(template_bytes[:])) catch {
    _ => raise PdfmeError("pdfme: the template is not JSON")
  }
  let data = if data_bytes.length() == 0 {
    Json::object(Map([]))
  } else {
    @json.parse(@utf8.decode_lossy(data_bytes[:])) catch {
      _ => Json::object(Map([]))
    }
  }
  let (width_mm, height_mm) = page_size(template)
  let default_width = mm_to_pt(width_mm).to_double()
  let default_height = mm_to_pt(height_mm).to_double()
  let pages_raw = match json_field(template, "schemas") {
    Some(Json::Array(pages)) => pages
    _ => raise PdfmeError("pdfme: the template has no schemas")
  }
  let writer = @core.DocumentWriter::new()
  let static_fields = static_schema(template)
  let warnings : Array[String] = []
  let base = match base_pdf_document(template) {
    Some((document, base_warnings)) => {
      copy_base_parts(document, writer)
      for warning in base_warnings {
        warnings.push(warning)
      }
      Some(document)
    }
    None => {
      if base_pdf_bytes(template) is Some(_) {
        warnings.push("pdfme: the base PDF content is not drawn")
      }
      None
    }
  }
  let page_dims : Array[(Double, Double)] = []
  let slots : Array[@tag.FormSlot] = []
  let sections : Array[@tag.SectionLayout] = []
  let page_json : Array[Json] = []
  let serial : Ref[Int] = { val: 0 }
  for page_index, page_fields in pages_raw {
    let fields = match page_fields {
      Json::Array(fields) => fields
      _ => []
    }
    let base_page = match base {
      Some(document) =>
        if !document.manifest.views.is_empty() &&
          page_index < document.manifest.views[0].pages.length() {
          Some(document.manifest.views[0].pages[page_index])
        } else {
          None
        }
      None => None
    }
    let (width_pt, height_pt) = match base_page {
      Some(page) => (page.width, page.height)
      None => (default_width, default_height)
    }
    page_dims.push((width_pt, height_pt))
    let builder = @core.ObjectBuilder::new()
    builder.set_bbox(
      0.0,
      0.0,
      Float::from_double(width_pt),
      Float::from_double(height_pt),
    )
    if base_page is None {
      builder.fill_color(0xffffffff)
      builder.fill_rect(
        0.0,
        0.0,
        Float::from_double(width_pt),
        Float::from_double(height_pt),
      )
    }
    let painter : FieldPainter = {
      builder,
      writer,
      fonts: Map([]),
      warnings,
    }
    for field in static_fields {
      painter.draw_field(field, data)
    }
    for field in fields {
      let name = text_of(json_field(field, "name"), "")
      let typ = text_of(json_field(field, "type"), "text")
      let read_only = pdfme_read_only(field)
      let interactive = name != "" && !read_only && pdfme_fills_data(typ)
      if !interactive {
        painter.draw_field(field, data)
        continue
      }
      if typ == "table" {
        let blank_rows = pdfme_table_layout(
          field, data, page_index, slots, sections, serial,
        )
        if hide_interactive {
          let table_data : Map[String, Json] = Map([])
          table_data[name] = blank_rows
          painter.draw_field(field, Json::object(table_data))
        } else {
          painter.draw_field(field, data)
        }
        continue
      }
      let pos = match json_field(field, "position") {
        Some(pos) => pos
        None => Json::null()
      }
      let x = mm_to_pt(number_of(json_field(pos, "x"), 0.0)).to_double()
      let y = mm_to_pt(number_of(json_field(pos, "y"), 0.0)).to_double()
      let w = mm_to_pt(number_of(json_field(field, "width"), 40.0)).to_double()
      let h = mm_to_pt(number_of(json_field(field, "height"), 8.0)).to_double()
      let font_size = number_of(json_field(field, "fontSize"), 10.0)
      let align = text_of(json_field(field, "alignment"), "")
      let options = pdfme_strings(field, "options")
      let required = match json_field(field, "required") {
        Some(Json::True) => true
        _ => false
      }
      let idx = serial.val
      serial.val = idx + 1
      let kind = pdfme_slot_kind(field, typ)
      slots.push(
        @tag.FormSlot::new(
          id="p" + page_index.to_string() + ":" + name + ":" + idx.to_string(),
          name~,
          path=[name],
          kind~,
          view="pages",
          page=page_index,
          x~,
          y~,
          width=w,
          height=h,
          font_size=if font_size > 0.0 { font_size } else { 10.0 },
          align~,
          options~,
          label=text_of(json_field(field, "label"), ""),
          read_only~,
          required~,
        ),
      )
      if !hide_interactive {
        painter.draw_field(field, data)
      } else {
        // Draw static borders/backgrounds of the field box if defined, without drawing value text.
        match json_field(field, "backgroundColor") {
          Some(value) => {
            builder.fill_color(color_of(Some(value), 0xffffffff))
            builder.fill_rect(
              Float::from_double(x),
              Float::from_double(y),
              Float::from_double(w),
              Float::from_double(h),
            )
          }
          None => ()
        }
        match json_field(field, "borderColor") {
          Some(value) => {
            builder.stroke_color(color_of(Some(value), 0x000000ff))
            builder.line(
              Float::from_double(
                pdfme_padding(number_of(json_field(field, "borderWidth"), 0.5), 0.5),
              ),
              0,
              0,
              0.0F,
            )
            builder.stroke_rect(
              Float::from_double(x),
              Float::from_double(y),
              Float::from_double(w),
              Float::from_double(h),
            )
          }
          None => ()
        }
      }
    }
    let hash = writer.add_part("obj", builder.encode()) catch {
      _ => raise PdfmeError("pdfme: a page cannot be encoded")
    }
    let layers : Array[Json] = []
    match base_page {
      Some(page) =>
        for layer in page.layers {
          layers.push(
            Json::object({
              "role": Json::string(layer.role),
              "obj": Json::string(layer.object),
            }),
          )
        }
      None => ()
    }
    layers.push(
      Json::object({
        "role": Json::string(""),
        "obj": Json::string(hash),
      }),
    )
    let base_body = match base_page {
      Some(page) => page.body
      None => None
    }
    page_json.push(pdfme_page_json(width_pt, height_pt, layers, base_body))
  }
  writer.add_view(
    Json::object({
      "id": Json::string("pages"),
      "kind": Json::string("fixed"),
      "pages": Json::array(page_json),
    }),
  )
  let bdf = writer.write_single() catch {
    _ => raise PdfmeError("pdfme: the document cannot be written")
  }
  { bdf, pages: page_dims, slots, sections, warnings }
}
