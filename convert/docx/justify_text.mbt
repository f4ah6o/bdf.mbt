///|
fn docx_justify_space(text : String) -> Bool {
  text == " " || text == "\u3000" || text == "\u2009" || text == "\u2002" || text == "\u2003"
}

///|
/// Conservative scalar whitelist, not a grapheme segmenter. Keep combining
/// marks, variation selectors, joiners, Hangul jamo and complex scripts on the
/// legacy path until spacing can be allocated to whole shaping clusters.
fn docx_tracking_text_safe(text : String) -> Bool {
  for ch in text {
    let c = ch.to_int()
    let safe = (c >= 0x20 && c <= 0x7e) || c == 0x00a0 ||
      c == 0x2002 || c == 0x2003 || c == 0x2009 ||
      (c >= 0x3000 && c <= 0x3029) || (c >= 0x3030 && c <= 0x303f) ||
      (c >= 0x3041 && c <= 0x3096) || (c >= 0x309d && c <= 0x30ff) ||
      (c >= 0x3130 && c <= 0x318f) || (c >= 0x31f0 && c <= 0x31ff) ||
      (c >= 0x3400 && c <= 0x4dbf) || (c >= 0x4e00 && c <= 0x9fff) ||
      (c >= 0xac00 && c <= 0xd7a3) || (c >= 0xf900 && c <= 0xfaff) ||
      (c >= 0xff01 && c <= 0xff9d) || (c >= 0x20000 && c <= 0x3ffff)
    if !safe { return false }
  }
  true
}

///|
fn docx_justifiable_text(line : DocxParaLine) -> Bool {
  line.images.is_empty() && line.items.any(fn(item) { item.kind == "text" && docx_text_is_east_asian(item.text) }) && line.items.all(fn(item) {
    (item.kind == "text" || item.kind == "bookmark") && item.scale == 1.0 && item.source_spacing == 0.0 && !item.shadow && (item.kind != "text" || docx_tracking_text_safe(item.text))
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
