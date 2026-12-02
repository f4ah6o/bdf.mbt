///|
/// A parsed DrawingML element of a worksheet drawing part.
priv struct XlsxDrawNode {
  name : String
  attrs : Array[(String, String)]
  has_noncanonical_chart_names : Bool
  chart_property : XlsxChartProperty?
  children : Array[XlsxDrawNode]
  mut text : String
}

///|
priv struct XlsxChartProperty {
  chart_namespace : Bool
  unqualified_value : String?
}

///|
fn xlsx_is_chart_namespace(element : @xml.NamespaceElement) -> Bool {
  let uri = element.name.namespace_uri.unwrap_or("")
  uri == "http://schemas.openxmlformats.org/drawingml/2006/chart" ||
  uri == "http://purl.oclc.org/ooxml/drawingml/chart"
}

///|
// The new zero-explosion route requires unambiguous raw XML attributes.
// Keep the legacy projections for all charts that already used them.
fn xlsx_pie_has_noncanonical_names(element : @xml.NamespaceElement) -> Bool {
  if element.name.local_name == "explosion" ||
    element.name.local_name == "firstSliceAng" {
    if !xlsx_is_chart_namespace(element) {
      return true
    }
  }
  element.attributes.any(attr => {
    if attr.name.prefix is None {
      return false
    }
    // These metadata names are never read as unqualified chart properties.
    let uri = attr.name.namespace_uri.unwrap_or("")
    let name = attr.name.local_name
    let metadata = (
        name == "space" && uri == "http://www.w3.org/XML/1998/namespace"
      ) ||
      (
        name == "id" &&
        (
          uri ==
          "http://schemas.openxmlformats.org/officeDocument/2006/relationships" ||
          uri == "http://purl.oclc.org/ooxml/officeDocument/relationships"
        )
      )
    !metadata ||
    element.attributes.any(other => {
      other.name.local_name == name && other.name.prefix is None
    })
  })
}

///|
fn xlsx_draw_parse(source : String) -> XlsxDrawNode raise {
  let reader = @xml.NamespaceReader::from_string(source)
  let roots : Array[XlsxDrawNode] = []
  let stack : Array[XlsxDrawNode] = []
  while true {
    let event = reader.read_event()
    match event.kind {
      Start(element) | Empty(element) => {
        let attrs : Array[(String, String)] = []
        for attr in element.attributes {
          attrs.push((attr.name.local_name, attr.value))
        }
        let chart_property = if element.name.local_name is ("tickLblPos" | "barDir") {
          let mut value = None
          for attr in element.attributes {
            if attr.name.local_name == "val" &&
              attr.name.namespace_uri is None &&
              attr.name.prefix is None {
              value = Some(attr.value)
            }
          }
          Some({
            chart_namespace: xlsx_is_chart_namespace(element),
            unqualified_value: value,
          })
        } else {
          None
        }
        let node : XlsxDrawNode = {
          name: element.name.local_name,
          attrs,
          chart_property,
          has_noncanonical_chart_names: xlsx_pie_has_noncanonical_names(element),
          children: [],
          text: "",
        }
        if stack.is_empty() {
          roots.push(node)
        } else {
          stack[stack.length() - 1].children.push(node)
        }
        if event.kind is Start(_) {
          stack.push(node)
        }
      }
      Text(text) | CData(text) =>
        if !stack.is_empty() {
          stack[stack.length() - 1].text = stack[stack.length() - 1].text + text
        }
      End(_) => if !stack.is_empty() { let _ = stack.pop() }
      Eof => break
      _ => ()
    }
  }
  if roots.is_empty() {
    raise InvalidXlsxInput("xlsx: unable to read drawing part")
  }
  roots[0]
}

///|
// The fallback reads drawings with shapes that carry text, chart frames and
// mc:AlternateContent choices; plain pictures stay with the strict reader so
// that unsupported pictures are still rejected.
fn xlsx_draw_needs_extended(root : XlsxDrawNode) -> Bool {
  let anchors : Array[XlsxDrawNode] = []
  for child in root.children {
    if child.name == "AlternateContent" {
      for choice in child.children {
        if choice.name == "Choice" {
          for anchor in choice.children {
            anchors.push(anchor)
          }
        }
      }
    } else {
      anchors.push(child)
    }
  }
  for anchor in anchors {
    for child in anchor.children {
      if child.name == "graphicFrame" {
        return true
      }
      if child.name == "sp" {
        match xlsx_draw_child(child, "txBody") {
          Some(body) =>
            if xlsx_draw_child(body, "p") is Some(_) {
              return true
            }
          None => ()
        }
      }
    }
  }
  false
}

///|
fn xlsx_draw_attr(node : XlsxDrawNode, name : String) -> String {
  for (key, value) in node.attrs {
    if key == name {
      return value
    }
  }
  ""
}

///|
fn xlsx_draw_child(node : XlsxDrawNode, name : String) -> XlsxDrawNode? {
  for child in node.children {
    if child.name == name {
      return Some(child)
    }
  }
  None
}

///|
fn xlsx_draw_children(node : XlsxDrawNode, name : String) -> Array[XlsxDrawNode] {
  node.children.filter(child => child.name == name)
}

///|
fn xlsx_draw_all_text(node : XlsxDrawNode) -> String {
  let out = StringBuilder()
  xlsx_draw_collect_text(node, out)
  out.to_string()
}

///|
fn xlsx_draw_collect_text(node : XlsxDrawNode, out : StringBuilder) -> Unit {
  out.write_string(node.text)
  for child in node.children {
    xlsx_draw_collect_text(child, out)
  }
}

///|
fn xlsx_checkbox_geometries(source : String) -> Map[String, String] raise {
  let result = Map([])
  if source.contains("<!ENTITY") { return result }
  let root = xlsx_draw_parse(source)
  for shape in xlsx_draw_children(root, "shape") {
    guard xlsx_draw_child(shape, "ClientData") is Some(data) &&
      xlsx_draw_attr(data, "ObjectType") == "Checkbox" else { continue }
    let id = xlsx_draw_attr(shape, "id")
    if id == "" { continue }
    let checked = xlsx_draw_child(data, "Checked").map(node => node.text.trim().to_owned())
    match checked {
      None | Some("0") => result[id] = "formCheckbox"
      Some("1") => result[id] = "formCheckboxChecked"
      Some("2") => result[id] = "formCheckboxMixed"
      _ => ()
    }
  }
  result
}

///|
fn xlsx_checkbox_geometry(
  shape : XlsxDrawNode,
  geometries : Map[String, String],
) -> String? {
  if geometries.is_empty() { return None }
  guard xlsx_draw_child(shape, "nvSpPr") is Some(nv) &&
    xlsx_draw_child(nv, "cNvPr") is Some(props) &&
    xlsx_draw_child(props, "extLst") is Some(extensions) else { return None }
  for ext in xlsx_draw_children(extensions, "ext") {
    if xlsx_draw_child(ext, "compatExt") is Some(link) &&
      geometries.get(xlsx_draw_attr(link, "spid")) is Some(kind) {
      return Some(kind)
    }
  }
  None
}

