///|
fn pdf_annotation_rect(
  file : PdfFile,
  dict : PdfObject,
) -> (Double, Double, Double, Double)? raise PdfStreamError {
  let values = match file.page_deref(pdf_dict_get(dict, b"Rect")) {
    PdfArray(values) if values.length() == 4 => values
    _ => return None
  }
  let numbers : Array[Double] = []
  for value in values {
    match file.page_num(Some(value)) {
      Some(number) => numbers.push(number)
      None => return None
    }
  }
  let x0 = Double::min(numbers[0], numbers[2])
  let y0 = Double::min(numbers[1], numbers[3])
  let x1 = Double::max(numbers[0], numbers[2])
  let y1 = Double::max(numbers[1], numbers[3])
  if x1 <= x0 || y1 <= y0 {
    return None
  }
  Some((x0, y0, x1 - x0, y1 - y0))
}

///|
fn pdf_action_uri(file : PdfFile, action : PdfObject?) -> String {
  match file.page_deref(action) {
    PdfDict(_) => {
      let action = file.page_deref(action)
      match file.page_deref(pdf_dict_get(action, b"S")) {
        PdfName(b"URI") => file.metadata_text(pdf_dict_get(action, b"URI"))
        _ => ""
      }
    }
    _ => ""
  }
}

///|
fn pdf_annotation_url(file : PdfFile, dict : PdfObject) -> String {
  let mut current = dict
  for _ in 0..<32 {
    let url = pdf_action_uri(file, pdf_dict_get(current, b"A"))
    if url != "" {
      return url
    }
    let actions = file.page_deref(pdf_dict_get(current, b"AA"))
    if actions is PdfDict(entries) {
      for entry in entries {
        let url = pdf_action_uri(file, Some(entry.1))
        if url != "" {
          return url
        }
      }
    }
    match file.page_deref(pdf_dict_get(current, b"Parent")) {
      PdfDict(_) => current = file.page_deref(pdf_dict_get(current, b"Parent"))
      _ => return ""
    }
  }
  ""
}

///|
fn PdfGraphics::emit_annotation_link(
  self : PdfGraphics,
  rect : (Double, Double, Double, Double),
  url : String,
  correction : (Double, Double, Double, Double, Double, Double)?,
) -> Unit {
  if correction is Some((a, b, c, d, e, f)) {
    let m = [a, b, c, d, e, f].map(Float::from_double)
    if m.any(value => value.is_nan() || value.is_inf()) {
      return
    }
    // A new internal link is in default page coordinates, independent of
    // any transform left by the page's content stream.
    self.object.save()
    self.object.transform(m[0], m[1], m[2], m[3], m[4], m[5])
  }
  let (x, y, width, height) = rect
  self.object.link(
    Float::from_double(x),
    Float::from_double(y),
    Float::from_double(width),
    Float::from_double(height),
    url,
  )
  if correction is Some(_) {
    self.object.restore()
  }
}

///|
fn PdfGraphics::emit_annotations(
  self : PdfGraphics,
  file : PdfFile,
  values : Array[PdfObject],
  correction~ : (Double, Double, Double, Double, Double, Double)? = None,
  link_correction~ : (Double, Double, Double, Double, Double, Double)? = None,
  link_targets~ : PdfLinkTargets? = None,
) -> Unit raise PdfStreamError {
  for value in values {
    let dict = file.page_deref(Some(value))
    let subtype = file.page_deref(pdf_dict_get(dict, b"Subtype"))
    match subtype {
      PdfName(b"Popup") => continue
      _ => ()
    }
    let flags = match file.page_num(pdf_dict_get(dict, b"F")) {
      Some(number) => number.to_int()
      None => 0
    }
    if (flags & 2) != 0 || (flags & 32) != 0 {
      continue
    }
    // Use the same default OCG state as page content before emitting either
    // a link area or an appearance. OCMD/VE evaluation remains unsupported.
    if pdf_dict_get(dict, b"OC") is Some(oc) &&
      !pdf_oc_visible(file, self.optional_content, oc) {
      continue
    }
    let rect = match pdf_annotation_rect(file, dict) {
      Some(value) => value
      None => continue
    }
    let uri = pdf_annotation_url(file, dict)
    if uri != "" {
      self.emit_annotation_link(rect, uri, None)
    } else if subtype is PdfName(b"Link") && link_targets is Some(targets) {
      let url = pdf_annotation_internal_url(file, dict, targets)
      if url != "" {
        self.emit_annotation_link(rect, url, link_correction)
      }
    }
    match subtype {
      PdfName(b"Link") => continue
      _ =>
        match pdf_annotation_appearance(file, dict) {
          Some((appearance, raw)) =>
            match correction {
              Some(matrix) => {
                self.save()
                self.transform(matrix)
                self.draw_annotation_appearance(file, appearance, raw, rect)
                self.restore()
              }
              None =>
                self.draw_annotation_appearance(file, appearance, raw, rect)
            }
          None => ()
        }
    }
  }
}

