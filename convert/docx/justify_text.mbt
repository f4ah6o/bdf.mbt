///|
fn docx_justify_space(text : String) -> Bool {
  text == " " || text == "\u3000" || text == "\u2009" || text == "\u2002" || text == "\u2003"
}

///|
fn docx_justifiable_text(line : DocxParaLine) -> Bool {
  line.images.is_empty() && line.items.all(fn(item) {
    (item.kind == "text" || item.kind == "bookmark") && item.scale == 1.0 && item.source_spacing == 0.0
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
  let extra = available - (items[end - 1].x + items[end - 1].advance)
  if extra <= 0.0 { return Some(items) }
  let gaps : Array[Int] = []
  let spaces : Array[Int] = []
  for i in from..<end {
    let item = items[i]
    if item.kind != "text" { continue }
    if docx_justify_space(item.text) { spaces.push(i); continue }
    if i + 1 < end && items[i + 1].kind == "text" && !docx_justify_space(items[i + 1].text) &&
      (distributed || docx_text_is_east_asian(item.text) || docx_text_is_east_asian(items[i + 1].text)) {
      gaps.push(i)
    }
  }
  let count = gaps.length() + spaces.length()
  if count == 0 { return Some(items) }
  let add = extra / count.to_double()
  let mut shift = 0.0
  let result : Array[DocxLineItem] = []
  for i, item in items {
    if i >= end && item.kind != "bookmark" { continue }
    let moved = { ..item, x: item.x + shift }
    if spaces.contains(i) {
      result.push({ ..moved, kind: "tracking-space", advance: item.advance + add })
      shift += add
    } else if gaps.contains(i) {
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
