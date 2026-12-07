///|
/// Image, QR code, and barcode embedding for OOXML (DOCX, PPTX, XLSX) packages.

///|
fn png_be32(out : Array[Byte], value : UInt) -> Unit {
  out.push(((value >> 24) & 0xffU).to_byte())
  out.push(((value >> 16) & 0xffU).to_byte())
  out.push(((value >> 8) & 0xffU).to_byte())
  out.push((value & 0xffU).to_byte())
}

///|
fn png_chunk(out : Array[Byte], kind : String, data : Bytes) -> Unit {
  png_be32(out, data.length().reinterpret_as_uint())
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
  let crc = crc32(Bytes::from_array(body))
  png_be32(out, crc)
}

///|
fn adler32(data : Array[Byte]) -> UInt {
  let mut s1 = 1U
  let mut s2 = 0U
  for b in data {
    s1 = (s1 + b.to_uint()) % 65521U
    s2 = (s2 + s1) % 65521U
  }
  (s2 << 16) | s1
}

///|
/// Encode a grayscale bitmap (width x height, 0=black, 255=white) as a valid
/// uncompressed-zlib PNG.
fn ooxml_encode_gray_png(
  width : Int,
  height : Int,
  pixels : Array[Byte],
) -> Bytes {
  let out : Array[Byte] = [
    b'\x89', b'P', b'N', b'G', b'\x0d', b'\x0a', b'\x1a', b'\x0a',
  ]
  // IHDR: 8-bit grayscale (color type 0)
  let ihdr : Array[Byte] = []
  png_be32(ihdr, width.reinterpret_as_uint())
  png_be32(ihdr, height.reinterpret_as_uint())
  ihdr.push(b'\x08') // bit depth
  ihdr.push(b'\x00') // color type: grayscale
  ihdr.push(b'\x00') // compression
  ihdr.push(b'\x00') // filter
  ihdr.push(b'\x00') // interlace
  png_chunk(out, "IHDR", Bytes::from_array(ihdr))
  // Raw scanlines: filter byte 0 + width bytes per row
  let raw : Array[Byte] = []
  for y in 0..<height {
    raw.push(b'\x00')
    let row_off = y * width
    for x in 0..<width {
      raw.push(pixels[row_off + x])
    }
  }
  // Wrap in zlib stored blocks (max 65535 bytes per block)
  let z : Array[Byte] = [b'\x78', b'\x01']
  let mut pos = 0
  let total = raw.length()
  while pos < total {
    let rem = total - pos
    let len = if rem > 65535 { 65535 } else { rem }
    let is_last = pos + len >= total
    z.push(if is_last { b'\x01' } else { b'\x00' })
    z.push((len & 0xff).to_byte())
    z.push(((len >> 8) & 0xff).to_byte())
    let nlen = len ^ 0xffff
    z.push((nlen & 0xff).to_byte())
    z.push(((nlen >> 8) & 0xff).to_byte())
    for i in 0..<len {
      z.push(raw[pos + i])
    }
    pos += len
  }
  png_be32(z, adler32(raw))
  png_chunk(out, "IDAT", Bytes::from_array(z))
  png_chunk(out, "IEND", Bytes::make(0, b'\x00'))
  Bytes::from_array(out)
}

///|
fn ooxml_qr_png(text : String, quiet : Int) -> Bytes? {
  if text == "" {
    return None
  }
  let qr = @qrcode.encode(text) catch { _ => return None }
  let modules = qr.size()
  if modules <= 0 {
    return None
  }
  let margin = if quiet >= 0 { quiet } else { 2 }
  let scale = 6
  let side = (modules + margin * 2) * scale
  let pixels : Array[Byte] = Array::make(side * side, b'\xff')
  for r in 0..<modules {
    for c in 0..<modules {
      if qr.get(c, r) {
        let y0 = (r + margin) * scale
        let x0 = (c + margin) * scale
        for dy in 0..<scale {
          let row_off = (y0 + dy) * side + x0
          for dx in 0..<scale {
            pixels[row_off + dx] = b'\x00'
          }
        }
      }
    }
  }
  Some(ooxml_encode_gray_png(side, side, pixels))
}