///|
priv struct XlsxPlainDrawing {
  checkbox_geometries : Map[String, String]
  pictures : Array[@sheet.GridPicture]
  hidden : Array[Bool]
  fills : Array[UInt32?]
  strokes : Array[(UInt32, Double)?]
  no_fills : Array[Bool]
  dashes : Array[String]
  arrows : Map[Int32, (@sheet.GridOpenArrow?, @sheet.GridOpenArrow?)]
  geometries : Array[String]
  adjustments : Array[Int64?]
  extra_adjustments : Array[Map[String, Int64]]
  text_frames : Map[Int32, (@sheet.GridShapeTextFrame, Bool)]
  text_theme : XlsxDrawNode?
  texts : Array[Array[@sheet.GridShapeTextLine]]
  chart_models : Map[Int32, @drawingml.ChartModel]
  picture_placements : Map[Int32, @sheet.GridPicturePlacement]
  image_reference_only_pictures : Array[Int32]
  chart_ex_tiles : Map[Int32, @sheet.GridChartExTile]
  enable_chart_ex_tiles : Bool
}

///|
fn XlsxWorkbook::xlsx_plain_drawing(
  self : XlsxWorkbook,
  part : String,
  theme_colors : Map[Int32, XlsxRgb],
  theme_alphas : Map[Int32, Double],
  events : Array[(String, String)],
  chart_options : @drawingml.ChartRenderOptions,
  enable_chart_ex_tiles~ : Bool = false,
  legacy_drawing_target~ : String? = None,
) -> XlsxPlainDrawing? {
  let bytes = self.ooxml_package.read(part) catch { _ => return None }
  let source = @utf8.decode_lossy(bytes[:], ignore_bom=true)
  if source.contains("<!ENTITY") {
    return None
  }
  let root = xlsx_draw_parse(source) catch { _ => return None }
  let checkbox_geometries = match legacy_drawing_target {
    Some(target) =>
      try {
        let bytes = self.ooxml_package.read(target)
        xlsx_checkbox_geometries(@utf8.decode_lossy(bytes[:], ignore_bom=true))
      } catch { _ => Map([]) }
    None => Map([])
  }
  if root.name != "wsDr" ||
    (checkbox_geometries.is_empty() && !xlsx_draw_needs_extended(root)) {
    return None
  }
  let drawing : XlsxPlainDrawing = {
    checkbox_geometries,
    pictures: [],
    hidden: [],
    fills: [],
    strokes: [],
    no_fills: [],
    dashes: [],
    arrows: Map([]),
    geometries: [],
    adjustments: [],
    extra_adjustments: [],
    texts: [],
    text_frames: Map([]),
    text_theme: self.xlsx_shape_font_theme() catch { _ => None },
    chart_models: Map([]),
    picture_placements: Map([]),
    image_reference_only_pictures: [],
    chart_ex_tiles: Map([]),
    enable_chart_ex_tiles,
  }
  for child in root.children {
    if child.name == "oneCellAnchor" || child.name == "twoCellAnchor" ||
      child.name == "absoluteAnchor" {
      self.xlsx_draw_anchor(
        part, child, theme_colors, theme_alphas, drawing, events, chart_options,
      ) catch {
        _ => ()
      }
    } else if child.name == "AlternateContent" {
      for choice in child.children {
        if choice.name == "Choice" {
          for anchor in choice.children {
            if anchor.name == "oneCellAnchor" ||
              anchor.name == "twoCellAnchor" ||
              anchor.name == "absoluteAnchor" {
              self.xlsx_draw_anchor(
                part, anchor, theme_colors, theme_alphas, drawing, events, chart_options,
              ) catch {
                _ => ()
              }
            }
          }
        }
      }
    }
  }
  if drawing.pictures.is_empty() {
    None
  } else {
    Some(drawing)
  }
}

///|
fn xlsx_draw_parse_int(value : String) -> Int64 {
  let parsed = @string.parse_int(value) catch { _ => 0 }
  parsed.to_int64()
}

///|
fn xlsx_draw_int_text(node : XlsxDrawNode) -> Int64 {
  xlsx_draw_parse_int(node.text.trim().to_owned())
}

///|
fn xlsx_draw_emu(value : Int64) -> Double {
  value.to_double() / 12700.0
}

///|
fn xlsx_draw_get_attr_int(node : XlsxDrawNode, name : String) -> Int64 {
  xlsx_draw_parse_int(xlsx_draw_attr(node, name))
}

///|
fn XlsxWorkbook::xlsx_draw_anchor(
  self : XlsxWorkbook,
  part : String,
  anchor : XlsxDrawNode,
  theme_colors : Map[Int32, XlsxRgb],
  theme_alphas : Map[Int32, Double],
  drawing : XlsxPlainDrawing,
  events : Array[(String, String)],
  chart_options : @drawingml.ChartRenderOptions,
) -> Unit raise {
  let kind = match anchor.name {
    "twoCellAnchor" => 0
    "oneCellAnchor" => 1
    "absoluteAnchor" => 2
    _ => -1
  }
  if kind < 0 {
    return
  }
  let mut from_row = -1
  let mut from_column = -1
  let mut to_row = -1
  let mut to_column = -1
  let mut from_x_offset = 0.0
  let mut from_y_offset = 0.0
  let mut to_x_offset = 0.0
  let mut to_y_offset = 0.0
  let mut x = 0.0
  let mut y = 0.0
  let mut width = -1.0
  let mut height = -1.0
  match xlsx_draw_child(anchor, "from") {
    Some(from) => {
      from_column = xlsx_draw_child_text_or_zero(from, "col").to_int()
      from_row = xlsx_draw_child_text_or_zero(from, "row").to_int()
      from_x_offset = xlsx_draw_emu(
        xlsx_draw_child_text_or_zero(from, "colOff"),
      )
      from_y_offset = xlsx_draw_emu(
        xlsx_draw_child_text_or_zero(from, "rowOff"),
      )
    }
    None => ()
  }
  match xlsx_draw_child(anchor, "to") {
    Some(to) => {
      to_column = xlsx_draw_child_text_or_zero(to, "col").to_int()
      to_row = xlsx_draw_child_text_or_zero(to, "row").to_int()
      to_x_offset = xlsx_draw_emu(
        xlsx_draw_child_text_or_zero(to, "colOff"),
      )
      to_y_offset = xlsx_draw_emu(
        xlsx_draw_child_text_or_zero(to, "rowOff"),
      )
    }
    None => ()
  }
  match xlsx_draw_child(anchor, "pos") {
    Some(pos) => {
      x = xlsx_draw_emu(xlsx_draw_get_attr_int(pos, "x"))
      y = xlsx_draw_emu(xlsx_draw_get_attr_int(pos, "y"))
    }
    None => ()
  }
  match xlsx_draw_child(anchor, "ext") {
    Some(ext) => {
      width = xlsx_draw_emu(xlsx_draw_get_attr_int(ext, "cx"))
      height = xlsx_draw_emu(xlsx_draw_get_attr_int(ext, "cy"))
    }
    None => ()
  }
  for child in anchor.children {
    if child.name == "pic" {
      self.xlsx_draw_picture(
        part, child, kind, from_row, from_column, to_row, to_column,
        from_x_offset, from_y_offset, to_x_offset, to_y_offset, x, y, width, height,
        drawing,
      )
    } else if child.name == "sp" {
      self.xlsx_draw_shape(
        part, child, kind, from_row, from_column, to_row, to_column,
        from_x_offset, from_y_offset, to_x_offset, to_y_offset, x, y, width, height,
        theme_colors, theme_alphas, drawing, events,
      )
    } else if child.name == "graphicFrame" {
      self.xlsx_draw_chart_frame(
        part, child, kind, from_row, from_column, to_row, to_column, from_x_offset,
        from_y_offset, to_x_offset, to_y_offset, x, y, width, height, drawing, events,
        chart_options,
      )
    }
  }
}

