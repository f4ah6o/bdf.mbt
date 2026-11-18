///|
fn docx_justify_space(text : String) -> Bool {
  text == " " || text == "\u3000" || text == "\u2009" || text == "\u2002" || text == "\u2003"
}

///|
fn docx_justifiable_text(line : DocxParaLine) -> Bool {
  line.images.is_empty() && line.items.any(fn(item) { item.kind == "text" && docx_text_is_east_asian(item.text) }) && line.items.all(fn(item) {
    (item.kind == "text" || item.kind == "bookmark") && item.scale == 1.0 && item.source_spacing == 0.0 && !item.shadow
  })
}

///|
/// Text-only counterpart of wordproc/inline.go justify at upstream a5e4d7a6.
/// Added CJK/distributed gaps are letter spacing, not glyph width. A gap
/// after a Latin word is positional so it does not stretch the whole word.
/// Explicitly scaled text and object/field lines retain the existing path until their geometry is ported.
fn docx_justify_text(line : DocxParaLine, available : Double) -> Array[DocxLineItem]? {
  // Legacy ASCII word splitting also supports scaled/source-spaced runs.
  if docx_justify_ascii(line, available) is Some(items) { return Some(items) }
  let distributed = line.align == "distribute"
  if (!line.justify && !distributed) || !docx_justifiable_text(line) { return None }
  let items = line.items
  let mut end = items.length()
  while end > 0 && (items[end - 1].kind == "bookmark" || docx_justify_space(items[end - 1].text)) { end -= 1 }
  if end == 0 { return Some(items) }
  let from = Int::max(0, line.justify_from)
  let extra = available - line.right_indent - (items[end - 1].x + items[end - 1].advance)
  if extra <= 0.0 { return Some(items) }
  let adjustments : Array[Int] = Array::make(items.length(), 0)
  let mut count = 0
  for i in from..<end {
    let item = items[i]
    if item.kind != "text" { continue }
    if docx_justify_space(item.text) { adjustments[i] = 1; count += 1; continue }
    if i + 1 < end && items[i + 1].kind == "text" && !docx_justify_space(items[i + 1].text) &&
      (distributed || docx_text_is_east_asian(item.text) || docx_text_is_east_asian(items[i + 1].text)) {
      adjustments[i] = 2
      count += 1
    }
  }
  if count == 0 { return Some(items) }
  let add = extra / count.to_double()
  let mut shift = 0.0
  let result : Array[DocxLineItem] = []
  for i, item in items {
    let join_before = i > from && items[i - 1].kind == "text" &&
      (item.x - items[i - 1].x - items[i - 1].advance).abs() < 0.01
    let moved = { ..item, x: item.x + shift, join_before }
    if i >= end && item.kind == "text" {
      // Retain trailing source whitespace in extraction, without tracking it.
      result.push({ ..moved, kind: "tracking-trailing-space" })
    } else if adjustments[i] == 1 {
      result.push({ ..moved, kind: "tracking-space", advance: item.advance + add })
      shift += add
    } else if adjustments[i] == 2 {
      if distributed || docx_text_is_east_asian(item.text) {
        result.push({ ..moved, advance: item.advance + add, spacing: item.spacing + add })
      } else {
        result.push({ ..moved, gap_after: add })
      }
      shift += add
    } else { result.push(moved) }
  }
  Some(result)
}