///|
fn ooxml_barcode_png(code : String, text : String, quiet : Int) -> Bytes? {
  if text == "" || text.length() > @barcode.MAX_TEXT {
    return None
  }
  let fmt = match code.to_lower() {
    "jan" | "jan13" => "ean13"
    "jan8" => "ean8"
    other => other
  }
  let symbol = @barcode.encode(fmt, text, quiet~, no_text=true) catch {
    _ => return None
  }
  let sym_w = symbol.width()
  let sym_h = symbol.height()
  if sym_w <= 0 || sym_h <= 0 {
    return None
  }
  let scale_x = 3
  let pad_y = 6
  let bar_h = if sym_h == 1 { 72 } else { sym_h * 3 }
  let width = sym_w * scale_x
  let height = bar_h + pad_y * 2
  let pixels : Array[Byte] = Array::make(width * height, b'\xff')
  if sym_h == 1 {
    for x in 0..<sym_w {
      if symbol.at(x, 0) {
        for y in pad_y..<(pad_y + bar_h) {
          let row_off = y * width + x * scale_x
          for dx in 0..<scale_x {
            pixels[row_off + dx] = b'\x00'
          }
        }
      }
    }
  } else {
    for r in 0..<sym_h {
      for c in 0..<sym_w {
        if symbol.at(c, r) {
          let y0 = pad_y + r * 3
          let x0 = c * scale_x
          for dy in 0..<3 {
            let row_off = (y0 + dy) * width + x0
            for dx in 0..<scale_x {
              pixels[row_off + dx] = b'\x00'
            }
          }
        }
      }
    }
  }
  Some(ooxml_encode_gray_png(width, height, pixels))
}

///|
fn ooxml_decode_data_url(text : String) -> (Bytes, String)? {
  let trimmed = text.trim().to_owned()
  if trimmed.has_prefix("data:image/png;base64,") {
    let payload = trimmed[22:].to_owned()
    let bytes = @base64.decode(payload) catch { _ => return None }
    return Some((bytes, "png"))
  }
  if trimmed.has_prefix("data:image/jpeg;base64,") {
    let payload = trimmed[23:].to_owned()
    let bytes = @base64.decode(payload) catch { _ => return None }
    return Some((bytes, "jpg"))
  }
  if trimmed.has_prefix("data:image/jpg;base64,") {
    let payload = trimmed[22:].to_owned()
    let bytes = @base64.decode(payload) catch { _ => return None }
    return Some((bytes, "jpg"))
  }
  None
}

///|
fn ooxml_parse_image_tag(raw_tag : String) -> @tag.TagToken? {
  let inner = xml_unescape(raw_tag)
  let parsed = @tag.parse(inner) catch { _ => return None }
  for tok in parsed {
    if tok.kind == @tag.TagKind::Image {
      return Some(tok)
    }
  }
  None
}

///|
fn ooxml_resolve_image(
  tok : @tag.TagToken,
  scope : @tag.Scope,
) -> (Bytes, String)? {
  let val = match scope.lookup(tok.path) {
    Some(v) => v
    None => return None
  }
  let text = @tag.value_text(val, tok.format, None)
  if text.trim() == "" {
    return None
  }
  let quiet = if tok.has_quiet { tok.quiet } else { -1 }
  if tok.code == "qr" {
    match ooxml_qr_png(text, quiet) {
      Some(png) => return Some((png, "png"))
      None => return None
    }
  }
  if tok.code != "" {
    match ooxml_barcode_png(tok.code, text, quiet) {
      Some(png) => return Some((png, "png"))
      None => return None
    }
  }
  ooxml_decode_data_url(text)
}

///|
priv struct OoxmlImageStore {
  mut next_id : Int
  new_media : Array[(String, Bytes)]
  added_rels : Map[String, Array[(String, String, String)]]
  extensions : Map[String, String]
  overrides : Array[(String, String)]
  pending_drawings : Array[(String, String)]
}

///|
fn OoxmlImageStore::new() -> OoxmlImageStore {
  {
    next_id: 1,
    new_media: [],
    added_rels: Map([]),
    extensions: Map([]),
    overrides: [],
    pending_drawings: [],
  }
}