///|
fn xlsx_draw_child_text_or_zero(node : XlsxDrawNode, name : String) -> Int64 {
  match xlsx_draw_child(node, name) {
    Some(child) => xlsx_draw_int_text(child)
    None => 0L
  }
}

///|
fn XlsxWorkbook::xlsx_draw_picture(
  self : XlsxWorkbook,
  part : String,
  pic : XlsxDrawNode,
  kind : Int32,
  from_row : Int32,
  from_column : Int32,
  to_row : Int32,
  to_column : Int32,
  from_x_offset : Double,
  from_y_offset : Double,
  to_x_offset : Double,
  to_y_offset : Double,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  drawing : XlsxPlainDrawing,
) -> Unit {
  let blip_fill = match xlsx_draw_child(pic, "blipFill") {
    Some(value) => value
    None => return
  }
  let blip = match xlsx_draw_child(blip_fill, "blip") {
    Some(value) => value
    None => return
  }
  let id = xlsx_draw_attr(blip, "embed")
  if id == "" {
    return
  }
  let mut target = ""
  for rel in self.ooxml_package.relationships(part) {
    if rel.id == id {
      target = rel.target
    }
  }
  if target == "" {
    return
  }
  let image = self.ooxml_package.read(target) catch { _ => return }
  let mut description = ""
  match xlsx_draw_child(pic, "nvPicPr") {
    Some(nv) =>
      match xlsx_draw_child(nv, "cNvPr") {
        Some(cnv) => description = xlsx_draw_attr(cnv, "descr")
        None => ()
      }
    None => ()
  }
  drawing.pictures.push({
    kind, from_row, from_column, to_row, to_column,
    from_x_offset, from_y_offset, to_x_offset, to_y_offset,
    x, y, width, height, description, image, alpha: None,
    fill_left: 0.0, fill_top: 0.0, fill_right: 0.0, fill_bottom: 0.0,
    crop_left: 0.0, crop_top: 0.0, crop_right: 0.0, crop_bottom: 0.0,
    image_width: 0.0, image_height: 0.0,
    flip_horizontal: false, flip_vertical: false, rotation: 0,
    frame_width: 0.0, frame_height: 0.0,
  })
  drawing.hidden.push(false)
  drawing.fills.push(None)
  drawing.strokes.push(None)
  drawing.no_fills.push(false)
  drawing.dashes.push("")
  drawing.geometries.push("rect")
  drawing.adjustments.push(None)
  drawing.extra_adjustments.push(Map([]))
  drawing.texts.push([])
}

///|
fn xlsx_draw_node_color(
  node : XlsxDrawNode,
  theme : Map[Int32, XlsxRgb],
  alphas : Map[Int32, Double],
) -> UInt32? {
  let value = xlsx_draw_attr(node, "val")
  if node.name == "schemeClr" {
    let mapped = match value {
      "bg1" => "lt1"
      "tx1" => "dk1"
      "bg2" => "lt2"
      "tx2" => "dk2"
      _ => value
    }
    let slot = xlsx_theme_slot(mapped)
    let color = match theme.get(slot) {
      Some(color) => color
      None => return None
    }
    let red = (color.red * 255.0 + 0.5).to_int().reinterpret_as_uint()
    let green = (color.green * 255.0 + 0.5).to_int().reinterpret_as_uint()
    let blue = (color.blue * 255.0 + 0.5).to_int().reinterpret_as_uint()
    let alpha = Double::max(
      0.0, Double::min(1.0, alphas.get(slot).unwrap_or(1.0)),
    )
    return Some((red << 24) | (green << 16) | (blue << 8) | (alpha * 255.0).round().to_uint())
  }
  if node.name == "srgbClr" || node.name == "sysClr" {
    let hex = if node.name == "sysClr" {
      let last = xlsx_draw_attr(node, "lastClr")
      if last != "" {
        last
      } else if ["window", "btnHighlight", "highlightText", "menu", "info"].contains(value) {
        "FFFFFF"
      } else {
        "000000"
      }
    } else {
      value
    }
    match xlsx_theme_hex(hex) {
      Some(color) =>
        return Some(
          ((color.red * 255.0).round().to_uint() << 24) |
          ((color.green * 255.0).round().to_uint() << 16) |
          ((color.blue * 255.0).round().to_uint() << 8) |
          255U,
        )
      None => return None
    }
  }
  if node.name == "prstClr" {
    match xlsx_shape_preset_color(value) {
      Some(color) => return Some((color << 8) | 255U)
      None => return None
    }
  }
  None
}

///|
fn xlsx_draw_open_arrow(line : XlsxDrawNode, end : String) -> @sheet.GridOpenArrow? {
  guard xlsx_draw_child(line, end) is Some(node) &&
    xlsx_draw_attr(node, "type") == "arrow" else { return None }
  let size = fn(attr : String) -> @sheet.GridArrowSize {
    match xlsx_draw_attr(node, attr) {
      "sm" => Small
      "lg" => Large
      _ => Medium
    }
  }
  Some({ width: size("w"), length: size("len") })
}