///|
// Link annotations are in default user space. Undo an unbalanced content
// transform before emitting them, as the upstream converter does.
fn PdfGraphics::draw_annotations(
  self : PdfGraphics,
  page_dict : PdfObject,
  base : (Double, Double, Double, Double, Double, Double),
  link_targets~ : PdfLinkTargets? = None,
) -> Unit raise PdfStreamError {
  let file = match self.file {
    Some(value) => value
    None => return
  }
  let values = match file.page_deref(pdf_dict_get(page_dict, b"Annots")) {
    PdfArray(values) => values
    _ => return
  }
  if values.is_empty() {
    return
  }
  if self.state.matrix == base {
    self.emit_annotations(file, values, link_correction=Some(base), link_targets~)
  } else {
    let inverse = match pdf_matrix_inverse(self.state.matrix) {
      Some(value) => value
      None => return
    }
    // The graphics state starts with the page matrix and then records that
    // matrix in the object as well. The existing appearance correction
    // cancels the emitted matrix. Internal link rectangles still need the
    // default page matrix applied once after that cancellation.
    let correction = pdf_matrix_mul(base, inverse)
    let link_correction = if self.state.matrix == pdf_matrix_mul(base, base) {
      None
    } else {
      Some(pdf_matrix_mul(base, correction))
    }
    self.emit_annotations(
      file,
      values,
      correction=Some(correction),
      link_correction~,
      link_targets~,
    )
  }
}

///|
fn pdf_load_appearance_stream(
  file : PdfFile,
  object : PdfObject,
) -> (PdfObject, Bytes)? raise PdfStreamError {
  match object {
    PdfRef(number, _) => {
      let loaded = file.load(number, 0)
      let raw = match loaded.stream {
        Some(value) => value
        None => return None
      }
      Some((loaded.value, raw))
    }
    _ => None
  }
}

///|
fn pdf_annotation_appearance(
  file : PdfFile,
  dict : PdfObject,
) -> (PdfObject, Bytes)? raise PdfStreamError {
  let appearance = file.page_deref(pdf_dict_get(dict, b"AP"))
  let normal_object = match pdf_dict_get(appearance, b"N") {
    Some(value) => value
    None => return None
  }
  let normal = file.page_deref(Some(normal_object))
  match normal {
    PdfDict(_) if pdf_dict_get(normal, b"Subtype") is Some(PdfName(b"Form")) =>
      pdf_load_appearance_stream(file, normal_object)
    PdfDict(entries) => {
      let state = match file.page_deref(pdf_dict_get(dict, b"AS")) {
        PdfName(name) => Some(name)
        _ => None
      }
      let mut selected : PdfObject? = None
      match state {
        Some(name) =>
          match pdf_dict_get(normal, name) {
            Some(value) => selected = Some(value)
            None => ()
          }
        None => ()
      }
      if selected is None && !entries.is_empty() {
        selected = Some(entries[0].1)
      }
      match selected {
        Some(value) => pdf_load_appearance_stream(file, value)
        None => None
      }
    }
    _ => pdf_load_appearance_stream(file, normal_object)
  }
}

///|
fn PdfGraphics::draw_annotation_appearance(
  self : PdfGraphics,
  file : PdfFile,
  dict : PdfObject,
  raw : Bytes,
  rect : (Double, Double, Double, Double),
) -> Unit raise PdfStreamError {
  let bbox = match pdf_form_numbers(file, dict, b"BBox", 4) {
    Some(values) => (values[0], values[1], values[2], values[3])
    None => return
  }
  let matrix = match pdf_form_numbers(file, dict, b"Matrix", 6) {
    Some(values) =>
      (values[0], values[1], values[2], values[3], values[4], values[5])
    None => (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
  }
  let transformed = pdf_transform_rect(matrix, bbox)
  let width = transformed.2 - transformed.0
  let height = transformed.3 - transformed.1
  if width <= 0.0 || height <= 0.0 {
    return
  }
  let (rect_x, rect_y, rect_width, rect_height) = rect
  let scale_x = rect_width / width
  let scale_y = rect_height / height
  let mapping = (
    scale_x,
    0.0,
    0.0,
    scale_y,
    rect_x - transformed.0 * scale_x,
    rect_y - transformed.1 * scale_y,
  )
  let combined = pdf_matrix_mul(mapping, matrix)
  let old_resources = self.resources
  match pdf_dict_get(dict, b"Resources") {
    Some(value) => self.resources = Some(file.page_deref(Some(value)))
    None => ()
  }
  defer {
    self.resources = old_resources
  }
  let depth = self.stack.length()
  self.save()
  self.object.clip_rect(
    Float::from_double(rect_x),
    Float::from_double(rect_y),
    Float::from_double(rect_width),
    Float::from_double(rect_height),
  )
  self.transform(combined)
  self.run_ops(raw)
  self.finish_text()
  while self.stack.length() > depth + 1 {
    self.restore()
  }
  self.restore()
}