///|
fn OoxmlImageStore::add_image(
  self : OoxmlImageStore,
  dir : String,
  rels_part : String,
  rel_target_prefix : String,
  bytes : Bytes,
  ext : String,
) -> String {
  let id = self.next_id
  self.next_id += 1
  let filename = "bdf_img_" + id.to_string() + "." + ext
  let media_path = dir + "/" + filename
  self.new_media.push((media_path, bytes))
  let rid = "rIdBdfImg" + id.to_string()
  let rel_type = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/image"
  let target = rel_target_prefix + filename
  match self.added_rels.get(rels_part) {
    Some(list) => list.push((rid, rel_type, target))
    None => self.added_rels[rels_part] = [(rid, rel_type, target)]
  }
  let mime = if ext == "jpg" { "image/jpeg" } else { "image/png" }
  self.extensions[ext] = mime
  rid
}

///|
fn ooxml_find_attr_value_span(tag : String, name : String) -> (Int, Int)? {
  let needle = name + "=\""
  match tag.find(needle) {
    Some(at) => {
      let start = at + needle.length()
      match tag[start:].find("\"") {
        Some(len) => Some((start, start + len))
        None => None
      }
    }
    None => None
  }
}

///|
/// Replace `<w:drawing>...</w:drawing>` (DOCX) or `<p:pic>...</p:pic>` (PPTX)
/// whose `descr="{{%...}}"` carries an image tag with the resolved media bytes.
fn ooxml_inline_pic_blocks(
  part_name : String,
  xml : String,
  block_tag : String,
  media_dir : String,
  rel_target_prefix : String,
  scope : @tag.Scope,
  store : OoxmlImageStore,
) -> String {
  if !xml.contains("{{%") {
    return xml
  }
  let rels_part = ooxml_part_rels(part_name)
  let open_needle = "<" + block_tag
  let close_needle = "</" + block_tag + ">"
  let out = StringBuilder()
  let mut pos = 0
  while pos < xml.length() {
    let start = match xml[pos:].find(open_needle) {
      Some(idx) => pos + idx
      None => {
        out.write_string(xml[pos:].to_owned())
        break
      }
    }
    let after = start + open_needle.length()
    if after < xml.length() && !ooxml_name_end(xml[after:]) {
      out.write_string(xml[pos:after].to_owned())
      pos = after
      continue
    }
    let close_at = match xml[after:].find(close_needle) {
      Some(idx) => after + idx
      None => {
        out.write_string(xml[pos:].to_owned())
        break
      }
    }
    let block_end = close_at + close_needle.length()
    out.write_string(xml[pos:start].to_owned())
    let block = xml[start:block_end].to_owned()
    if !block.contains("{{%") {
      out.write_string(block)
      pos = block_end
      continue
    }
    let mut replaced = block
    match ooxml_find_attr_value_span(block, "descr") {
      Some((d0, d1)) => {
        let descr = block[d0:d1].to_owned()
        if descr.contains("{{%") {
          match ooxml_parse_image_tag(descr) {
            Some(tok) =>
              match ooxml_resolve_image(tok, scope) {
                Some((bytes, ext)) => {
                  let rid = store.add_image(
                    media_dir, rels_part, rel_target_prefix, bytes, ext,
                  )
                  // Clear descr so the image tag is not reported as unfilled
                  let cleared = block[:d0].to_owned() + block[d1:].to_owned()
                  // Rewrite r:embed="..." inside <a:blip ...>
                  replaced = match ooxml_find_attr_value_span(cleared, "r:embed") {
                    Some((e0, e1)) =>
                      cleared[:e0].to_owned() + rid + cleared[e1:].to_owned()
                    None => cleared
                  }
                }
                None => ()
              }
            None => ()
          }
        }
      }
      None => ()
    }
    out.write_string(replaced)
    pos = block_end
  }
  out.to_string()
}

///|
fn ooxml_col_index(letters : String) -> Int {
  let mut col = 0
  for c in letters {
    let code = c.to_int()
    if code >= 65 && code <= 90 {
      col = col * 26 + (code - 64)
    } else if code >= 97 && code <= 122 {
      col = col * 26 + (code - 96)
    }
  }
  if col > 0 { col - 1 } else { 0 }
}