///|
fn xlsx_draw_shape_style(
  sp_pr : XlsxDrawNode,
  theme : Map[Int32, XlsxRgb],
  alphas : Map[Int32, Double],
) -> (UInt32?, Bool, (UInt32, Double)?, String, String, Int64?, Map[String, Int64]) {
  let mut fill : UInt32? = None
  let mut no_fill = false
  let mut stroke : (UInt32, Double)? = None
  let mut geometry = "rect"
  let mut dash = ""
  let mut adjustment : Int64? = None
  let extra : Map[String, Int64] = Map([])
  for child in sp_pr.children {
    if child.name == "solidFill" {
      for color_node in child.children {
        match xlsx_draw_node_color(color_node, theme, alphas) {
          Some(color) => fill = Some(color)
          None => ()
        }
        break
      }
    } else if child.name == "noFill" {
      no_fill = true
    } else if child.name == "prstGeom" {
      geometry = xlsx_draw_attr(child, "prst")
      if geometry == "" {
        geometry = "rect"
      }
      match xlsx_draw_child(child, "avLst") {
        Some(av) =>
          for gd in xlsx_draw_children(av, "gd") {
            let name = xlsx_draw_attr(gd, "name")
            let formula = xlsx_draw_attr(gd, "fmla")
            let value = if formula.has_prefix("val ") {
              xlsx_draw_parse_int(
                formula.unsafe_substring(start=4, end=formula.length()),
              )
            } else {
              -1L
            }
            if value >= 0L {
              if name == "adj" {
                adjustment = Some(value)
              } else if name != "" {
                extra[name] = value
              }
            }
          }
        None => ()
      }
    } else if child.name == "ln" {
      let line_width = match xlsx_int(xlsx_draw_attr(child, "w")) {
        Some(value) if value >= 0L => xlsx_drawing_stroke_width(value)
        _ => 0.75
      }
      let mut line_color : UInt32? = None
      for inner in child.children {
        if inner.name == "solidFill" {
          for color_node in inner.children {
            line_color = xlsx_draw_node_color(color_node, theme, alphas)
            break
          }
        } else if inner.name == "prstDash" {
          dash = xlsx_draw_attr(inner, "val")
        }
      }
      match line_color {
        Some(color) => stroke = Some((color, line_width))
        None => ()
      }
    }
  }
  (fill, no_fill, stroke, geometry, dash, adjustment, extra)
}

///|
fn XlsxWorkbook::xlsx_draw_shape(
  _self : XlsxWorkbook,
  part : String,
  sp : XlsxDrawNode,
  kind : Int32,
  from_row : Int32,
  from_column : Int32,
  to_row : Int32,
  to_column : Int32,
  from_x_offset : Double,
  from_y_offset : Double,
  to_x_offset : Double,
  to_y_offset : Double,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  theme_colors : Map[Int32, XlsxRgb],
  theme_alphas : Map[Int32, Double],
  drawing : XlsxPlainDrawing,
  events : Array[(String, String)],
) -> Unit {
  let _ = part
  let mut description = ""
  match xlsx_draw_child(sp, "nvSpPr") {
    Some(nv) =>
      match xlsx_draw_child(nv, "cNvPr") {
        Some(cnv) => description = xlsx_draw_attr(cnv, "descr")
        None => ()
      }
    None => ()
  }
  let mut fill : UInt32? = None
  let mut no_fill = false
  let mut stroke : (UInt32, Double)? = None
  let mut geometry = "rect"
  let mut dash = ""
  let mut adjustment : Int64? = None
  let mut extra : Map[String, Int64] = Map([])
  let mut flip_horizontal = false
  let mut flip_vertical = false
  match xlsx_draw_child(sp, "spPr") {
    Some(sp_pr) => {
      let (f, nf, s, g, d, a, e) = xlsx_draw_shape_style(
        sp_pr, theme_colors, theme_alphas,
      )
      fill = f
      no_fill = nf
      stroke = s
      geometry = g
      dash = d
      adjustment = a
      extra = e
      if geometry == "line" {
        no_fill = true
        if stroke is Some(_) && xlsx_draw_child(sp_pr, "ln") is Some(line) {
          let head = xlsx_draw_open_arrow(line, "headEnd")
          let tail = xlsx_draw_open_arrow(line, "tailEnd")
          if head is Some(_) || tail is Some(_) {
            drawing.arrows[drawing.pictures.length()] = (head, tail)
          }
        }
        if xlsx_draw_child(sp_pr, "xfrm") is Some(transform) {
          let flip_h = xlsx_draw_attr(transform, "flipH")
          let flip_v = xlsx_draw_attr(transform, "flipV")
          flip_horizontal = flip_h == "1" || flip_h == "true"
          flip_vertical = flip_v == "1" || flip_v == "true"
        }
      }
    }
    None => ()
  }
  if xlsx_checkbox_geometry(sp, drawing.checkbox_geometries) is Some(checkbox) {
    geometry = checkbox
    fill = None
    no_fill = true
    stroke = None
    dash = ""
    adjustment = None
    extra = Map([])
  }
  if stroke is Some(_) && fill is None && !no_fill {
    return
  }
  if dash != "" && fill is None && !no_fill {
    return
  }
  if xlsx_draw_child(sp, "txBody") is Some(body) &&
    xlsx_draw_shape_text(body, events, theme=drawing.text_theme) is Some(frame) {
    drawing.text_frames[drawing.pictures.length()] = frame
  }
  drawing.pictures.push({
    kind, from_row, from_column, to_row, to_column,
    from_x_offset, from_y_offset, to_x_offset, to_y_offset,
    x, y, width, height, description,
    image: Bytes::make(0, b'\x00'), alpha: None,
    fill_left: 0.0, fill_top: 0.0, fill_right: 0.0, fill_bottom: 0.0,
    crop_left: 0.0, crop_top: 0.0, crop_right: 0.0, crop_bottom: 0.0,
    image_width: 0.0, image_height: 0.0,
    flip_horizontal, flip_vertical, rotation: 0,
    frame_width: 0.0, frame_height: 0.0,
  })
  drawing.hidden.push(false)
  drawing.fills.push(if no_fill { None } else { fill })
  drawing.strokes.push(stroke)
  drawing.no_fills.push(no_fill)
  drawing.dashes.push(dash)
  drawing.geometries.push(geometry)
  drawing.adjustments.push(adjustment)
  drawing.extra_adjustments.push(extra)
  drawing.texts.push([])
}

///|
fn xlsx_draw_chart_preview(data : XlsxDrawNode) -> XlsxDrawNode? {
  let pending = [data]
  while pending.pop() is Some(node) {
    if node.name == "pic" {
      return Some(node)
    }
    for index in 0..<node.children.length() {
      pending.push(node.children[node.children.length() - index - 1])
    }
  }
  None
}

///|
priv struct XlsxChartPreview {
  image : Bytes
  alpha : Float?
  fill : (Double, Double, Double, Double)
  crop : (Double, Double, Double, Double)
  image_size : (Double, Double)
  empty_crop : Bool
  tile : @sheet.GridChartExTile?
  description : String
  draw_box : (Double, Double, Double, Double)?
  rotation : Int32
  flip_horizontal : Bool
  flip_vertical : Bool
}

///|
fn xlsx_preview_box(xf : XlsxDrawNode) -> (Double, Double, Double, Double)? {
  guard xlsx_draw_child(xf, "ext") is Some(ext) else { return None }
  let w = xlsx_draw_emu(xlsx_draw_get_attr_int(ext, "cx"))
  let h = xlsx_draw_emu(xlsx_draw_get_attr_int(ext, "cy"))
  guard w > 0 && h > 0 else { return None }
  let (x, y) = match xlsx_draw_child(xf, "off") {
    Some(offset) =>
      (
        xlsx_draw_emu(xlsx_draw_get_attr_int(offset, "x")),
        xlsx_draw_emu(xlsx_draw_get_attr_int(offset, "y")),
      )
    None => (0.0, 0.0)
  }
  if [x, y, w, h].any(v => v.abs() > 1000000000000.0) {
    None
  } else {
    Some((x, y, w, h))
  }
}

