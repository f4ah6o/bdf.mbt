///|
/// Options for extracting interactive overlay layout and background BDF.
pub(all) struct LayoutOptions {
  data : Json?
  xlsx_print : Bool
  hide_interactive : Bool
  min_slot_width : Double
}

///|
pub fn LayoutOptions::new(
  data? : Json,
  xlsx_print? : Bool = true,
  hide_interactive? : Bool = true,
  min_slot_width? : Double = 36.0,
) -> LayoutOptions {
  { data, xlsx_print, hide_interactive, min_slot_width }
}

///|
/// Page dimensions of a single paged view (e.g., an Excel worksheet print view).
pub(all) struct ViewLayout {
  id : String
  title : String
  pages : Array[(Double, Double)]
}

///|
/// Result of interactive form layout extraction across any template format.
pub(all) struct InteractiveLayout {
  bdf : Bytes
  format : String
  view : String
  pages : Array[(Double, Double)]
  views : Array[ViewLayout]
  slots : Array[@tag.FormSlot]
  sections : Array[@tag.SectionLayout]
  warnings : Array[String]
}

///|
priv struct SentinelInfo {
  token : String
  name : String
  path : Array[String]
  section : String
  row_index : Int
  kind : String
  options : Array[String]
  labels : Array[String]
  label : String
  max_len : Int
  anchor_only : Bool
}

///|
priv struct GState {
  matrix : (Double, Double, Double, Double, Double, Double)
  font_size : Double
  align : Int
  clip : (Double, Double, Double, Double)?
  cell_rect : (Double, Double, Double, Double)?
  cell_text : String
  cell_diagonal : Bool
}

///|
fn gstate_initial() -> GState {
  {
    matrix: (1.0, 0.0, 0.0, 1.0, 0.0, 0.0),
    font_size: 10.0,
    align: 0,
    clip: None,
    cell_rect: None,
    cell_text: "",
    cell_diagonal: false,
  }
}

///|
fn parse_cell_box(payload : String) -> (Double, Double, Double, Double, Bool)? {
  let parts : Array[String] = []
  for part in payload.split(",") {
    parts.push(part.to_owned())
  }
  if parts.length() != 4 && parts.length() != 5 {
    return None
  }
  let x = @string.parse_double(parts[0][:]) catch { _ => return None }
  let y = @string.parse_double(parts[1][:]) catch { _ => return None }
  let w = @string.parse_double(parts[2][:]) catch { _ => return None }
  let h = @string.parse_double(parts[3][:]) catch { _ => return None }
  let is_diag = parts.length() == 5 && parts[4] == "D"
  if w <= 0.0 || h <= 0.0 {
    return None
  }
  Some((x, y, w, h, is_diag))
}

///|
fn is_trailing_token(full_text : String, token : String) -> Bool {
  match full_text.find(token) {
    Some(idx) => {
      let after = full_text[idx + token.length():].trim()
      after == ""
    }
    None => false
  }
}

///|
fn gstate_mul(
  a : (Double, Double, Double, Double, Double, Double),
  b : (Double, Double, Double, Double, Double, Double),
) -> (Double, Double, Double, Double, Double, Double) {
  let (a0, a1, a2, a3, a4, a5) = a
  let (b0, b1, b2, b3, b4, b5) = b
  (
    a0 * b0 + a2 * b1,
    a1 * b0 + a3 * b1,
    a0 * b2 + a2 * b3,
    a1 * b2 + a3 * b3,
    a0 * b4 + a2 * b5 + a4,
    a1 * b4 + a3 * b5 + a5,
  )
}

///|
fn gstate_point(
  m : (Double, Double, Double, Double, Double, Double),
  x : Double,
  y : Double,
) -> (Double, Double) {
  let (a, b, c, d, e, f) = m
  (a * x + c * y + e, b * x + d * y + f)
}