///|
/// Replace `<c r="G3" ...>...{{%...}}...</c>` image tags in an XLSX worksheet
/// with anchored `<xdr:pic>` drawings in `xl/drawings/drawing_bdf_N.xml`.
fn ooxml_inline_xlsx_cell_images(
  part_name : String,
  xml : String,
  scope : @tag.Scope,
  store : OoxmlImageStore,
  drawing_counter : Ref[Int],
) -> String {
  if !xml.contains("{{%") {
    return xml
  }
  let anchors : Array[String] = []
  let drawing_num = drawing_counter.val
  let drawing_part = "xl/drawings/drawing_bdf_" + drawing_num.to_string() + ".xml"
  let drawing_rels = "xl/drawings/_rels/drawing_bdf_" + drawing_num.to_string() + ".xml.rels"
  let out = StringBuilder()
  let mut pos = 0
  let mut pic_id = 100
  while pos < xml.length() {
    let start = match xml[pos:].find("<c ") {
      Some(idx) => pos + idx
      None => {
        out.write_string(xml[pos:].to_owned())
        break
      }
    }
    let tag_end = match ooxml_tag_end(xml, start) {
      Some(idx) => idx
      None => {
        out.write_string(xml[pos:].to_owned())
        break
      }
    }
    let open_tag = xml[start:tag_end + 1].to_owned()
    if open_tag.has_suffix("/>") {
      out.write_string(xml[pos:tag_end + 1].to_owned())
      pos = tag_end + 1
      continue
    }
    let close_at = match xml[tag_end + 1:].find("</c>") {
      Some(idx) => tag_end + 1 + idx
      None => {
        out.write_string(xml[pos:].to_owned())
        break
      }
    }
    let cell_end = close_at + 4
    let cell_xml = xml[start:cell_end].to_owned()
    out.write_string(xml[pos:start].to_owned())
    if !cell_xml.contains("{{%") {
      out.write_string(cell_xml)
      pos = cell_end
      continue
    }
    let cell_ref = ooxml_attr_value(open_tag, "r")
    let tag_start = match cell_xml.find("{{%") {
      Some(i) => i
      None => {
        out.write_string(cell_xml)
        pos = cell_end
        continue
      }
    }
    let tag_close = match cell_xml[tag_start:].find("}}") {
      Some(i) => tag_start + i + 2
      None => {
        out.write_string(cell_xml)
        pos = cell_end
        continue
      }
    }
    let raw_tag = cell_xml[tag_start:tag_close].to_owned()
    let mut handled = false
    match ooxml_parse_image_tag(raw_tag) {
      Some(tok) =>
        match ooxml_resolve_image(tok, scope) {
          Some((bytes, ext)) => {
            let rid = store.add_image(
              "xl/media", drawing_rels, "../media/", bytes, ext,
            )
            let (letters, row_1) = ooxml_ref_parts(cell_ref)
            let col_0 = ooxml_col_index(letters)
            let row_0 = if row_1 > 0 { row_1 - 1 } else { 0 }
            let (cx, cy) = if tok.code == "qr" {
              (914400, 914400) // ~1 inch square
            } else if tok.code != "" {
              (1828800, 548640) // ~2 x 0.6 inch barcode
            } else {
              (914400, 914400) // ~1 inch square photo
            }
            pic_id += 1
            let anchor = "<xdr:oneCellAnchor>" +
              "<xdr:from><xdr:col>" + col_0.to_string() + "</xdr:col><xdr:colOff>0</xdr:colOff>" +
              "<xdr:row>" + row_0.to_string() + "</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>" +
              "<xdr:ext cx=\"" + cx.to_string() + "\" cy=\"" + cy.to_string() + "\"/>" +
              "<xdr:pic><xdr:nvPicPr><xdr:cNvPr id=\"" + pic_id.to_string() + "\" name=\"Picture " + pic_id.to_string() + "\"/>" +
              "<xdr:cNvPicPr/></xdr:nvPicPr>" +
              "<xdr:blipFill><a:blip xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" r:embed=\"" + rid + "\"/>" +
              "<a:stretch><a:fillRect/></a:stretch></xdr:blipFill>" +
              "<xdr:spPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"" + cx.to_string() + "\" cy=\"" + cy.to_string() + "\"/></a:xfrm>" +
              "<a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic>" +
              "<xdr:clientData/></xdr:oneCellAnchor>"
            anchors.push(anchor)
            // Clear the image tag from the cell text
            out.write_string(cell_xml[:tag_start].to_owned() + cell_xml[tag_close:].to_owned())
            handled = true
          }
          None => ()
        }
      None => ()
    }
    if !handled {
      out.write_string(cell_xml)
    }
    pos = cell_end
  }
  let result = out.to_string()
  if !anchors.is_empty() {
    drawing_counter.val += 1
    let drawing_xml = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>" +
      "<xdr:wsDr xmlns:xdr=\"http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing\" " +
      "xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\">" +
      anchors.join("") +
      "</xdr:wsDr>"
    store.new_media.push((drawing_part, @utf8.encode(drawing_xml)))
    store.overrides.push(
      ("/" + drawing_part, "application/vnd.openxmlformats-officedocument.drawing+xml"),
    )
    let sheet_rels = ooxml_part_rels(part_name)
    let draw_rid = "rIdBdfDraw" + drawing_num.to_string()
    let draw_type = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing"
    let draw_target = "../drawings/drawing_bdf_" + drawing_num.to_string() + ".xml"
    match store.added_rels.get(sheet_rels) {
      Some(list) => list.push((draw_rid, draw_type, draw_target))
      None => store.added_rels[sheet_rels] = [(draw_rid, draw_type, draw_target)]
    }
    store.pending_drawings.push((part_name, draw_rid))
  }
  result
}