///|
fn xlsx_preview_insets(
  rect : XlsxDrawNode?,
) -> (Double, Double, Double, Double) {
  guard rect is Some(rect) else { return (0.0, 0.0, 0.0, 0.0) }
  let inset = side => {
    xlsx_drawing_fraction(xlsx_draw_attr(rect, side)).unwrap_or(0.0)
  }
  (inset("l"), inset("t"), inset("r"), inset("b"))
}

///|
fn xlsx_chart_preview_number(
  node : XlsxDrawNode,
  name : String,
  default : Double,
  read : (String) -> Double?,
) -> Double? {
  for (key, value) in node.attrs {
    if key == name {
      return read(value)
    }
  }
  Some(default)
}

///|
fn xlsx_chart_preview_offset(raw : String) -> Double? {
  let text = raw.trim().to_owned()
  let mut number = text
  let mut points_per_unit = None
  for (unit, factor) in [
    ("pt", 1.0), ("in", 72.0), ("cm", 72.0 / 2.54), ("mm", 72.0 / 25.4),
    ("pc", 12.0), ("pi", 12.0),
  ] {
    if text.has_suffix(unit) {
      number = text[:text.length() - unit.length()].to_owned()
      points_per_unit = Some(factor)
      break
    }
  }
  let value = @string.parse_double(number) catch { _ => return None }
  let points = match points_per_unit {
    Some(factor) => value * factor
    None => value / 12700.0
  }
  if points.abs() <= 1000000000000.0 { Some(points) } else { None }
}

///|
fn xlsx_chart_preview_tile(
  pic : XlsxDrawNode,
  fill : XlsxDrawNode,
  blip : XlsxDrawNode,
  image : Bytes,
) -> (@sheet.GridChartExTile, (Double, Double))? {
  guard xlsx_draw_child(fill, "tile") is Some(tile) &&
    xlsx_draw_child(pic, "spPr") is Some(props) &&
    xlsx_draw_child(props, "prstGeom") is Some(geometry) &&
    xlsx_draw_attr(geometry, "prst") == "rect" &&
    blip.children.all(effect => effect.name == "alphaModFix") &&
    xlsx_crop_image_size(image) is Some(size) else {
    return None
  }
  guard xlsx_chart_preview_number(tile, "sx", 1.0, xlsx_drawing_fraction)
    is Some(scale_x) &&
    xlsx_chart_preview_number(tile, "sy", 1.0, xlsx_drawing_fraction)
    is Some(scale_y) &&
    xlsx_chart_preview_number(tile, "tx", 0.0, xlsx_chart_preview_offset)
    is Some(offset_x) &&
    xlsx_chart_preview_number(tile, "ty", 0.0, xlsx_chart_preview_offset)
    is Some(offset_y) else {
    return None
  }
  if xlsx_draw_child(blip, "alphaModFix") is Some(alpha) {
    guard xlsx_chart_preview_number(alpha, "amt", 1.0, xlsx_drawing_fraction)
      is Some(opacity) &&
      opacity >= 0.0 &&
      opacity <= 1.0 else {
      return None
    }
  }
  let align = xlsx_draw_attr(tile, "algn")
  let alignment = if align == "" { "tl" } else { align }
  guard [scale_x, scale_y, offset_x, offset_y].all(value => {
    value.abs() <= 1000000000000.0
  }) &&
    ["tl", "t", "tr", "l", "ctr", "r", "bl", "b", "br"].contains(alignment) else {
    return None
  }
  Some(({ scale_x, scale_y, offset_x, offset_y, alignment, }, size))
}

///|
fn XlsxWorkbook::xlsx_load_chart_preview(
  self : XlsxWorkbook,
  part : String,
  pic : XlsxDrawNode,
  events : Array[(String, String)],
  enable_chart_ex_tiles : Bool,
) -> XlsxChartPreview? {
  guard xlsx_draw_child(pic, "blipFill") is Some(fill) &&
    xlsx_draw_child(fill, "blip") is Some(blip) else {
    return None
  }
  let embed = xlsx_draw_attr(blip, "embed")
  let id = if embed != "" { embed } else { xlsx_draw_attr(blip, "link") }
  guard id != "" && self.ooxml_package.target(part, id) is Some(rel) else {
    return None
  }
  if rel.external {
    events.push(("extimg", "linked (external) images are not embedded"))
    return None
  }
  let image = self.ooxml_package.read(rel.target) catch {
    @ooxml.InvalidOoxml(message) => {
      events.push(
        ("image:" + rel.target, "image " + rel.target + ": " + message),
      )
      return None
    }
  }
  guard xlsx_picture_image_format(image) else {
    events.push(
      ("imgfmt:" + rel.target, "unsupported image format (" + rel.target + ")"),
    )
    return None
  }
  let alpha = xlsx_draw_child(blip, "alphaModFix").map(node => {
    let amount = xlsx_drawing_fraction(xlsx_draw_attr(node, "amt")).unwrap_or(
      1.0,
    )
    Float::from_double(amount.max(0.0).min(1.0))
  })
  let tile = if enable_chart_ex_tiles {
    xlsx_chart_preview_tile(pic, fill, blip, image)
  } else {
    None
  }
  let insets = if tile is Some(_) {
    (0.0, 0.0, 0.0, 0.0)
  } else {
    xlsx_preview_insets(
      xlsx_draw_child(fill, "stretch").bind(node => {
        xlsx_draw_child(node, "fillRect")
      }),
    )
  }
  let (l, t, r, b) = insets
  guard l >= 0 && t >= 0 && r >= 0 && b >= 0 && l + r <= 1 && t + b <= 1 else {
    return None
  }
  let crop = xlsx_preview_insets(xlsx_draw_child(fill, "srcRect"))
  let (crop, image_size, empty_crop) = if tile is Some((_, size)) {
    ((0.0, 0.0, 0.0, 0.0), size, false)
  } else if crop == (0.0, 0.0, 0.0, 0.0) {
    (crop, (0.0, 0.0), false)
  } else if xlsx_crop_image_size(image) is Some((w, h)) {
    let (l, t, r, b) = crop
    let empty_crop = Double::min((1.0 - r) * w, w) <= Double::max(l * w, 0.0) ||
      Double::min((1.0 - b) * h, h) <= Double::max(t * h, 0.0)
    if empty_crop && xlsx_draw_child(fill, "tile") is None {
      // Go registers a valid image before evaluating its stretch source window.
      ((0.0, 0.0, 0.0, 0.0), (w, h), true)
    } else {
      guard [l, t, r, b].all(value => value >= -1 && value < 1) &&
        l + r < 1 &&
        t + b < 1 else {
        return None
      }
      (crop, (w, h), false)
    }
  } else {
    // Without intrinsic dimensions (for example AVIF), draw the full image.
    ((0.0, 0.0, 0.0, 0.0), (0.0, 0.0), false)
  }
  let description = match xlsx_draw_child(pic, "nvPicPr") {
    Some(props) =>
      match xlsx_draw_child(props, "cNvPr") {
        Some(meta) => xlsx_draw_attr(meta, "descr")
        None => ""
      }
    None => ""
  }
  let xf = match xlsx_draw_child(pic, "spPr") {
    Some(props) => xlsx_draw_child(props, "xfrm")
    None => None
  }
  let mut draw_box : (Double, Double, Double, Double)? = None
  let mut rotation = 0
  let mut horizontal = false
  let mut vertical = false
  if xf is Some(xf) {
    draw_box = xlsx_preview_box(xf)
    if draw_box is Some(_) {
      rotation = (xlsx_draw_get_attr_int(xf, "rot") % 21600000L).to_int()
      let flip_h = xlsx_draw_attr(xf, "flipH")
      let flip_v = xlsx_draw_attr(xf, "flipV")
      horizontal = flip_h == "1" || flip_h == "true"
      vertical = flip_v == "1" || flip_v == "true"
    }
  }
  Some({
    image,
    alpha,
    fill: insets,
    crop,
    image_size,
    empty_crop,
    tile: tile.map(value => value.0),
    description,
    draw_box,
    rotation,
    flip_horizontal: horizontal,
    flip_vertical: vertical,
  })
}

