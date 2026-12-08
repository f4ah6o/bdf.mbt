///|
/// Extract interactive AcroForm field slots in BDF top-left pt coordinates.
pub fn extract_layout(
  data : Bytes,
  page_sizes : Array[(Double, Double)],
  view~ : String = "page",
) -> Array[@tag.FormSlot] raise PdfFillError {
  let fields = read_fields(data)
  if fields.is_empty() {
    raise PdfFillError("form/pdf: the PDF has no form fields")
  }
  let text = @utf8.decode_lossy(data[:])
  let order = pdf_page_order(text)
  let default_size = overlay_page_size(text)
  let slots : Array[@tag.FormSlot] = []
  let mut serial = 0
  for field in fields {
    if pdf_pushbutton(field) {
      continue
    }
    let rect = match field.rect {
      Some(r) => r
      None => continue
    }
    let page_index = match field.page_object {
      Some(obj) =>
        match pdf_page_number(order, obj) {
          Some(n) => n - 1
          None => 0
        }
      None => 0
    }
    let (_, page_h) = if page_index >= 0 && page_index < page_sizes.length() {
      page_sizes[page_index]
    } else {
      default_size
    }
    let x0 = Double::min(rect.0, rect.2)
    let x1 = Double::max(rect.0, rect.2)
    let y0_pdf = Double::min(rect.1, rect.3)
    let y1_pdf = Double::max(rect.1, rect.3)
    let width = x1 - x0
    let height = y1_pdf - y0_pdf
    if width <= 0.0 || height <= 0.0 {
      continue
    }
    let y_top = Double::max(0.0, page_h - y1_pdf)
    let kind = match field.typ {
      "/Tx" => if field.multiline { "multiline" } else { "text" }
      "/Btn" => if field.option_values.is_empty() { "checkbox" } else { "radio" }
      "/Ch" => "select"
      "/Sig" => "signature"
      _ => continue
    }
    let align = match field.quadding {
      Some(1) => "center"
      Some(2) => "right"
      _ => "left"
    }
    let font_size = match field.font_size {
      Some(s) => if s > 0.0 { s } else { 10.0 }
      None => Double::min(12.0, Double::max(8.0, height * 0.65))
    }
    let max_len = match field.max_len {
      Some(n) => n
      None => 0
    }
    let options = if field.option_values.is_empty() {
      field.options
    } else {
      field.option_values
    }
    let labels = if field.options.length() == options.length() {
      field.options
    } else {
      []
    }
    slots.push(
      @tag.FormSlot::new(
        id="p" + page_index.to_string() + ":" + field.name + ":" + serial.to_string(),
        name=field.name,
        path=[field.name],
        kind~,
        view~,
        page=page_index,
        x=x0,
        y=y_top,
        width~,
        height~,
        font_size~,
        align~,
        options~,
        labels~,
        label=field.alternate_name,
        read_only=field.read_only,
        required=field.required,
        max_len~,
      ),
    )
    serial += 1
  }
  slots
}