///|
/// Apply all newly created media parts, relationship updates, and content types
/// to the OOXML entries list.
fn ooxml_apply_image_store(
  store : OoxmlImageStore,
  entries : Array[(String, Bytes)],
  index : Map[String, Int],
  texts : Map[String, String],
) -> Unit {
  for item in store.pending_drawings {
    let (sheet_part, draw_rid) = item
    match texts.get(sheet_part) {
      Some(sheet_xml) =>
        if !sheet_xml.contains("<drawing ") {
          let mut updated = sheet_xml
          if !updated.contains("xmlns:r=") {
            match updated.find("<worksheet ") {
              Some(ws_at) => {
                let ins = ws_at + 11
                updated = updated[:ins].to_owned() +
                  "xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" " +
                  updated[ins:].to_owned()
              }
              None => ()
            }
          }
          match updated.find("</worksheet>") {
            Some(end_ws) => {
              updated = updated[:end_ws].to_owned() +
                "<drawing r:id=\"" + draw_rid + "\"/>" +
                updated[end_ws:].to_owned()
              texts[sheet_part] = updated
            }
            None => ()
          }
        }
      None => ()
    }
  }
  for item in store.new_media {
    let (name, bytes) = item
    match index.get(name) {
      Some(at) => entries[at] = (name, bytes)
      None => {
        index[name] = entries.length()
        entries.push((name, bytes))
      }
    }
  }
  for rels_part, rels in store.added_rels {
    let items = StringBuilder()
    for rel in rels {
      let (rid, kind, target) = rel
      items.write_string(
        "<Relationship Id=\"" +
        rid +
        "\" Type=\"" +
        kind +
        "\" Target=\"" +
        target +
        "\"/>",
      )
    }
    let updated = match texts.get(rels_part) {
      Some(existing) =>
        match existing.find("</Relationships>") {
          Some(at) =>
            existing[:at].to_owned() + items.to_string() + existing[at:].to_owned()
          None => existing
        }
      None =>
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>" +
        "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" +
        items.to_string() +
        "</Relationships>"
    }
    texts[rels_part] = updated
    if !index.contains(rels_part) {
      index[rels_part] = entries.length()
      entries.push((rels_part, @utf8.encode(updated)))
    }
  }
  if !store.extensions.is_empty() || !store.overrides.is_empty() {
    match texts.get("[Content_Types].xml") {
      Some(ct) => {
        let mut updated = ct
        match updated.find("</Types>") {
          Some(at) => {
            let additions = StringBuilder()
            for ext, mime in store.extensions {
              if !updated.contains("Extension=\"" + ext + "\"") {
                additions.write_string(
                  "<Default Extension=\"" +
                  ext +
                  "\" ContentType=\"" +
                  mime +
                  "\"/>",
                )
              }
            }
            for ov in store.overrides {
              let (part_name, mime) = ov
              if !updated.contains("PartName=\"" + part_name + "\"") {
                additions.write_string(
                  "<Override PartName=\"" +
                  part_name +
                  "\" ContentType=\"" +
                  mime +
                  "\"/>",
                )
              }
            }
            let add_str = additions.to_string()
            if add_str != "" {
              updated = updated[:at].to_owned() + add_str + updated[at:].to_owned()
              texts["[Content_Types].xml"] = updated
            }
          }
          None => ()
        }
      }
      None => ()
    }
  }
}