///|
fn XlsxWorkbook::xlsx_draw_chart_frame(
  self : XlsxWorkbook,
  part : String,
  frame : XlsxDrawNode,
  kind : Int32,
  from_row : Int32,
  from_column : Int32,
  to_row : Int32,
  to_column : Int32,
  from_x_offset : Double,
  from_y_offset : Double,
  to_x_offset : Double,
  to_y_offset : Double,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  drawing : XlsxPlainDrawing,
  events : Array[(String, String)],
  chart_options : @drawingml.ChartRenderOptions,
) -> Unit raise {
  let graphic = match xlsx_draw_child(frame, "graphic") {
    Some(value) => value
    None => return
  }
  let data = match xlsx_draw_child(graphic, "graphicData") {
    Some(value) => value
    None => return
  }
  let uri = xlsx_draw_attr(data, "uri")
  let chart_ex = uri ==
    "http://schemas.microsoft.com/office/drawing/2014/chartex"
  let preview = if chart_ex {
    match xlsx_draw_chart_preview(data) {
      Some(pic) =>
        self.xlsx_load_chart_preview(
          part, pic, events, drawing.enable_chart_ex_tiles,
        )
      None => {
        events.push(
          ("frame:" + uri, "graphic frame content " + uri + " is not supported"),
        )
        None
      }
    }
  } else {
    None
  }
  let target = if chart_ex {
    ""
  } else {
    guard xlsx_draw_child(data, "chart") is Some(chart) else { return }
    let id = xlsx_draw_attr(chart, "id")
    guard id != "" && self.ooxml_package.target(part, id) is Some(rel) else { return }
    rel.target
  }
  // Fixed Go includes the declared drawing anchor in the worksheet extent,
  // independently of the chart or preview that can be drawn there.
  let (to_row, to_column) = if width > 0.0 && height > 0.0 && kind == 1 {
    (
      (from_row.to_double() + (height / 15.0).trunc() + 1.0)
      .max(0.0)
      .min(1048575.0)
      .to_int(),
      (from_column.to_double() + (width / 48.0).trunc() + 1.0)
      .max(0.0)
      .min(16383.0)
      .to_int(),
    )
  } else if width > 0.0 && height > 0.0 && kind == 2 {
    (
      (((y + height) / 15.0).trunc() + 1.0).max(0.0).min(1048575.0).to_int(),
      (((x + width) / 48.0).trunc() + 1.0).max(0.0).min(16383.0).to_int(),
    )
  } else {
    (to_row, to_column)
  }
  let width = if width <= 0.0 { 340.0 } else { width }
  let height = if height <= 0.0 { 198.0 } else { height }
  // Suppress the legacy SVG only when the shared layout fits these dimensions
  // with the same font metrics as the renderer.
  let shared = if chart_ex {
    None
  } else {
    self
    .xlsx_shared_chart_model(target, embedded=true)
    .filter(chart => {
      @drawingml.chart_fits(chart, width, chart_options, height~) catch {
        _ => false
      }
    })
  }
  let image = match shared {
    Some(model) => {
      drawing.chart_models[drawing.pictures.length()] = model
      b""
    }
    // Keep the anchor's extent without creating an empty SVG image part.
    None if chart_ex => preview.map(p => p.image).unwrap_or(b"")
    None => {
      let svg = self.xlsx_chart_svg(target, width, height)
      @utf8.encode(svg)
    }
  }
  if preview is Some(pic) && pic.tile is Some(tile) {
    drawing.chart_ex_tiles[drawing.pictures.length()] = tile
  }
  if preview is Some(pic) && pic.empty_crop {
    drawing.image_reference_only_pictures.push(drawing.pictures.length())
  }
  if preview is Some(pic) && pic.draw_box is Some(box) {
    drawing.picture_placements[drawing.pictures.length()] = {
      box,
      frame: xlsx_draw_child(frame, "xfrm").bind(xlsx_preview_box),
    }
  }
  let (fill_left, fill_top, fill_right, fill_bottom) = preview
    .map(pic => pic.fill)
    .unwrap_or((0.0, 0.0, 0.0, 0.0))
  let (crop_left, crop_top, crop_right, crop_bottom) = preview
    .map(pic => pic.crop)
    .unwrap_or((0.0, 0.0, 0.0, 0.0))
  let (image_width, image_height) = preview
    .map(pic => pic.image_size)
    .unwrap_or((width, height))
  drawing.pictures.push({
    kind,
    from_row,
    from_column,
    to_row,
    to_column,
    from_x_offset,
    from_y_offset,
    to_x_offset,
    to_y_offset,
    x,
    y,
    width,
    height,
    description: match preview {
      Some(pic) => {
        let description = xlsx_draw_child(frame, "nvGraphicFramePr")
          .bind(meta => xlsx_draw_child(meta, "cNvPr"))
          .map(meta => xlsx_draw_attr(meta, "descr").trim().to_owned())
          .unwrap_or("")
        if description == "" {
          pic.description
        } else {
          description
        }
      }
      None if chart_ex || shared is Some(_) => ""
      None => "Chart"
    },
    image,
    alpha: preview.bind(pic => pic.alpha),
    fill_left,
    fill_top,
    fill_right,
    fill_bottom,
    crop_left,
    crop_top,
    crop_right,
    crop_bottom,
    image_width,
    image_height,
    flip_horizontal: preview.map(pic => pic.flip_horizontal).unwrap_or(false),
    flip_vertical: preview.map(pic => pic.flip_vertical).unwrap_or(false),
    rotation: preview.map(pic => pic.rotation).unwrap_or(0),
    frame_width: 0.0,
    frame_height: 0.0,
  })
  drawing.hidden.push(chart_ex && preview is None)
  drawing.fills.push(None)
  drawing.strokes.push(None)
  drawing.no_fills.push(false)
  drawing.dashes.push("")
  drawing.geometries.push("rect")
  drawing.adjustments.push(None)
  drawing.extra_adjustments.push(Map([]))
  drawing.texts.push(
    if chart_ex || shared is Some(_) {
      []
    } else {
      self.xlsx_chart_labels(target)
    },
  )
}