///|
fn gstate_rect(
  m : (Double, Double, Double, Double, Double, Double),
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> (Double, Double, Double, Double) {
  let (x0, y0) = gstate_point(m, x, y)
  let (x1, y1) = gstate_point(m, x + w, y)
  let (x2, y2) = gstate_point(m, x, y + h)
  let (x3, y3) = gstate_point(m, x + w, y + h)
  let min_x = Double::min(Double::min(x0, x1), Double::min(x2, x3))
  let max_x = Double::max(Double::max(x0, x1), Double::max(x2, x3))
  let min_y = Double::min(Double::min(y0, y1), Double::min(y2, y3))
  let max_y = Double::max(Double::max(y0, y1), Double::max(y2, y3))
  (min_x, min_y, max_x - min_x, max_y - min_y)
}

///|
fn intersect_rect(
  a : (Double, Double, Double, Double),
  b : (Double, Double, Double, Double),
) -> (Double, Double, Double, Double) {
  let x0 = Double::max(a.0, b.0)
  let y0 = Double::max(a.1, b.1)
  let x1 = Double::min(a.0 + a.2, b.0 + b.2)
  let y1 = Double::min(a.1 + a.3, b.1 + b.3)
  (x0, y0, Double::max(0.0, x1 - x0), Double::max(0.0, y1 - y0))
}

///|
fn layout_crc32(data : Bytes) -> UInt {
  let mut crc = 0xffffffffU
  for b in data {
    crc = crc ^ b.to_uint()
    for _ in 0..<8 {
      crc = if (crc & 1U) != 0U { (crc >> 1) ^ 0xedb88320U } else { crc >> 1 }
    }
  }
  crc ^ 0xffffffffU
}

///|
fn layout_adler32(data : Array[Byte]) -> UInt {
  let mut s1 = 1U
  let mut s2 = 0U
  for b in data {
    s1 = (s1 + b.to_uint()) % 65521U
    s2 = (s2 + s1) % 65521U
  }
  (s2 << 16) | s1
}

///|
fn layout_be32(out : Array[Byte], value : UInt) -> Unit {
  out.push(((value >> 24) & 0xffU).to_byte())
  out.push(((value >> 16) & 0xffU).to_byte())
  out.push(((value >> 8) & 0xffU).to_byte())
  out.push((value & 0xffU).to_byte())
}

///|
fn layout_png_chunk(out : Array[Byte], kind : String, data : Bytes) -> Unit {
  layout_be32(out, data.length().reinterpret_as_uint())
  let kind_bytes = @utf8.encode(kind)
  let body : Array[Byte] = []
  for b in kind_bytes {
    out.push(b)
    body.push(b)
  }
  for b in data {
    out.push(b)
    body.push(b)
  }
  layout_be32(out, layout_crc32(Bytes::from_array(body)))
}

///|
/// Build a minimal valid RGBA PNG. Each non-zero `tag` produces a distinct byte
/// sequence (and SHA-256 BDF part hash) so DRAW_IMAGE slots are uniquely located.
fn layout_rgba_png(width : Int, height : Int, tag : Int) -> Bytes {
  let out : Array[Byte] = [
    b'\x89', b'P', b'N', b'G', b'\x0d', b'\x0a', b'\x1a', b'\x0a',
  ]
  let ihdr : Array[Byte] = []
  layout_be32(ihdr, width.reinterpret_as_uint())
  layout_be32(ihdr, height.reinterpret_as_uint())
  ihdr.push(b'\x08') // 8-bit depth
  ihdr.push(b'\x06') // RGBA
  ihdr.push(b'\x00')
  ihdr.push(b'\x00')
  ihdr.push(b'\x00')
  layout_png_chunk(out, "IHDR", Bytes::from_array(ihdr))
  let raw : Array[Byte] = []
  let r = (tag & 0xff).to_byte()
  let g = ((tag >> 8) & 0xff).to_byte()
  let b = ((tag >> 16) & 0xff).to_byte()
  let a = if tag == 0 { b'\x00' } else { b'\x01' }
  for y in 0..<height {
    raw.push(b'\x00')
    for x in 0..<width {
      if x == 0 && y == 0 {
        raw.push(r)
        raw.push(g)
        raw.push(b)
        raw.push(a)
      } else {
        raw.push(b'\x00')
        raw.push(b'\x00')
        raw.push(b'\x00')
        raw.push(b'\x00')
      }
    }
  }
  let len = raw.length()
  let nlen = len ^ 0xffff
  let z : Array[Byte] = [
    b'\x78',
    b'\x01',
    b'\x01',
    (len & 0xff).to_byte(),
    ((len >> 8) & 0xff).to_byte(),
    (nlen & 0xff).to_byte(),
    ((nlen >> 8) & 0xff).to_byte(),
  ]
  for byte in raw {
    z.push(byte)
  }
  layout_be32(z, layout_adler32(raw))
  layout_png_chunk(out, "IDAT", Bytes::from_array(z))
  layout_png_chunk(out, "IEND", b"")
  Bytes::from_array(out)
}

///|
fn layout_field_kind(field : @tag.Field) -> String {
  if field.kind == @tag.FIELD_IMAGE {
    if field.code != "" {
      return "text"
    }
    if field.input == @tag.INPUT_SIGNATURE {
      return "signature"
    }
    if field.input == @tag.INPUT_SEAL {
      return "seal"
    }
    return "image"
  }
  if field.value_type == "boolean" {
    return "checkbox"
  }
  if field.value_type == "number" {
    return "number"
  }
  if field.value_type == "date" {
    return "date"
  }
  if field.value_type == "date-time" {
    return "datetime"
  }
  if !field.options.is_empty() {
    return "select"
  }
  if field.multiline {
    return "multiline"
  }
  "text"
}

///|
fn pad4(n : Int) -> String {
  let s = n.to_string()
  if s.length() >= 4 {
    s
  } else if s.length() == 3 {
    "0" + s
  } else if s.length() == 2 {
    "00" + s
  } else {
    "000" + s
  }
}

///|
fn pick_sentinel_prefix(data_text : String) -> String {
  let mut candidate = "BDFS"
  let mut n = 0
  while data_text.contains(candidate) {
    n += 1
    candidate = "BDFS" + n.to_string() + "_"
  }
  candidate
}

///|
fn estimate_text_units(text : String) -> Double {
  let mut units = 0.0
  for c in text {
    let code = c.to_int()
    if (code >= 0x2e80 && code <= 0x9fff) ||
      (code >= 0xac00 && code <= 0xd7af) ||
      (code >= 0xff01 && code <= 0xff60) ||
      (code >= 0x3000 && code <= 0x30ff) {
      units += 1.0
    } else if c == ' ' || c == 'i' || c == 'l' || c == 'I' || c == '.' || c == ',' {
      units += 0.35
    } else {
      units += 0.56
    }
  }
  units
}

///|
fn layout_paged_view(doc : @core.Document) -> @core.View? {
  for view in doc.manifest.views {
    if view.kind == "fixed" && !view.pages.is_empty() {
      return Some(view)
    }
  }
  for view in doc.manifest.views {
    if !view.pages.is_empty() {
      return Some(view)
    }
  }
  None
}

///|
fn layout_paged_views(doc : @core.Document) -> Array[@core.View] {
  let fixed : Array[@core.View] = []
  for view in doc.manifest.views {
    if view.kind == "fixed" && !view.pages.is_empty() {
      fixed.push(view)
    }
  }
  if !fixed.is_empty() {
    return fixed
  }
  let has_pages_view = doc.manifest.views.any(fn(v) {
    v.id == "pages" && !v.pages.is_empty()
  })
  let paged : Array[@core.View] = []
  for view in doc.manifest.views {
    if view.pages.is_empty() {
      continue
    }
    if has_pages_view && view.id == "scroll" {
      continue
    }
    paged.push(view)
  }
  paged
}

///|
fn layout_view_pages(view : @core.View) -> Array[(Double, Double)] {
  view.pages.map(fn(page) { (page.width, page.height) })
}

///|
/// Build sentinel fill JSON and lookup maps from template fields and current data.
fn build_sentinel_plan(
  fields : Array[@tag.Field],
  given : Json,
  prefix : String,
) -> (
  Json,
  Map[String, SentinelInfo],
  Map[String, SentinelInfo],
  Map[String, (Int, Array[String], String, Int)],
) {
  let given_obj = match given {
    Json::Object(obj) => obj
    _ => Map([])
  }
  let root : Map[String, Json] = Map([])
  let text_map : Map[String, SentinelInfo] = Map([])
  let image_map : Map[String, SentinelInfo] = Map([])
  // section_name -> (real_row_count, column_names, mode, max_rows)
  let section_info : Map[String, (Int, Array[String], String, Int)] = Map([])
  let mut serial = 1

  // Collect section children first.
  let section_children : Map[String, Array[@tag.Field]] = Map([])
  for field in fields {
    if field.in_sections.length() == 1 {
      let sec = field.in_sections[0]
      match section_children.get(sec) {
        Some(list) => list.push(field)
        None => section_children[sec] = [field]
      }
    }
  }

  // Assign sentinels to top-level fields and repeating sections.
  for field in fields {
    if !field.in_sections.is_empty() {
      continue
    }
    if field.kind == @tag.FIELD_SECTION {
      let children = match section_children.get(field.name) {
        Some(list) => list
        None => []
      }
      if children.is_empty() {
        // Conditional / boolean section without child tags or simple flag
        let active = match given_obj.get(field.name) {
          Some(Json::False) | Some(Json::Null) => false
          _ => true
        }
        root[field.name] = Json::boolean(active)
        continue
      }
      let real_rows = match given_obj.get(field.name) {
        Some(Json::Array(rows)) => rows.length()
        _ => 1
      }
      let cols : Array[String] = []
      for child in children {
        if child.kind != @tag.FIELD_SECTION && !cols.contains(child.name) {
          cols.push(child.name)
        }
      }
      section_info[field.name] = (real_rows, cols, field.mode, field.slots)
      let emit_rows = if real_rows == 0 { 1 } else { real_rows }
      let anchor_only = real_rows == 0
      let row_jsons : Array[Json] = []
      for r in 0..<emit_rows {
        let row_obj : Map[String, Json] = Map([])
        for child in children {
          if child.kind == @tag.FIELD_SECTION {
            continue
          }
          let kind = layout_field_kind(child)
          let idx = serial
          serial += 1
          let slot_name = field.name + "[]." + child.name
          let path = [field.name, r.to_string(), child.name]
          if child.kind == @tag.FIELD_IMAGE && child.code == "" {
            let png = layout_rgba_png(4, 4, idx)
            let hash = @core.hash_of(png)
            let data_url = "data:image/png;base64," + @base64.encode(png)
            row_obj[child.name] = Json::string(data_url)
            image_map[hash] = {
              token: hash,
              name: slot_name,
              path,
              section: field.name,
              row_index: r,
              kind,
              options: child.options,
              labels: child.labels,
              label: child.label,
              max_len: child.max_len,
              anchor_only,
            }
          } else {
            let token = prefix + pad4(idx) + "Q"
            row_obj[child.name] = Json::string(token)
            text_map[token] = {
              token,
              name: slot_name,
              path,
              section: field.name,
              row_index: r,
              kind,
              options: child.options,
              labels: child.labels,
              label: child.label,
              max_len: child.max_len,
              anchor_only,
            }
          }
        }
        row_jsons.push(Json::object(row_obj))
      }
      root[field.name] = Json::array(row_jsons)
      continue
    }
    let kind = layout_field_kind(field)
    let idx = serial
    serial += 1
    if field.kind == @tag.FIELD_IMAGE && field.code == "" {
      let png = layout_rgba_png(4, 4, idx)
      let hash = @core.hash_of(png)
      let data_url = "data:image/png;base64," + @base64.encode(png)
      root[field.name] = Json::string(data_url)
      image_map[hash] = {
        token: hash,
        name: field.name,
        path: [field.name],
        section: "",
        row_index: -1,
        kind,
        options: field.options,
        labels: field.labels,
        label: field.label,
        max_len: field.max_len,
        anchor_only: false,
      }
    } else {
      let token = prefix + pad4(idx) + "Q"
      root[field.name] = Json::string(token)
      text_map[token] = {
        token,
        name: field.name,
        path: [field.name],
        section: "",
        row_index: -1,
        kind,
        options: field.options,
        labels: field.labels,
        label: field.label,
        max_len: field.max_len,
        anchor_only: false,
      }
    }
  }
  (Json::object(root), text_map, image_map, section_info)
}

///|
fn find_all_sentinels(
  text : String,
  prefix : String,
  text_map : Map[String, SentinelInfo],
) -> Array[(Int, Int, SentinelInfo)] {
  let out : Array[(Int, Int, SentinelInfo)] = []
  let tok_len = prefix.length() + 5
  let mut pos = 0
  while pos + tok_len <= text.length() {
    match text[pos:].find(prefix) {
      Some(offset) => {
        let start = pos + offset
        let end = start + tok_len
        if end <= text.length() {
          let candidate = text[start:end].to_owned()
          match text_map.get(candidate) {
            Some(info) => {
              out.push((start, end, info))
              pos = end
              continue
            }
            None => ()
          }
        }
        pos = start + 1
      }
      None => break
    }
  }
  out
}

///|
fn scan_object_slots(
  doc : @core.Document,
  obj_hash : String,
  view_id : String,
  page_index : Int,
  page_w : Double,
  page_h : Double,
  prefix : String,
  text_map : Map[String, SentinelInfo],
  image_map : Map[String, SentinelInfo],
  min_slot_width : Double,
  initial_state : GState,
  slots : Array[@tag.FormSlot],
  section_bounds : Map[String, (String, Int, Double, Double, Double, Double)],
  serial : Ref[Int],
  depth : Int,
) -> Unit {
  if depth > 16 {
    return
  }
  let raw = doc.part(obj_hash) catch { _ => return }
  let res = @core.decode_object_resources(raw) catch { _ => return }
  let commands = @render.compile_object(res.object) catch { _ => return }
  let stack : Array[GState] = []
  let mut state = initial_state

  let record_section_box = fn(sec : String, x : Double, y : Double, w : Double, h : Double) {
    if sec == "" {
      return
    }
    let key = view_id + "\u{0}" + sec
    match section_bounds.get(key) {
      Some((v, p, x0, y0, x1, y1)) =>
        if v == view_id && p == page_index {
          section_bounds[key] = (
            v,
            p,
            Double::min(x0, x),
            Double::min(y0, y),
            Double::max(x1, x + w),
            Double::max(y1, y + h),
          )
        } else if v == view_id && page_index > p {
          section_bounds[key] = (v, page_index, x, y, x + w, y + h)
        }
      None => section_bounds[key] = (view_id, page_index, x, y, x + w, y + h)
    }
  }

  for cmd in commands {
    match cmd {
      @render.Save => stack.push(state)
      @render.Restore =>
        match stack.pop() {
          Some(prev) => state = prev
          None => ()
        }
      @render.Transform(a, b, c, d, e, f) =>
        state = { ..state, matrix: gstate_mul(state.matrix, (a, b, c, d, e, f)) }
      @render.Translate(tx, ty) =>
        state = {
          ..state,
          matrix: gstate_mul(state.matrix, (1.0, 0.0, 0.0, 1.0, tx, ty)),
        }
      @render.Scale(sx, sy) =>
        state = {
          ..state,
          matrix: gstate_mul(state.matrix, (sx, 0.0, 0.0, sy, 0.0, 0.0)),
        }
      @render.ClipRect(cx, cy, cw, ch) => {
        let r = gstate_rect(state.matrix, cx, cy, cw, ch)
        let clipped = match state.clip {
          Some(prev) => intersect_rect(prev, r)
          None => r
        }
        state = { ..state, clip: Some(clipped) }
      }
      @render.Font(_, size) =>
        if size > 0.0 {
          state = { ..state, font_size: size }
        }
      @render.TextStyle(align, _, _, _) => state = { ..state, align }
      @render.Mark(2, _) =>
        state = { ..state, cell_rect: None, cell_text: "", cell_diagonal: false }
      @render.Mark(13, payload) =>
        match parse_cell_box(payload) {
          Some((bx, by, bw, bh, is_diag)) =>
            state = {
              ..state,
              cell_rect: Some(gstate_rect(state.matrix, bx, by, bw, bh)),
              cell_diagonal: is_diag,
            }
          None => ()
        }
      @render.Ext(payload) =>
        match (@core.decode_cell_value(payload) catch { _ => None }) {
          Some(value) => state = { ..state, cell_text: value }
          None => ()
        }
      @render.Use(child_hash) =>
        scan_object_slots(
          doc,
          child_hash,
          view_id,
          page_index,
          page_w,
          page_h,
          prefix,
          text_map,
          image_map,
          min_slot_width,
          state,
          slots,
          section_bounds,
          serial,
          depth + 1,
        )
      @render.UseAt(child_hash, ux, uy) => {
        let child_state = {
          ..state,
          matrix: gstate_mul(state.matrix, (1.0, 0.0, 0.0, 1.0, ux, uy)),
        }
        scan_object_slots(
          doc,
          child_hash,
          view_id,
          page_index,
          page_w,
          page_h,
          prefix,
          text_map,
          image_map,
          min_slot_width,
          child_state,
          slots,
          section_bounds,
          serial,
          depth + 1,
        )
      }
      @render.FillText(text, tx, ty, advance)
      | @render.StrokeText(text, tx, ty, advance) => {
        if state.cell_diagonal {
          continue
        }
        let hits = find_all_sentinels(text, prefix, text_map)
        if hits.is_empty() {
          continue
        }
        let size = if state.font_size > 0.0 { state.font_size } else { 10.0 }
        let (_, _, mc, md, _, _) = state.matrix
        let scale_y = (mc * mc + md * md).sqrt()
        let eff_size = if scale_y > 0.01 { size * scale_y } else { size }
        let total_units = Double::max(0.5, estimate_text_units(text))
        let total_width = if advance > 0.0 { advance } else { total_units * size }
        let anchor = if state.align == 1 {
          -total_width
        } else if state.align == 2 {
          -total_width / 2.0
        } else {
          0.0
        }
        let align_str = if state.align == 1 {
          "right"
        } else if state.align == 2 {
          "center"
        } else {
          "left"
        }
        for hit in hits {
          let (start, end, info) = hit
          let pre_units = estimate_text_units(text[:start].to_owned())
          let tok_units = Double::max(
            0.5,
            estimate_text_units(text[start:end].to_owned()),
          )
          let local_x = tx + anchor + total_width * (pre_units / total_units)
          let local_w = total_width * (tok_units / total_units)
          let local_y = ty - size * 0.85
          let local_h = size * 1.25
          let (rx, ry, rw, rh) = gstate_rect(
            state.matrix,
            local_x,
            local_y,
            local_w,
            local_h,
          )
          let mut x = rx
          let mut y = ry
          let mut w = Double::max(rw, min_slot_width)
          let mut h = Double::max(rh, 12.0)
          let sole_cell_content = if state.cell_text != "" {
            state.cell_text.trim() == info.token
          } else {
            text.trim() == info.token
          }
          // Prefer exact worksheet cell bounds (single or merged cell) when emitted.
          // For sole-token cells, snap all four edges to the cell.
          // For mixed cells (labels + one or more tokens), align vertically to the cell
          // while preserving each token's inline x position without overlapping labels.
          match state.cell_rect {
            Some((cx, cy, cw, ch)) =>
              if sole_cell_content {
                x = cx + 0.5
                y = cy + 0.5
                w = Double::max(8.0, cw - 1.0)
                h = Double::max(10.0, ch - 1.0)
              } else {
                x = Double::max(cx + 0.5, rx)
                y = cy + 0.5
                h = Double::max(10.0, ch - 1.0)
                let avail_w = Double::max(10.0, cx + cw - 0.5 - x)
                let is_trailing = if state.cell_text != "" {
                  is_trailing_token(state.cell_text, info.token)
                } else {
                  text[end:].trim() == ""
                }
                if is_trailing {
                  w = avail_w
                } else {
                  w = Double::min(Double::max(rw, 16.0), avail_w)
                }
              }
            None =>
              if sole_cell_content {
                match state.clip {
                  Some((cx, cy, cw, ch)) =>
                    if cw >= 12.0 &&
                      cw <= Double::min(page_w * 0.75, Double::max(rw * 4.0, 240.0)) &&
                      ch >= 10.0 &&
                      ch <= Double::max(rh * 3.0, 42.0) &&
                      rx >= cx - 4.0 &&
                      rx <= cx + cw + 4.0 &&
                      ry >= cy - 4.0 &&
                      ry <= cy + ch + 4.0 {
                      x = cx + 1.0
                      y = cy + 1.0
                      w = Double::max(10.0, cw - 2.0)
                      h = Double::max(12.0, ch - 2.0)
                    }
                  None => ()
                }
              }
          }
          // Clamp within page bounds.
          x = Double::max(0.0, Double::min(x, Double::max(0.0, page_w - 8.0)))
          y = Double::max(0.0, Double::min(y, Double::max(0.0, page_h - 8.0)))
          w = Double::min(w, Double::max(8.0, page_w - x))
          h = Double::min(h, Double::max(10.0, page_h - y))
          record_section_box(info.section, x, y, w, h)
          if !info.anchor_only {
            let idx = serial.val
            serial.val = idx + 1
            slots.push(
              @tag.FormSlot::new(
                id="p" + page_index.to_string() + ":" + info.name + ":" + idx.to_string(),
                name=info.name,
                path=info.path,
                section=info.section,
                row_index=info.row_index,
                kind=info.kind,
                view=view_id,
                page=page_index,
                x~,
                y~,
                width=w,
                height=h,
                font_size=eff_size,
                align=align_str,
                options=info.options,
                labels=info.labels,
                label=info.label,
                max_len=info.max_len,
              ),
            )
          }
        }
      }
      @render.Image(img_hash, ix, iy, iw, ih)
      | @render.ImageSub(img_hash, _, _, _, _, ix, iy, iw, ih) =>
        match image_map.get(img_hash) {
          Some(info) => {
            let (rx, ry, rw, rh) = gstate_rect(state.matrix, ix, iy, iw, ih)
            let x = Double::max(0.0, Double::min(rx, Double::max(0.0, page_w - 8.0)))
            let y = Double::max(0.0, Double::min(ry, Double::max(0.0, page_h - 8.0)))
            let w = Double::min(Double::max(rw, 16.0), Double::max(16.0, page_w - x))
            let h = Double::min(Double::max(rh, 16.0), Double::max(16.0, page_h - y))
            record_section_box(info.section, x, y, w, h)
            if !info.anchor_only {
              let idx = serial.val
              serial.val = idx + 1
              slots.push(
                @tag.FormSlot::new(
                  id="p" + page_index.to_string() + ":" + info.name + ":" + idx.to_string(),
                  name=info.name,
                  path=info.path,
                  section=info.section,
                  row_index=info.row_index,
                  kind=info.kind,
                  view=view_id,
                  page=page_index,
                  x~,
                  y~,
                  width=w,
                  height=h,
                  label=info.label,
                ),
              )
            }
          }
          None => ()
        }
      _ => ()
    }
  }
}

///|
fn blank_sentinel_text(
  text : String,
  prefix : String,
  text_map : Map[String, SentinelInfo],
) -> String {
  let hits = find_all_sentinels(text, prefix, text_map)
  if hits.is_empty() {
    return text
  }
  if hits.length() == 1 && text.trim() == hits[0].2.token {
    return ""
  }
  let out = StringBuilder()
  let mut cursor = 0
  for hit in hits {
    let (start, end, _) = hit
    out.write_string(text[cursor:start].to_owned())
    let count = end - start
    for _ in 0..<count {
      out.write_char(' ')
    }
    cursor = end
  }
  out.write_string(text[cursor:].to_owned())
  out.to_string()
}

///|
fn rewrite_view_hashes(value : Json, hash_map : Map[String, String]) -> Json {
  match value {
    Json::Object(obj) => {
      let out : Map[String, Json] = Map([])
      for k, v in obj {
        if k == "textIndex" || k == "text_index" {
          continue
        }
        if k == "obj" {
          match v {
            Json::String(h) =>
              out[k] = Json::string(hash_map.get(h).unwrap_or(h))
            _ => out[k] = v
          }
        } else {
          out[k] = rewrite_view_hashes(v, hash_map)
        }
      }
      Json::object(out)
    }
    Json::Array(items) =>
      Json::array(items.map(fn(item) { rewrite_view_hashes(item, hash_map) }))
    _ => value
  }
}

///|
/// Strip sentinel strings and replace sentinel marker images with 1x1 transparent
/// PNG while preserving exact document layout and hashes bottom-up.
fn blank_sentinel_bdf(
  bdf : Bytes,
  prefix : String,
  text_map : Map[String, SentinelInfo],
  image_map : Map[String, SentinelInfo],
) -> Bytes raise FormError {
  let doc = @core.open_single(bdf) catch {
    err => raise FormError("form: " + err.to_string())
  }
  let manifest = @core.manifest_json(bdf) catch {
    _ => raise FormError("form: the manifest of the document cannot be read")
  }
  let meta = match manifest {
    Json::Object(object) =>
      match object.get("meta") {
        Some(value) => value
        None => Json::empty_object()
      }
    _ => Json::empty_object()
  }
  let writer = @core.DocumentWriter::new(meta~)
  let hash_map : Map[String, String] = Map([])
  let transparent_png = layout_rgba_png(1, 1, 0)
  let mut transparent_hash = ""

  // Copy non-obj, non-textIndex parts first, replacing sentinel images.
  let obj_parts : Array[@core.Part] = []
  for part in doc.manifest.parts {
    if part.kind == "textIndex" || part.kind == "txtidx" {
      continue
    }
    if part.kind == "obj" {
      obj_parts.push(part)
      continue
    }
    if image_map.contains(part.hash) {
      if transparent_hash == "" {
        transparent_hash = writer.add_part(part.kind, transparent_png) catch {
          err => raise FormError("form: " + err.to_string())
        }
      }
      hash_map[part.hash] = transparent_hash
      continue
    }
    let bytes = doc.part(part.hash) catch {
      err => raise FormError("form: " + err.to_string())
    }
    let new_hash = writer.add_part(part.kind, bytes) catch {
      err => raise FormError("form: " + err.to_string())
    }
    hash_map[part.hash] = new_hash
  }

  // Rewrite obj parts recursively so child hash updates propagate to parents.
  let visiting : Map[String, Bool] = Map([])
  fn rewrite_obj(hash : String) -> String raise FormError {
    match hash_map.get(hash) {
      Some(mapped) => return mapped
      None => ()
    }
    if visiting.contains(hash) {
      return hash
    }
    visiting[hash] = true
    let raw = doc.part(hash) catch {
      err => raise FormError("form: " + err.to_string())
    }
    let res = @core.decode_object_resources(raw) catch {
      _ => {
        let added = writer.add_part("obj", raw) catch {
          err => raise FormError("form: " + err.to_string())
        }
        hash_map[hash] = added
        return added
      }
    }
    let mut changed = false
    let new_strings : Array[String] = []
    for s in res.object.strings {
      let cleaned = blank_sentinel_text(s, prefix, text_map)
      if cleaned != s {
        changed = true
      }
      new_strings.push(cleaned)
    }
    let new_images : Array[String] = []
    for img_h in res.object.images {
      let mapped = hash_map.get(img_h).unwrap_or(img_h)
      if mapped != img_h {
        changed = true
      }
      new_images.push(mapped)
    }
    let new_objects : Array[String] = []
    for child_h in res.object.objects {
      let mapped = rewrite_obj(child_h)
      if mapped != child_h {
        changed = true
      }
      new_objects.push(mapped)
    }
    let encoded = if changed {
      let updated_obj : @core.ObjectPart = {
        bbox: res.object.bbox,
        strings: new_strings,
        images: new_images,
        objects: new_objects,
        ops: res.object.ops,
      }
      let updated_res : @core.ObjectResources = {
        object: updated_obj,
        paths: res.paths,
        paints: res.paints,
        fonts: res.fonts,
      }
      @core.encode_object_resources(updated_res) catch {
        err => raise FormError("form: " + err.to_string())
      }
    } else {
      raw
    }
    let new_hash = writer.add_part("obj", encoded) catch {
      err => raise FormError("form: " + err.to_string())
    }
    hash_map[hash] = new_hash
    new_hash
  }

  for part in obj_parts {
    ignore(rewrite_obj(part.hash))
  }

  match manifest {
    Json::Object(object) => {
      match object.get("views") {
        Some(Json::Array(views)) =>
          for view in views {
            writer.add_view(rewrite_view_hashes(view, hash_map))
          }
        _ => ()
      }
      match object.get("tables") {
        Some(Json::Array(tables)) =>
          for table in tables {
            writer.add_table(table)
          }
        _ => ()
      }
    }
    _ => ()
  }
  writer.write_single() catch {
    err => raise FormError("form: " + err.to_string())
  }
}

///|
/// Extract interactive overlay slots, repeating section metadata, and a clean
/// display-ready background BDF for any supported template format.
pub fn layout(
  data : Bytes,
  options : LayoutOptions,
) -> InteractiveLayout raise FormError {
  let (format, source, _) = form_source(data)
  let given = match options.data {
    Some(value) => value
    None => Json::object(Map([]))
  }
  if format == FORMAT_PDFME {
    let data_bytes = @utf8.encode(given.stringify())
    let res = @pdfme.layout(
      source,
      data_bytes,
      hide_interactive=options.hide_interactive,
    ) catch {
      @pdfme.PdfmeError(message) => raise FormError(message)
    }
    return {
      bdf: res.bdf,
      format,
      view: "pages",
      pages: res.pages,
      views: [{ id: "pages", title: "", pages: res.pages }],
      slots: res.slots,
      sections: res.sections,
      warnings: res.warnings,
    }
  }
  if format == FORMAT_PDF {
    let converted = @pdf_convert.convert(source) catch {
      @pdf_convert.PdfFailure(message) => raise FormError(message)
    }
    let doc = @core.open_single(converted.bdf) catch {
      err => raise FormError("form: " + err.to_string())
    }
    let view = match layout_paged_view(doc) {
      Some(v) => v
      None => raise FormError("form: the PDF template has no page")
    }
    let pages = layout_view_pages(view)
    let slots = @pdf.extract_layout(source, pages, view=view.id) catch {
      @pdf.PdfFillError(message) => raise FormError(message)
    }
    return {
      bdf: converted.bdf,
      format,
      view: view.id,
      pages,
      views: [{ id: view.id, title: view.title, pages }],
      slots,
      sections: [],
      warnings: converted.warnings,
    }
  }

  // DOCX / PPTX / XLSX / TEXT: sentinel fill -> BDF geometry scan -> sentinel blanking.
  let fields = fields_of(format, source)
  let prefix = pick_sentinel_prefix(given.stringify())
  let (sentinel_json, text_map, image_map, section_info) = build_sentinel_plan(
    fields, given, prefix,
  )
  let filled = fill_format(
    format,
    source,
    sentinel_json,
    false,
    xlsx_print=options.xlsx_print && format == FORMAT_XLSX,
    emit_cell_bounds=format == FORMAT_XLSX,
  )
  let doc = @core.open_single(filled.bdf) catch {
    err => raise FormError("form: " + err.to_string())
  }
  let target_views = layout_paged_views(doc)
  if target_views.is_empty() {
    raise FormError("form: the template has no fixed page view")
  }
  let primary_view = target_views[0]
  let primary_pages = layout_view_pages(primary_view)
  let view_layouts : Array[ViewLayout] = []
  let slots : Array[@tag.FormSlot] = []
  let section_bounds : Map[String, (String, Int, Double, Double, Double, Double)] = Map([])
  let serial : Ref[Int] = { val: 0 }
  for view in target_views {
    let v_pages = layout_view_pages(view)
    view_layouts.push({ id: view.id, title: view.title, pages: v_pages })
    for page_index, page in view.pages {
      for layer in page.layers {
        scan_object_slots(
          doc,
          layer.object,
          view.id,
          page_index,
          page.width,
          page.height,
          prefix,
          text_map,
          image_map,
          options.min_slot_width,
          gstate_initial(),
          slots,
          section_bounds,
          serial,
          0,
        )
      }
    }
  }
  let sections : Array[@tag.SectionLayout] = []
  for sec_name, meta in section_info {
    let (row_count, columns, mode, max_rows) = meta
    for view in target_views {
      let key = view.id + "\u{0}" + sec_name
      match section_bounds.get(key) {
        Some((v_id, page, x0, y0, x1, y1)) =>
          sections.push({
            name: sec_name,
            mode,
            row_count,
            max_rows,
            view: v_id,
            page,
            x: x0,
            y: y0,
            width: Double::max(0.0, x1 - x0),
            height: Double::max(0.0, y1 - y0),
            columns,
          })
        None => ()
      }
    }
  }
  let display_bdf = if options.hide_interactive {
    blank_sentinel_bdf(filled.bdf, prefix, text_map, image_map)
  } else {
    filled.bdf
  }
  {
    bdf: display_bdf,
    format,
    view: primary_view.id,
    pages: primary_pages,
    views: view_layouts,
    slots,
    sections,
    warnings: filled.warnings,
  }
}
