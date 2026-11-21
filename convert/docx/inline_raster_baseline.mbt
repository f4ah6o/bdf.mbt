///|
// This adjustment is confined to physical body flow. Table, story, Scroll
// and text-only preview layouts continue to use the shared legacy line box.
fn docx_inline_raster_baseline(
  flow : DocxFlow,
  layout : DocxParaLayout,
  props : DocxParagraphProps,
) -> (Double, Double)? {
  guard !flow.vertical && flow.section.column_count == 1 &&
    flow.floats.is_empty() &&
    layout.anchors.is_empty() && layout.lines.length() == 1 &&
    layout.trailing_break == "" &&
    (props.alignment == "left" || props.alignment == "both") &&
    !props.bidi && !props.frame && props.number_id == "" &&
    props.shade is None && props.borders.is_empty() else { return None }
  let line = layout.lines[0]
  guard line.images.length() == 1 && !line.items.is_empty() &&
    !line.trailing_space && line.break_before == "" &&
    !line.justify && !line.distribute else { return None }
  let image = line.images[0]
  let item = image.item
  let h = image.draw_height
  guard !image.anchored && item.kind == "image" && !item.picture_decorated &&
    item.border_width == 0.0 && item.rotation == 0.0 &&
    !item.flip_h && !item.flip_v && item.effect_left == 0.0 &&
    item.effect_top == 0.0 && item.effect_right == 0.0 && item.effect_bottom == 0.0 &&
    item.crop_left == 0.0 && item.crop_top == 0.0 && item.crop_right == 0.0 &&
    item.crop_bottom == 0.0 && h.is_finite() && h == item.height &&
    image.draw_width == item.width && image.draw_width > 0.0 else { return None }
  let mut size = 0.0
  let mut before = false
  let mut after = false
  for text in line.items {
    guard text.kind == "text" && text.rise == 0.0 && text.link == "" &&
      text.size.is_finite() && text.size > 0.0 && text.scale == 1.0 &&
      text.source_spacing == 0.0 && text.underline == "none" &&
      !text.strike && !text.shadow && text.emphasis == "" &&
      text.shade is None && text.border_width == 0.0 else { return None }
    if text.text != " " {
      if text.x + text.advance <= image.x + 0.0001 { before = true }
      if text.x >= image.x + image.draw_width - 0.0001 { after = true }
    }
    size = Double::max(size, text.size)
  }
  guard before && after && h >= size * 1.2 && props.line.is_finite() else { return None }

  // The upstream fallback face uses descender = size / 4. Here the image
  // dominates ascent; its bottom is the shared alphabetic baseline.
  let descent = size / 4.0
  let natural = h + descent
  let height = docx_line_box_height(natural, props, flow.line_pitch)
  let grid_pad = if props.snap_to_grid && flow.line_pitch > 0.0 {
    let grid = flow.line_pitch
    let gridded = Double::max(1.0, @math.ceil(natural / grid - 0.01)) * grid
    (gridded - natural) / 2.0
  } else {
    0.0
  }
  let pad = match props.line_rule {
    "exact" => 0.0
    "atLeast" | "auto" => grid_pad
    _ => return None
  }
  let baseline = height - descent - pad
  guard height.is_finite() && baseline >= h && baseline + descent <= height &&
    height <= flow.bottom - flow.top else { return None }
  guard docx_is_small_inline_raster(flow, item.text) else { return None }
  Some((height, baseline))
}

///|
// Eligible pictures remain small, canonical PNGs. Limit the total probes per
// body flow, including misses, and cache outcomes for reused image parts.
fn docx_is_small_inline_raster(flow : DocxFlow, id : String) -> Bool {
  guard flow.docx_package.target(flow.document.part, id) is Some(rel) &&
    !rel.external && rel.kind.has_suffix("/image") &&
    rel.target.to_lower().has_suffix(".png") else { return false }
  if flow.inline_rasters.get(rel.target) is Some(found) { return found }
  guard flow.inline_rasters.length() < 16 &&
    flow.docx_package.part_size(rel.target) is Some(size) &&
    size >= 65 && size <= DOCX_INLINE_PNG_MAX_ENCODED else { return false }
  flow.inline_rasters[rel.target] = false
  let bytes = flow.docx_package.read(rel.target) catch { _ => return false }
  let valid = docx_inline_png_eligible(bytes)
  flow.inline_rasters[rel.target] = valid
  valid
}