///|
fn xlsx_shape_run_attr(
  rpr : XlsxDrawNode?,
  defaults : XlsxDrawNode?,
  name : String,
) -> String {
  if rpr is Some(node) {
    let value = xlsx_draw_attr(node, name)
    if value != "" {
      return value
    }
  }
  defaults.map(node => xlsx_draw_attr(node, name)).unwrap_or("")
}

///|
fn xlsx_shape_run_child(
  rpr : XlsxDrawNode?,
  defaults : XlsxDrawNode?,
  name : String,
) -> XlsxDrawNode? {
  if rpr is Some(node) && xlsx_draw_child(node, name) is Some(child) {
    return Some(child)
  }
  defaults.bind(node => xlsx_draw_child(node, name))
}

///|
fn XlsxWorkbook::xlsx_shape_font_theme(
  self : XlsxWorkbook,
) -> XlsxDrawNode? raise {
  guard self.ooxml_package.relationship_of_type(self.part, "/theme") is Some(rel) &&
    !rel.external else {
    return None
  }
  let bytes = self.ooxml_package.read(rel.target)
  let xml = @utf8.decode_lossy(bytes[:], ignore_bom=true)
  if xml.contains("<!ENTITY") {
    return None
  }
  xlsx_draw_child(xlsx_draw_parse(xml), "themeElements").bind(node => {
    xlsx_draw_child(node, "fontScheme")
  })
}

///|
fn xlsx_shape_font_script(language : String) -> String {
  let language = language.to_lower()
  if language.has_prefix("ja") {
    "Jpan"
  } else if language.has_prefix("ko") {
    "Hang"
  } else if ["zh-tw", "zh-hk", "zh-mo", "zh-hant"].any(prefix => {
      language.has_prefix(prefix)
    }) {
    "Hant"
  } else if language.has_prefix("zh") {
    "Hans"
  } else {
    ""
  }
}

///|
fn xlsx_shape_theme_family(
  theme : XlsxDrawNode?,
  name : String,
  script : String,
) -> String {
  let (group, attribute, fallback) = match name {
    "+mj-lt" => ("majorFont", "latin", "Calibri Light")
    "+mn-lt" => ("minorFont", "latin", "Calibri")
    "+mj-ea" => ("majorFont", "ea", "")
    "+mn-ea" => ("minorFont", "ea", "")
    "+mj-cs" => ("majorFont", "cs", "")
    "+mn-cs" => ("minorFont", "cs", "")
    _ => return name
  }
  guard theme.bind(node => xlsx_draw_child(node, group)) is Some(scheme) else {
    return fallback
  }
  let value = xlsx_draw_child(scheme, attribute)
    .map(node => xlsx_draw_attr(node, "typeface"))
    .unwrap_or("")
  if value != "" {
    return value
  }
  if attribute == "latin" {
    return fallback
  }
  for font in xlsx_draw_children(scheme, "font") {
    if xlsx_draw_attr(font, "script") == script {
      return xlsx_draw_attr(font, "typeface")
    }
  }
  fallback
}

///|
fn xlsx_draw_shape_text(
  body : XlsxDrawNode,
  events : Array[(String, String)],
  theme~ : XlsxDrawNode? = None,
) -> (@sheet.GridShapeTextFrame, Bool)? {
  let properties = xlsx_draw_child(body, "bodyPr")
  let inset = fn(name : String, fallback : Double) {
    let value = properties.map(node => xlsx_draw_attr(node, name)).unwrap_or("")
    if value == "" {
      fallback
    } else {
      xlsx_draw_emu(xlsx_draw_parse_int(value))
    }
  }
  let paragraphs : Array[@sheet.GridShapeParagraph] = []
  for paragraph in xlsx_draw_children(body, "p") {
    let props = xlsx_draw_child(paragraph, "pPr")
    let align = props.map(node => xlsx_draw_attr(node, "algn")).unwrap_or("")
    let defaults = props.bind(node => xlsx_draw_child(node, "defRPr"))
    let runs : Array[@sheet.GridShapeFontRun] = []
    for child in paragraph.children {
      if child.name == "r" || child.name == "fld" || child.name == "br" {
        let text = if child.name == "br" {
          "\n"
        } else {
          xlsx_draw_all_text(child)
        }
        if text == "" {
          continue
        }
        let rpr = xlsx_draw_child(child, "rPr")
        let size = xlsx_draw_parse_int(xlsx_shape_run_attr(rpr, defaults, "sz"))
        let color = xlsx_shape_run_child(rpr, defaults, "solidFill")
          .bind(node => node.children.get(0))
          .bind(node => xlsx_draw_node_color(node, Map([]), Map([])))
          .unwrap_or(0x000000ffU)
        let language = xlsx_shape_run_attr(rpr, defaults, "lang")
        let mut script = xlsx_shape_font_script(language)
        if script == "" {
          script = xlsx_shape_font_script(
            xlsx_shape_run_attr(rpr, defaults, "altLang"),
          )
          if script == "" {
            script = "Jpan"
          }
        }
        let font = fn(kind : String, fallback : String) {
          let name = xlsx_shape_run_child(rpr, defaults, kind)
            .map(node => xlsx_draw_attr(node, "typeface"))
            .unwrap_or("")
          xlsx_shape_theme_family(
            theme,
            if name == "" {
              fallback
            } else {
              name
            },
            script,
          )
        }
        runs.push({
          style: {
            text,
            size: if size > 0L {
              size.to_double() / 100.0
            } else {
              18.0
            },
            bold: ["1", "true", "on"].contains(
              xlsx_shape_run_attr(rpr, defaults, "b"),
            ),
            italic: ["1", "true", "on"].contains(
              xlsx_shape_run_attr(rpr, defaults, "i"),
            ),
            color,
          },
          latin: font("latin", "+mn-lt"),
          east_asian: font("ea", "+mn-ea"),
          language,
        })
      } else if child.name == "m" {
        let warning = "no font with a MATH table (such as STIX Two Math or Cambria Math) is available; formulas are laid out with the text font"
        if !events.any(event => event.1 == warning) {
          events.push(("", warning))
        }
        for run in xlsx_draw_math_runs(child) {
          runs.push({ style: run, latin: "", east_asian: "", language: "", })
        }
      }
    }
    if !runs.is_empty() {
      paragraphs.push({ align, runs, })
    }
  }
  if paragraphs.is_empty() {
    return None
  }
  let clip_vertical = properties
    .map(node => xlsx_draw_attr(node, "vertOverflow"))
    .unwrap_or("") == "clip"
  Some(({
    paragraphs,
    insets: (
      inset("lIns", 7.2),
      inset("tIns", 3.6),
      inset("rIns", 7.2),
      inset("bIns", 3.6),
    ),
    anchor: properties.map(node => xlsx_draw_attr(node, "anchor")).unwrap_or(""),
    wrap: properties.map(node => xlsx_draw_attr(node, "wrap")).unwrap_or("") !=
    "none",
  }, clip_vertical))
}

///|
fn xlsx_draw_math_size(node : XlsxDrawNode) -> Double {
  for child in node.children {
    if child.name == "rPr" {
      let parsed = xlsx_draw_parse_int(xlsx_draw_attr(child, "sz"))
      if parsed > 0L {
        return parsed.to_double() / 100.0
      }
    }
    let inner = xlsx_draw_math_size(child)
    if inner > 0.0 {
      return inner
    }
  }
  0.0
}

///|
fn xlsx_draw_math_runs(
  node : XlsxDrawNode,
) -> Array[@sheet.GridShapeTextRun] {
  let runs : Array[@sheet.GridShapeTextRun] = []
  for child in node.children {
    if child.name == "oMathPara" || child.name == "oMath" {
      let text = xlsx_omml_linear(child)
      if text != "" {
        let size = Double::max(xlsx_draw_math_size(child), 14.0)
        runs.push({
          text,
          size,
          bold: false,
          italic: true,
          color: 0x000000ffU,
        })
      }
    }
  }
  runs
}

///|
fn xlsx_math_letter(character : Char) -> Char {
  let value = character.to_int()
  let starts = [
    (0x1d400, 0x41), (0x1d41a, 0x61), (0x1d434, 0x41), (0x1d44e, 0x61),
    (0x1d468, 0x41), (0x1d482, 0x61), (0x1d49c, 0x41), (0x1d4b6, 0x61),
    (0x1d4d0, 0x41), (0x1d4ea, 0x61), (0x1d504, 0x41), (0x1d51e, 0x61),
    (0x1d538, 0x41), (0x1d552, 0x61), (0x1d56c, 0x41), (0x1d586, 0x61),
    (0x1d5a0, 0x41), (0x1d5ba, 0x61), (0x1d5d4, 0x41), (0x1d5ee, 0x61),
    (0x1d608, 0x41), (0x1d622, 0x61), (0x1d63c, 0x41), (0x1d656, 0x61),
    (0x1d670, 0x41), (0x1d68a, 0x61),
  ]
  for (start, base) in starts {
    if value >= start && value < start + 26 {
      return (base + value - start).unsafe_to_char()
    }
  }
  character
}

///|
fn xlsx_math_plain_text(text : String) -> String {
  let out = StringBuilder()
  for character in text {
    out.write_char(xlsx_math_letter(character))
  }
  out.to_string()
}

///|
fn xlsx_math_tokens(node : XlsxDrawNode) -> Int32 {
  match node.name {
    "r" => {
      let mut count = 0
      for _ in xlsx_draw_all_text(node) {
        count += 1
      }
      count
    }
    "t" => 0
    "rPr" => 0
    "f" | "rad" | "sSup" | "sSub" | "sSubSup" | "d" => 1
    _ => {
      let mut count = 0
      for child in node.children {
        if child.name != "rPr" {
          count += xlsx_math_tokens(child)
        }
      }
      count
    }
  }
}

///|
fn xlsx_math_group(text : String, tokens : Int32) -> String {
  if tokens <= 1 {
    text
  } else if text.has_prefix("(") && text.has_suffix(")") {
    text
  } else {
    "(" + text + ")"
  }
}

///|
fn xlsx_omml_linear(node : XlsxDrawNode) -> String {
  let (text, _) = xlsx_omml_inline(node)
  text.trim().to_owned()
}

///|
fn xlsx_omml_inline(node : XlsxDrawNode) -> (String, Int32) {
  match node.name {
    "r" => {
      let out = StringBuilder()
      for child in node.children {
        if child.name == "t" {
          out.write_string(xlsx_math_plain_text(child.text))
        }
      }
      (out.to_string(), xlsx_math_tokens(node))
    }
    "t" => (xlsx_math_plain_text(node.text), 1)
    "rPr" => ("", 0)
    "f" => {
      let (num_text, num_tokens) = match xlsx_draw_child(node, "num") {
        Some(value) => xlsx_omml_inline(value)
        None => ("", 0)
      }
      let (den_text, den_tokens) = match xlsx_draw_child(node, "den") {
        Some(value) => xlsx_omml_inline(value)
        None => ("", 0)
      }
      (
        xlsx_math_group(num_text, num_tokens) +
        "/" +
        xlsx_math_group(den_text, den_tokens),
        1,
      )
    }
    "rad" => {
      let base = match xlsx_draw_child(node, "e") {
        Some(value) => value
        None => placeholder_node()
      }
      let (base_text, base_tokens) = xlsx_omml_inline(base)
      let degree_text = match xlsx_draw_child(node, "deg") {
        Some(value) => xlsx_omml_linear(value)
        None => ""
      }
      if degree_text == "" {
        ("√" + xlsx_math_group(base_text, base_tokens), 1)
      } else {
        ("√(" + degree_text + "&" + base_text + ")", 1)
      }
    }
    "sSup" | "sSub" | "sSubSup" => {
      let (base_text, base_tokens) = match xlsx_draw_child(node, "e") {
        Some(value) => xlsx_omml_inline(value)
        None => ("", 0)
      }
      let mut text = xlsx_math_group(base_text, base_tokens)
      if node.name != "sSup" {
        match xlsx_draw_child(node, "sub") {
          Some(sub) => {
            let (sub_text, sub_tokens) = xlsx_omml_inline(sub)
            text = text + "_" + xlsx_math_group(sub_text, sub_tokens)
          }
          None => ()
        }
      }
      if node.name != "sSub" {
        match xlsx_draw_child(node, "sup") {
          Some(sup) => {
            let (sup_text, sup_tokens) = xlsx_omml_inline(sup)
            text = text + "^" + xlsx_math_group(sup_text, sup_tokens)
          }
          None => ()
        }
      }
      (text, 1)
    }
    "d" => {
      let mut text = ""
      for child in node.children {
        if child.name == "e" {
          let (inner, _) = xlsx_omml_inline(child)
          text = text + inner
        }
      }
      (text, 1)
    }
    _ => {
      let out = StringBuilder()
      let mut tokens = 0
      for child in node.children {
        if child.name == "rPr" {
          continue
        }
        let (text, count) = xlsx_omml_inline(child)
        out.write_string(text)
        tokens += count
      }
      (out.to_string(), tokens)
    }
  }
}

///|
fn placeholder_node() -> XlsxDrawNode {
  {
    name: "",
    attrs: [],
    has_noncanonical_chart_names: false,
    chart_property: None,
    children: [],
    text: "",
  }
}
