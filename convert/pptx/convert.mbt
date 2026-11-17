///|
pub suberror PptxConvertError {
  PptxInvalid(String)
}

///|
pub(all) struct PptxResult {
  bdf : Bytes
  pages : Int32
  summary : String
  warnings : Array[String]
}

///|
priv struct PptxLineItem {
  text : String
  family : String
  weight : Int32
  style : Int32
  size : Double
  color : UInt32
  x : Double
  advance : Double
  face : String
  choice : @fontdb.Choice?
  record_family : String
  record_weight : Int32
  record_style : Int32
  asc : Double
  desc : Double
}

///|
priv struct PptxPlacement {
  sx : Double
  sy : Double
  tx : Double
  ty : Double
  rotation : Double
  cx : Double
  cy : Double
}

///|
priv struct PptxPlaceholderDefaults {
  size : Double?
  color : UInt32?
  bold : Bool?
  italic : Bool?
  family : String?
}

///|
fn pptx_hex_color(value : String) -> UInt32 {
  let text = value.trim().to_owned()
  if text.length() != 6 {
    return 0x000000ffU
  }
  let mut result = 0U
  for c in text {
    let digit = match c {
      '0'..<='9' => c.to_int() - '0'.to_int()
      'a'..<='f' => c.to_int() - 'a'.to_int() + 10
      'A'..<='F' => c.to_int() - 'A'.to_int() + 10
      _ => return 0x000000ffU
    }
    result = result * 16U + digit.reinterpret_as_uint()
  }
  (result << 8) | 0xffU
}

///|
fn pptx_color_channel(color : UInt32, shift : Int32) -> Double {
  ((color >> shift) & 0xffU).to_double()
}

///|
fn pptx_pack_color(red : Double, green : Double, blue : Double) -> UInt32 {
  let r = (Double::min(255.0, Double::max(0.0, red)) + 0.5)
    .to_int()
    .reinterpret_as_uint()
  let g = (Double::min(255.0, Double::max(0.0, green)) + 0.5)
    .to_int()
    .reinterpret_as_uint()
  let b = (Double::min(255.0, Double::max(0.0, blue)) + 0.5)
    .to_int()
    .reinterpret_as_uint()
  (r << 24) | (g << 16) | (b << 8) | 0xffU
}

///|
fn pptx_color_modifier(node : PptxXmlNode, name : String) -> Double? {
  match pptx_child(Some(node), name) {
    Some(value) =>
      match pptx_attribute(value.element, "val", "") {
        "" => None
        text => Some((@string.parse_double(text) catch { _ => 0.0 }) / 100000.0)
      }
    None => None
  }
}

///|
fn pptx_apply_color_modifiers(color : UInt32, node : PptxXmlNode) -> UInt32 {
  let mut red = pptx_color_channel(color, 24)
  let mut green = pptx_color_channel(color, 16)
  let mut blue = pptx_color_channel(color, 8)
  for child in node.children {
    let factor = pptx_color_modifier(node, child.element.name.local_name)
    match child.element.name.local_name {
      "lumMod" | "shade" =>
        match factor {
          Some(value) => {
            red *= value
            green *= value
            blue *= value
          }
          None => ()
        }
      "lumOff" =>
        match factor {
          Some(value) => {
            red += value * 255.0
            green += value * 255.0
            blue += value * 255.0
          }
          None => ()
        }
      "tint" =>
        match factor {
          Some(value) => {
            let mix = fn(channel : Double) -> Double {
              let linear = pptx_to_linear(channel / 255.0)
              1.0 - (1.0 - linear) * value
            }
            red = pptx_from_linear(mix(red)) * 255.0
            green = pptx_from_linear(mix(green)) * 255.0
            blue = pptx_from_linear(mix(blue)) * 255.0
          }
          None => ()
        }
      _ => ()
    }
  }
  pptx_pack_color(red, green, blue)
}

///|
fn pptx_solid_color(
  node : PptxXmlNode?,
  theme : Map[String, UInt32],
) -> UInt32? {
  match node {
    Some(value) =>
      match pptx_child(Some(value), "srgbClr") {
        Some(color) => {
          let hex = pptx_attribute(color.element, "val", "")
          if hex == "" {
            None
          } else {
            Some(pptx_hex_color(hex))
          }
        }
        None =>
          match pptx_child(Some(value), "schemeClr") {
            Some(color) => {
              let name = pptx_attribute(color.element, "val", "")
              if name == "" {
                None
              } else {
                match theme.get(name) {
                  Some(base) => Some(pptx_apply_color_modifiers(base, color))
                  None => None
                }
              }
            }
            None => None
          }
      }
    None => None
  }
}

///|
fn pptx_node_color(
  node : PptxXmlNode?,
  key : String,
  theme : Map[String, UInt32],
) -> UInt32? {
  pptx_solid_color(pptx_child(node, key), theme)
}

///|
fn pptx_node_alpha(node : PptxXmlNode?, key : String) -> Double? {
  let solid = pptx_child(node, key)
  let color = match pptx_child(solid, "srgbClr") {
    Some(value) => Some(value)
    None => pptx_child(solid, "schemeClr")
  }
  match pptx_child(color, "alpha") {
    Some(value) =>
      match pptx_attribute(value.element, "val", "") {
        "" => None
        text =>
          Some((@string.parse_double(text) catch { _ => 100000.0 }) / 100000.0)
      }
    None => None
  }
}

///|
fn pptx_theme_colors(pptx_package : @ooxml.OoxmlPackage) -> Map[String, UInt32] {
  let colors : Map[String, UInt32] = {}
  let part = match pptx_package.relationship_of_type("", "/theme") {
    Some(rel) => rel.target
    None => "ppt/theme/theme1.xml"
  }
  if !pptx_package.has(part) {
    return colors
  }
  let root = pptx_read_xml(pptx_package, part) catch { _ => return colors }
  let scheme = pptx_child(
    pptx_child(pptx_child(Some(root), "themeElements"), "clrScheme"),
    "",
  )
  ignore(scheme)
  let scheme = pptx_child(pptx_child(Some(root), "themeElements"), "clrScheme")
  for entry in pptx_children(scheme) {
    let name = entry.element.name.local_name
    let color = match pptx_child(Some(entry), "srgbClr") {
      Some(value) =>
        match pptx_attribute(value.element, "val", "") {
          "" => None
          hex => Some(pptx_hex_color(hex))
        }
      None =>
        match pptx_child(Some(entry), "sysClr") {
          Some(value) =>
            match pptx_attribute(value.element, "lastClr", "") {
              "" => None
              hex => Some(pptx_hex_color(hex))
            }
          None => None
        }
    }
    match color {
      Some(value) => colors[name] = value
      None => ()
    }
  }
  // The names a color scheme maps to (bg1 …) are the ones the parts use.
  for
    (color_alias, source) in [
      ("bg1", "lt1"),
      ("tx1", "dk1"),
      ("bg2", "lt2"),
      ("tx2", "dk2"),
      ("accent1", "accent1"),
      ("accent2", "accent2"),
      ("accent3", "accent3"),
      ("accent4", "accent4"),
      ("accent5", "accent5"),
      ("accent6", "accent6"),
    ] {
    if !colors.contains(color_alias) {
      match colors.get(source) {
        Some(value) => colors[color_alias] = value
        None => ()
      }
    }
  }
  colors
}

///|
fn pptx_theme_fonts(pptx_package : @ooxml.OoxmlPackage) -> PptxThemeFonts {
  let default : PptxThemeFonts = {
    major: "sans-serif",
    minor: "sans-serif",
    major_ea: "",
    minor_ea: "",
  }
  let part = match pptx_package.relationship_of_type("", "/theme") {
    Some(rel) => rel.target
    None => "ppt/theme/theme1.xml"
  }
  if !pptx_package.has(part) {
    return default
  }
  let root = pptx_read_xml(pptx_package, part) catch { _ => return default }
  let scheme = pptx_child(pptx_child(Some(root), "themeElements"), "fontScheme")
  let typeface = fn(node : PptxXmlNode?, key : String) -> String {
    match pptx_child(node, key) {
      Some(value) =>
        match pptx_attribute(value.element, "typeface", "") {
          "" => "sans-serif"
          name => name
        }
      None => "sans-serif"
    }
  }
  let ea_typeface = fn(node : PptxXmlNode?, key : String) -> String {
    match pptx_child(node, key) {
      Some(value) => pptx_attribute(value.element, "typeface", "")
      None => ""
    }
  }
  let major = pptx_child(scheme, "majorFont")
  let minor = pptx_child(scheme, "minorFont")
  {
    major: typeface(major, "latin"),
    minor: typeface(minor, "latin"),
    major_ea: ea_typeface(major, "ea"),
    minor_ea: ea_typeface(minor, "ea"),
  }
}

///|
/// The theme's fill and line style matrices: a p:style fillRef or lnRef
/// names an entry (1-based) of one of these lists.
fn pptx_theme_style_lists(
  pptx_package : @ooxml.OoxmlPackage,
) -> (Array[PptxXmlNode], Array[PptxXmlNode], Array[PptxXmlNode]) {
  let empty : (Array[PptxXmlNode], Array[PptxXmlNode], Array[PptxXmlNode]) = (
    [],
    [],
    [],
  )
  let part = match pptx_package.relationship_of_type("", "/theme") {
    Some(rel) => rel.target
    None => "ppt/theme/theme1.xml"
  }
  if !pptx_package.has(part) {
    return empty
  }
  let root = pptx_read_xml(pptx_package, part) catch { _ => return empty }
  let fmt = pptx_child(pptx_child(Some(root), "themeElements"), "fmtScheme")
  (
    pptx_children(pptx_child(fmt, "fillStyleLst")),
    pptx_children(pptx_child(fmt, "bgFillStyleLst")),
    pptx_children(pptx_child(fmt, "lnStyleLst")),
  )
}

///|
fn pptx_run_family(
  run : PptxXmlNode,
  fonts : PptxThemeFonts,
  inherited : PptxPlaceholderDefaults?,
) -> String {
  let major = fonts.major
  let minor = fonts.minor
  let rpr = pptx_child(Some(run), "rPr")
  let latin = match rpr {
    Some(value) => pptx_child(Some(value), "latin")
    None => None
  }
  match latin {
    Some(value) =>
      match pptx_attribute(value.element, "typeface", "") {
        "" => minor
        "+mj-lt" => major
        "+mn-lt" => minor
        name => name
      }
    None =>
      match inherited {
        Some(value) =>
          match value.family {
            Some(name) => name
            None => minor
          }
        None => minor
      }
  }
}

///|
fn pptx_paragraph_defrpr(paragraph : PptxXmlNode) -> PptxXmlNode? {
  pptx_child(pptx_child(Some(paragraph), "pPr"), "defRPr")
}

///|
fn pptx_run_size(
  run : PptxXmlNode,
  paragraph : PptxXmlNode,
  inherited : PptxPlaceholderDefaults?,
) -> Double {
  let rpr = pptx_child(Some(run), "rPr")
  match rpr {
    Some(value) =>
      match pptx_attribute(value.element, "sz", "") {
        "" => ()
        text => return (@string.parse_double(text) / 100.0) catch { _ => 18.0 }
      }
    None => ()
  }
  match pptx_paragraph_defrpr(paragraph) {
    Some(value) =>
      match pptx_attribute(value.element, "sz", "") {
        "" => ()
        text => return (@string.parse_double(text) / 100.0) catch { _ => 18.0 }
      }
    None => ()
  }
  match inherited {
    Some(value) =>
      match value.size {
        Some(size) => size
        None => 18.0
      }
    None => 18.0
  }
}

///|
fn pptx_toggle(
  run : PptxXmlNode,
  paragraph : PptxXmlNode,
  key : String,
  inherited : Bool?,
) -> Bool {
  let rpr = pptx_child(Some(run), "rPr")
  match rpr {
    Some(value) =>
      if pptx_attribute(value.element, key, "") != "" {
        return pptx_bool(value.element, key, false)
      }
    None => ()
  }
  match pptx_paragraph_defrpr(paragraph) {
    Some(value) =>
      if pptx_attribute(value.element, key, "") != "" {
        return pptx_bool(value.element, key, false)
      }
    None => ()
  }
  inherited.unwrap_or(false)
}

///|
fn pptx_run_bold(
  run : PptxXmlNode,
  paragraph : PptxXmlNode,
  inherited : PptxPlaceholderDefaults?,
) -> Bool {
  pptx_toggle(
    run,
    paragraph,
    "b",
    match inherited {
      Some(value) => value.bold
      None => None
    },
  )
}

///|
fn pptx_run_italic(
  run : PptxXmlNode,
  paragraph : PptxXmlNode,
  inherited : PptxPlaceholderDefaults?,
) -> Bool {
  pptx_toggle(
    run,
    paragraph,
    "i",
    match inherited {
      Some(value) => value.italic
      None => None
    },
  )
}

///|
fn pptx_run_color(
  run : PptxXmlNode,
  paragraph : PptxXmlNode,
  theme : Map[String, UInt32],
  inherited : PptxPlaceholderDefaults?,
) -> UInt32 {
  let rpr = pptx_child(Some(run), "rPr")
  match pptx_node_color(rpr, "solidFill", theme) {
    Some(value) => value
    None =>
      match
        pptx_node_color(pptx_paragraph_defrpr(paragraph), "solidFill", theme) {
        Some(value) => value
        None =>
          match inherited {
            Some(value) =>
              match value.color {
                Some(color) => color
                None => 0x000000ffU
              }
            None => 0x000000ffU
          }
      }
  }
}

///|
fn pptx_char_width_code(code : Int32, size : Double) -> Double {
  if code == 0x20 || code == 0xa0 {
    size * 0.25
  } else if code >= 0x2e80 {
    size
  } else if code < 0x20 || code == 0x200b || code == 0xfeff {
    0.0
  } else {
    size * 0.55
  }
}

///|
fn pptx_char_width(c : Char, size : Double) -> Double {
  pptx_char_width_code(c.to_int(), size)
}

///|
fn pptx_text_width(text : String, size : Double) -> Double {
  let mut width = 0.0
  for c in text {
    width += pptx_char_width(c, size)
  }
  width
}

///|
fn pptx_attribute_any(
  element : @xml.NamespaceElement,
  name : String,
  default : String,
) -> String {
  for attr in element.attributes {
    if attr.name.local_name == name {
      return attr.value
    }
  }
  default
}

///|
fn pptx_has_placeholder(shape : PptxXmlNode) -> Bool {
  // Through any shape container, the way upstream PlaceholderOf finds it:
  // a cxnSp holds its placeholder in nvCxnSpPr.
  pptx_placeholder_element(shape) is Some(_)
}

///|
fn pptx_placeholder_key(shape : PptxXmlNode) -> String? {
  let container = if shape.element.name.local_name == "pic" {
    "nvPicPr"
  } else {
    "nvSpPr"
  }
  let placeholder = pptx_child(
    pptx_child(pptx_child(Some(shape), container), "nvPr"),
    "ph",
  )
  match placeholder {
    Some(value) => {
      let idx = pptx_attribute(value.element, "idx", "0")
      let kind = pptx_attribute(value.element, "type", "body")
      Some(idx + "|" + kind)
    }
    None => None
  }
}

///|
fn pptx_placeholder_transforms(
  root : PptxXmlNode,
) -> Map[String, PptxTransform] {
  let result : Map[String, PptxTransform] = Map([])
  let tree = pptx_child(pptx_child(Some(root), "cSld"), "spTree")
  for shape in pptx_children(tree) {
    let kind = shape.element.name.local_name
    if kind != "sp" && kind != "pic" {
      continue
    }
    let key = match pptx_placeholder_key(shape) {
      Some(value) => value
      None => continue
    }
    let transform = pptx_transform_node(
      pptx_child(pptx_child(Some(shape), "spPr"), "xfrm"),
    )
    match transform {
      Some(value) => result[key] = value
      None => ()
    }
  }
  result
}

///|
fn pptx_placeholder_defaults(
  root : PptxXmlNode,
  theme : Map[String, UInt32],
) -> Map[String, PptxPlaceholderDefaults] {
  let result : Map[String, PptxPlaceholderDefaults] = Map([])
  let tree = pptx_child(pptx_child(Some(root), "cSld"), "spTree")
  for shape in pptx_children(tree) {
    let key = match pptx_placeholder_key(shape) {
      Some(value) => value
      None => continue
    }
    let body = match pptx_child(Some(shape), "txBody") {
      Some(value) => value
      None => continue
    }
    let mut rpr = match pptx_child(Some(body), "p") {
      Some(paragraph) =>
        pptx_child(pptx_child(Some(paragraph), "pPr"), "defRPr")
      None => None
    }
    if rpr is None {
      rpr = pptx_child(
        pptx_child(pptx_child(Some(body), "lstStyle"), "lvl1pPr"),
        "defRPr",
      )
    }
    let rpr = match rpr {
      Some(value) => value
      None => continue
    }
    let size = match pptx_attribute(rpr.element, "sz", "") {
      "" => None
      text => Some((@string.parse_double(text) / 100.0) catch { _ => 18.0 })
    }
    let bold = if pptx_attribute(rpr.element, "b", "") != "" {
      Some(pptx_bool(rpr.element, "b", false))
    } else {
      None
    }
    let italic = if pptx_attribute(rpr.element, "i", "") != "" {
      Some(pptx_bool(rpr.element, "i", false))
    } else {
      None
    }
    let family = match pptx_child(Some(rpr), "latin") {
      Some(value) =>
        match pptx_attribute(value.element, "typeface", "") {
          "" => None
          name => Some(name)
        }
      None => None
    }
    result[key] = {
      size,
      color: pptx_node_color(Some(rpr), "solidFill", theme),
      bold,
      italic,
      family,
    }
  }
  result
}

///|
fn PptxPlacement::compose(
  self : PptxPlacement,
  child : PptxPlacement,
) -> PptxPlacement {
  {
    sx: self.sx * child.sx,
    sy: self.sy * child.sy,
    tx: self.tx + self.sx * child.tx,
    ty: self.ty + self.sy * child.ty,
    rotation: self.rotation + child.rotation,
    cx: self.tx + self.sx * child.cx,
    cy: self.ty + self.sy * child.cy,
  }
}

///|
fn pptx_group_placement(shape : PptxXmlNode) -> PptxPlacement {
  let xfrm = pptx_child(pptx_child(Some(shape), "grpSpPr"), "xfrm")
  let off = pptx_child(xfrm, "off")
  let ext = pptx_child(xfrm, "ext")
  let ch_off = pptx_child(xfrm, "chOff")
  let ch_ext = pptx_child(xfrm, "chExt")
  let off_x = match off {
    Some(value) => pptx_measure(pptx_attribute(value.element, "x", ""), 0.0)
    None => 0.0
  }
  let off_y = match off {
    Some(value) => pptx_measure(pptx_attribute(value.element, "y", ""), 0.0)
    None => 0.0
  }
  let ext_x = match ext {
    Some(value) => pptx_measure(pptx_attribute(value.element, "cx", ""), 0.0)
    None => 0.0
  }
  let ext_y = match ext {
    Some(value) => pptx_measure(pptx_attribute(value.element, "cy", ""), 0.0)
    None => 0.0
  }
  // Without chOff/chExt the child rectangle is the group's own box.
  let ch_x = match ch_off {
    Some(value) => pptx_measure(pptx_attribute(value.element, "x", ""), off_x)
    None => off_x
  }
  let ch_y = match ch_off {
    Some(value) => pptx_measure(pptx_attribute(value.element, "y", ""), off_y)
    None => off_y
  }
  let ch_w = match ch_ext {
    Some(value) => pptx_measure(pptx_attribute(value.element, "cx", ""), ext_x)
    None => ext_x
  }
  let ch_h = match ch_ext {
    Some(value) => pptx_measure(pptx_attribute(value.element, "cy", ""), ext_y)
    None => ext_y
  }
  let sx = if ch_w > 0.0 && ext_x > 0.0 { ext_x / ch_w } else { 1.0 }
  let sy = if ch_h > 0.0 && ext_y > 0.0 { ext_y / ch_h } else { 1.0 }
  let rotation = match xfrm {
    Some(value) =>
      pptx_int64(pptx_attribute(value.element, "rot", ""), 0L).to_double() /
      60000.0
    None => 0.0
  }
  {
    sx,
    sy,
    tx: off_x - ch_x * sx,
    ty: off_y - ch_y * sy,
    rotation,
    cx: off_x + ext_x / 2.0,
    cy: off_y + ext_y / 2.0,
  }
}

///|
// A collected draw step of a shape tree in document order.
priv enum PptxTreeEntry {
  PptxTreeShape(PptxXmlNode, PptxPlacement)
  PptxTreeFigureBegin(String) // a group's FIGURE with its alternative text
  PptxTreeFigureEnd
}

///|
// The cNvPr of a shape's first non-visual property container, as upstream
// cNvPr reads it.
fn pptx_shape_cnpr(shape : PptxXmlNode) -> PptxXmlNode? {
  for
    name in [
      "nvSpPr", "nvPicPr", "nvGraphicFramePr", "nvGrpSpPr", "nvCxnSpPr",
    ] {
    match pptx_child(pptx_child(Some(shape), name), "cNvPr") {
      Some(cnvpr) => return Some(cnvpr)
      None => ()
    }
  }
  None
}

///|
// The alternative text of a shape, picture, graphic frame or group: its
// trimmed cNvPr descr, else its title; None when it has none or is marked
// as decorative, as upstream altText reads them.
fn pptx_alt_text(shape : PptxXmlNode) -> String? {
  let cnvpr = match pptx_shape_cnpr(shape) {
    Some(value) => value
    None => return None
  }
  match pptx_child(Some(cnvpr), "extLst") {
    Some(ext_lst) =>
      for ext in pptx_children(Some(ext_lst)) {
        if ext.element.name.local_name != "ext" {
          continue
        }
        match pptx_child(Some(ext), "decorative") {
          Some(decorative) =>
            if pptx_bool(decorative.element, "val", false) {
              return None
            }
          None => ()
        }
      }
    None => ()
  }
  for name in ["descr", "title"] {
    let value = pptx_trim(pptx_attribute(cnvpr.element, name, ""))
    if value != "" {
      return Some(value)
    }
  }
  None
}

///|
// Open a FIGURE for what shape draws when it has alternative text;
// end_figure closes it.
fn pptx_begin_figure(
  object : @core.ObjectBuilder,
  shape : PptxXmlNode,
) -> Bool {
  match pptx_alt_text(shape) {
    Some(alt) => {
      object.mark(@core.MARK_FIGURE, alt)
      true
    }
    None => false
  }
}

///|
fn pptx_end_figure(object : @core.ObjectBuilder, figure : Bool) -> Unit {
  if figure {
    object.mark(@core.MARK_END, "")
  }
}

///|
// The drawingml table of a graphic frame, as upstream drawFrame reads
// graphic/graphicData/tbl to tell a table from any other embedding.
fn pptx_frame_table(shape : PptxXmlNode) -> PptxXmlNode? {
  pptx_child(
    pptx_child(pptx_child(Some(shape), "graphic"), "graphicData"),
    "tbl",
  )
}

///|
// Whether a shape carries the xsd:boolean hidden="1" on the cNvPr of
// one of its non-visual property containers, as upstream drawElem reads
// cNvPr(k).AttrBool("hidden", false).
fn pptx_shape_hidden(shape : PptxXmlNode) -> Bool {
  match pptx_shape_cnpr(shape) {
    Some(cnvpr) => pptx_bool(cnvpr.element, "hidden", false)
    None => false
  }
}

///|
fn pptx_collect_shapes(
  node : PptxXmlNode,
  placement : PptxPlacement,
  skip_placeholders : Bool,
  out : Array[PptxTreeEntry],
) -> Unit {
  for shape in pptx_children(Some(node)) {
    // A hidden shape is never drawn, in whatever element owns its cNvPr.
    if pptx_shape_hidden(shape) {
      continue
    }
    match shape.element.name.local_name {
      "sp" | "pic" | "graphicFrame" | "cxnSp" =>
        if !(skip_placeholders && pptx_has_placeholder(shape)) {
          out.push(PptxTreeShape(shape, placement))
        }
      "grpSp" => {
        // A group wraps its drawn children in a FIGURE of its own
        // alternative text, as upstream drawGroup does.
        let alt = pptx_alt_text(shape)
        if alt is Some(_) {
          out.push(PptxTreeFigureBegin(alt.unwrap()))
        }
        pptx_collect_shapes(
          shape,
          placement.compose(pptx_group_placement(shape)),
          skip_placeholders,
          out,
        )
        if alt is Some(_) {
          out.push(PptxTreeFigureEnd)
        }
      }
      _ => ()
    }
  }
}

///|
fn pptx_table_lines(shape : PptxXmlNode) -> Array[String] {
  let table = pptx_child(
    pptx_child(pptx_child(Some(shape), "graphic"), "graphicData"),
    "tbl",
  )
  let lines : Array[String] = []
  for row in pptx_children(table) {
    if row.element.name.local_name != "tr" {
      continue
    }
    let line = StringBuilder()
    let mut first = true
    for cell in pptx_children(Some(row)) {
      if cell.element.name.local_name != "tc" {
        continue
      }
      if !first {
        line.write_string("\t")
      }
      first = false
      let cell_text = StringBuilder()
      for paragraph in pptx_children(pptx_child(Some(cell), "txBody")) {
        if paragraph.element.name.local_name != "p" {
          continue
        }
        for run in pptx_children(Some(paragraph)) {
          if run.element.name.local_name == "r" {
            match pptx_child(Some(run), "t") {
              Some(value) => cell_text.write_string(value.text.to_string())
              None => ()
            }
          }
        }
      }
      line.write_string(cell_text.to_string())
    }
    if line.to_string() != "" {
      lines.push(line.to_string())
    }
  }
  lines
}

///|
fn pptx_cell_color(cell : PptxXmlNode, theme : Map[String, UInt32]) -> UInt32 {
  for paragraph in pptx_children(pptx_child(Some(cell), "txBody")) {
    if paragraph.element.name.local_name != "p" {
      continue
    }
    for run in pptx_children(Some(paragraph)) {
      if run.element.name.local_name == "r" {
        match
          pptx_node_color(pptx_child(Some(run), "rPr"), "solidFill", theme) {
          Some(color) => return color
          None => ()
        }
      }
    }
  }
  0x000000ffU
}

///|
fn pptx_cell_margin(
  cell : PptxXmlNode,
  name : String,
  default : Double,
) -> Double {
  match pptx_child(Some(cell), "tcPr") {
    Some(props) =>
      match pptx_attribute(props.element, name, "") {
        "" => default
        value =>
          (@string.parse_double(value) catch { _ => default * 12700.0 }) /
          12700.0
      }
    None => default
  }
}

///|
fn pptx_cell_vertical_anchor(cell : PptxXmlNode) -> String {
  match pptx_child(Some(cell), "tcPr") {
    Some(props) =>
      match pptx_attribute(props.element, "anchor", "") {
        "ctr" => "center"
        "b" => "bottom"
        _ => "top"
      }
    None => "top"
  }
}

///|
fn pptx_cell_alignment(cell : PptxXmlNode) -> String {
  for paragraph in pptx_children(pptx_child(Some(cell), "txBody")) {
    if paragraph.element.name.local_name != "p" {
      continue
    }
    match pptx_child(Some(paragraph), "pPr") {
      Some(props) =>
        match pptx_attribute(props.element, "algn", "") {
          "ctr" => return "center"
          "r" => return "right"
          _ => ()
        }
      None => ()
    }
  }
  "left"
}

///|
fn pptx_cell_bold(cell : PptxXmlNode) -> Int32 {
  for paragraph in pptx_children(pptx_child(Some(cell), "txBody")) {
    for run in pptx_children(Some(paragraph)) {
      match pptx_child(Some(run), "rPr") {
        Some(props) =>
          if pptx_attribute(props.element, "b", "0") == "1" {
            return 700
          }
        None => ()
      }
    }
  }
  400
}

///|
fn pptx_cell_italic(cell : PptxXmlNode) -> Int32 {
  for paragraph in pptx_children(pptx_child(Some(cell), "txBody")) {
    for run in pptx_children(Some(paragraph)) {
      match pptx_child(Some(run), "rPr") {
        Some(props) =>
          if pptx_attribute(props.element, "i", "0") == "1" {
            return 1
          }
        None => ()
      }
    }
  }
  0
}

///|
fn pptx_line_spacing(paragraph : PptxXmlNode) -> Double {
  let spacing = pptx_child(pptx_child(Some(paragraph), "pPr"), "lnSpc")
  match pptx_child(spacing, "spcPct") {
    Some(value) =>
      (@string.parse_double(pptx_attribute(value.element, "val", "100000")) catch {
        _ => 100000.0
      }) /
      100000.0
    None =>
      match pptx_child(spacing, "spcPts") {
        Some(value) =>
          (@string.parse_double(pptx_attribute(value.element, "val", "0")) catch {
            _ => 0.0
          }) /
          100.0
        None => 0.0
      }
  }
}

///|
fn pptx_paragraph_spacing(paragraph : PptxXmlNode, name : String) -> Double {
  let spacing = pptx_child(pptx_child(Some(paragraph), "pPr"), name)
  match pptx_child(spacing, "spcPts") {
    Some(value) =>
      (@string.parse_double(pptx_attribute(value.element, "val", "0")) catch {
        _ => 0.0
      }) /
      100.0
    None => 0.0
  }
}

///|
fn pptx_body_anchor(body : PptxXmlNode) -> String {
  match pptx_child(Some(body), "bodyPr") {
    Some(props) =>
      match pptx_attribute(props.element, "anchor", "") {
        "ctr" => "center"
        "b" => "bottom"
        _ => "top"
      }
    None => "top"
  }
}

///|
fn pptx_body_inset(body : PptxXmlNode, name : String) -> Double {
  match pptx_child(Some(body), "bodyPr") {
    Some(props) =>
      match pptx_attribute(props.element, name, "") {
        "" => 0.0
        value => (@string.parse_double(value) catch { _ => 0.0 }) / 12700.0
      }
    None => 0.0
  }
}

///|
fn pptx_cell_text_size(cell : PptxXmlNode) -> Double {
  for paragraph in pptx_children(pptx_child(Some(cell), "txBody")) {
    if paragraph.element.name.local_name != "p" {
      continue
    }
    for run in pptx_children(Some(paragraph)) {
      if run.element.name.local_name == "r" {
        match pptx_child(Some(run), "rPr") {
          Some(props) =>
            match pptx_attribute(props.element, "sz", "") {
              "" => ()
              value =>
                return (@string.parse_double(value) catch { _ => 1200.0 }) /
                  100.0
            }
          None => ()
        }
      }
    }
  }
  18.0
}

///|
fn pptx_cell_text(cell : PptxXmlNode) -> String {
  let text = StringBuilder()
  for paragraph in pptx_children(pptx_child(Some(cell), "txBody")) {
    if paragraph.element.name.local_name != "p" {
      continue
    }
    for run in pptx_children(Some(paragraph)) {
      if run.element.name.local_name == "r" {
        match pptx_child(Some(run), "t") {
          Some(value) => text.write_string(value.text.to_string())
          None => ()
        }
      }
    }
  }
  text.to_string()
}

///|
fn pptx_cell_is_vmerge(cell : PptxXmlNode) -> Bool {
  pptx_attribute(cell.element, "vMerge", "0") == "1"
}

///|
fn pptx_cell_row_span(cell : PptxXmlNode) -> Int32 {
  let span = @string.parse_int(pptx_attribute(cell.element, "rowSpan", "1")) catch {
    _ => 1
  }
  if span < 1 {
    1
  } else {
    span
  }
}

///|
fn pptx_gradient_node(
  gradient : PptxXmlNode?,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  theme : Map[String, UInt32],
) -> @core.Paint? {
  let stops : Array[@core.ColorStop] = []
  for stop in pptx_children(pptx_child(gradient, "gsLst")) {
    match pptx_solid_color(Some(stop), theme) {
      Some(color) => {
        let offset = (@string.parse_double(
            pptx_attribute(stop.element, "pos", "0"),
          ) catch {
            _ => 0.0
          }) /
          100000.0
        stops.push({ offset, color: color.reinterpret_as_int(), })
      }
      None => ()
    }
  }
  if stops.length() < 2 {
    return None
  }
  let angle = match pptx_child(gradient, "lin") {
    Some(value) =>
      (@string.parse_double(pptx_attribute(value.element, "ang", "0")) catch {
        _ => 0.0
      }) /
      60000.0 *
      3.141592653589793 /
      180.0
    None => 0.0
  }
  let center_x = x + width / 2.0
  let center_y = y + height / 2.0
  let length = (width * width + height * height).sqrt() / 2.0
  let dx = @math.cos(angle) * length
  let dy = @math.sin(angle) * length
  Some(
    @core.Gradient(
      0,
      [center_x - dx, center_y - dy, center_x + dx, center_y + dy],
      stops,
    ),
  )
}

///|
fn pptx_gradient_paint(
  shape : PptxXmlNode,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  theme : Map[String, UInt32],
) -> @core.Paint? {
  pptx_gradient_node(
    pptx_child(pptx_child(Some(shape), "spPr"), "gradFill"),
    x,
    y,
    width,
    height,
    theme,
  )
}

///|
fn pptx_cell_grid_span(cell : PptxXmlNode) -> Int32 {
  let span = @string.parse_int(pptx_attribute(cell.element, "gridSpan", "1")) catch {
    _ => 1
  }
  if span < 1 {
    1
  } else {
    span
  }
}

///|
fn pptx_cell_borders(
  cell : PptxXmlNode,
  theme : Map[String, UInt32],
) -> Array[(Int32, Double, UInt32, String)] {
  let result : Array[(Int32, Double, UInt32, String)] = []
  let props = pptx_child(Some(cell), "tcPr")
  let names = [
    "lnT", "lnR", "lnB", "lnL", "lnTlToBr", "lnBlToTr",
  ]
  for side, name in names {
    match pptx_child(props, name) {
      Some(line) => {
        let width = (@string.parse_double(
            pptx_attribute(line.element, "w", "0"),
          ) catch {
            _ => 0.0
          }) /
          12700.0
        if width > 0.0 {
          let color = pptx_node_color(Some(line), "solidFill", theme).unwrap_or(
            0x000000ffU,
          )
          let dash = match pptx_child(Some(line), "prstDash") {
            Some(value) => pptx_attribute(value.element, "val", "solid")
            None => "solid"
          }
          result.push((side, width, color, dash))
        }
      }
      None => ()
    }
  }
  result
}

///|
fn pptx_tint_color(color : UInt32, fraction : Double) -> UInt32 {
  // Office mixes with white in linear RGB (upstream's tintRGB).
  let channel = fn(shift : Int32) -> Double {
    let value = pptx_color_channel(color, shift) / 255.0
    let linear = pptx_to_linear(value)
    let adjusted = 1.0 - (1.0 - linear) * fraction
    pptx_from_linear(adjusted) * 255.0
  }
  pptx_pack_color(channel(24), channel(16), channel(8))
}

fn pptx_some_or(first : UInt32?, second : UInt32?) -> UInt32? {
  match first {
    Some(value) => Some(value)
    None => second
  }
}

///|
fn pptx_table_style_accent(
  theme : Map[String, UInt32],
  accent : Int32,
) -> UInt32 {
  if accent == 0 {
    return match theme.get("dk1") {
      Some(value) => value
      None => 0x000000ffU
    }
  }
  let key = "accent" + accent.to_string()
  match theme.get(key) {
    Some(value) => value
    None => 0x4472c4ffU
  }
}

///|
fn pptx_shade_color(color : UInt32, fraction : Double) -> UInt32 {
  let channel = fn(shift : Int32) -> Double {
    pptx_color_channel(color, shift) * fraction
  }
  pptx_pack_color(channel(24), channel(16), channel(8))
}

///|
/// A cell fill from a synthesized built-in table style, or None for an
/// unknown style ID.
fn pptx_table_style_fill(
  theme : Map[String, UInt32],
  style_id : String,
  first_row : Bool,
  band_row : Bool,
  last_row : Bool,
  first_col : Bool,
  last_col : Bool,
  row_index : Int,
  col_index : Int,
  row_count : Int,
  col_count : Int,
) -> UInt32? {
  let info = match pptx_table_style_family(style_id) {
    Some(value) => value
    None => return None
  }
  let (family, accent_index) = info
  let accent = pptx_table_style_accent(theme, accent_index)
  let lt1 = match theme.get("lt1") {
    Some(value) => value
    None => 0xffffffffU
  }
  let dk1 = match theme.get("dk1") {
    Some(value) => value
    None => 0x000000ffU
  }
  let pair = if accent_index > 0 {
    pptx_table_style_accent(theme, accent_index % 6 + 1)
  } else {
    dk1
  }
  let whole = match family {
    "Themed-Style-1" | "Light-Style-1" | "Light-Style-2" | "Light-Style-3" => None
    "Themed-Style-2" => Some(accent)
    "Medium-Style-1" | "Medium-Style-3" => Some(lt1)
    "Medium-Style-2" | "Medium-Style-4" => Some(pptx_tint_color(accent, 0.2))
    "Dark-Style-1" =>
      Some(if accent_index == 0 {
        pptx_tint_color(dk1, 0.75)
      } else {
        pptx_shade_color(accent, 0.2)
      })
    "Dark-Style-2" => Some(pptx_tint_color(accent, 0.2))
    _ => None
  }
  let header = match family {
    "Themed-Style-1" | "Light-Style-2" | "Medium-Style-1" |
      "Medium-Style-2" | "Medium-Style-3" =>
      Some(accent)
    "Medium-Style-4" => Some(pptx_tint_color(accent, 0.2))
    "Dark-Style-1" => Some(dk1)
    "Dark-Style-2" => Some(pair)
    _ => None
  }
  let band = match family {
    "Themed-Style-1" => Some(pptx_tint_color(accent, 0.4))
    "Themed-Style-2" => Some(pptx_tint_color(accent, 0.8))
    "Light-Style-1" | "Light-Style-3" | "Medium-Style-1" =>
      Some(pptx_tint_color(accent, 0.2))
    "Medium-Style-2" | "Medium-Style-4" | "Dark-Style-2" =>
      Some(pptx_tint_color(accent, 0.4))
    "Medium-Style-3" => Some(pptx_tint_color(dk1, 0.2))
    "Dark-Style-1" => Some(pptx_shade_color(accent, 0.4))
    _ => None
  }
  if (last_row && row_index == row_count - 1) ||
    (first_col && col_index == 0) ||
    (last_col && col_index == col_count - 1) {
    return Some(match family {
      "Dark-Style-1" => if last_row && row_index == row_count - 1 {
        pptx_shade_color(accent, 0.5)
      } else {
        pptx_shade_color(accent, 0.6)
      }
      "Medium-Style-4" => if last_row && row_index == row_count - 1 {
        pptx_tint_color(accent, 0.2)
      } else {
        accent
      }
      _ => match header {
        Some(value) => value
        None => match whole {
          Some(value) => value
          None => lt1
        }
      }
    })
  }
  if first_row && row_index == 0 {
    return pptx_some_or(header, whole)
  }
  let first = if first_row { 1 } else { 0 }
  if band_row && row_index >= first && (row_index - first) % 2 == 0 {
    return pptx_some_or(band, whole)
  }
  whole
}

///|
fn pptx_table_style_text(
  theme : Map[String, UInt32],
  style_id : String,
  first_row : Bool,
  last_row : Bool,
  first_col : Bool,
  last_col : Bool,
  row_index : Int,
  col_index : Int,
  row_count : Int,
  col_count : Int,
) -> (UInt32, Bool)? {
  let info = match pptx_table_style_family(style_id) {
    Some(value) => value
    None => return None
  }
  let (family, accent_index) = info
  let accent = pptx_table_style_accent(theme, accent_index)
  let lt1 = match theme.get("lt1") {
    Some(value) => value
    None => 0xffffffffU
  }
  let dk1 = match theme.get("dk1") {
    Some(value) => value
    None => 0x000000ffU
  }
  let header_text = match family {
    "Light-Style-3" | "Medium-Style-4" => accent
    "Dark-Style-1" => lt1
    _ => lt1
  }
  let body_text = match family {
    "Themed-Style-2" | "Dark-Style-1" => lt1
    _ => dk1
  }
  let special = (first_row && row_index == 0) ||
    (last_row && row_index == row_count - 1) ||
    (first_col && col_index == 0) ||
    (last_col && col_index == col_count - 1)
  if special {
    Some((header_text, true))
  } else {
    Some((body_text, false))
  }
}

///|
/// Table-style borders for a synthesized built-in style. The sides follow
/// the same family definitions as the fills.
fn pptx_table_style_borders(
  theme : Map[String, UInt32],
  style_id : String,
  first_row : Bool,
  last_row : Bool,
  first_col : Bool,
  last_col : Bool,
  row_index : Int,
  row_count : Int,
  col_index : Int,
  col_count : Int,
) -> Array[(Int32, Double, UInt32, String)] {
  let borders : Array[(Int32, Double, UInt32, String)] = []
  let info = match pptx_table_style_family(style_id) {
    Some(value) => value
    None => return borders
  }
  let (family, accent_index) = info
  let accent = pptx_table_style_accent(theme, accent_index)
  let lt1 = match theme.get("lt1") {
    Some(value) => value
    None => 0xffffffffU
  }
  let dk1 = match theme.get("dk1") {
    Some(value) => value
    None => 0x000000ffU
  }
  let add = fn(side : Int32, width : Double, color : UInt32) -> Unit {
    borders.push((side, width, color, ""))
  }
  let all = fn(width : Double, color : UInt32) -> Unit {
    for side in 0..<4 {
      add(side, width, color)
    }
  }
  let header = first_row && row_index == 0
  let is_final_row = last_row && row_index == row_count - 1
  match family {
    "Themed-Style-1" => {
      all(1.0, accent)
      if header {
        add(2, 2.0, accent)
      }
      if is_final_row {
        add(0, 2.0, accent)
      }
    }
    "Themed-Style-2" => {
      all(1.0, lt1)
      if header {
        add(2, 2.0, lt1)
      }
      if is_final_row {
        add(0, 2.0, lt1)
      }
    }
    "Light-Style-1" => {
      if row_index == 0 {
        add(0, 1.0, accent)
      }
      if row_index == row_count - 1 {
        add(2, 1.0, accent)
      }
      if header {
        add(2, 1.0, accent)
      }
    }
    "Light-Style-2" => all(1.0, accent)
    "Light-Style-3" => {
      all(1.0, accent)
      if header {
        add(2, 2.0, accent)
      }
    }
    "Medium-Style-1" => {
      all(1.0, accent)
      if header {
        add(2, 2.0, accent)
      }
      if is_final_row {
        add(0, 2.0, accent)
      }
    }
    "Medium-Style-2" => {
      all(1.0, lt1)
      if header {
        add(2, 3.0, lt1)
      }
      if is_final_row {
        add(0, 3.0, lt1)
      }
    }
    "Medium-Style-3" => {
      if row_index == 0 {
        add(0, 2.0, dk1)
      }
      if row_index == row_count - 1 {
        add(2, 2.0, dk1)
      }
      if header {
        add(2, 2.0, dk1)
      }
      if is_final_row {
        add(0, 2.0, dk1)
      }
    }
    "Medium-Style-4" => {
      all(1.0, accent)
      if is_final_row {
        add(0, 2.0, accent)
      }
    }
    "Dark-Style-1" => {
      if header {
        add(2, 2.0, lt1)
      }
      if is_final_row {
        add(0, 2.0, lt1)
      }
      if first_col && col_index == 0 {
        add(1, 2.0, lt1)
      }
      if last_col && col_index == col_count - 1 {
        add(3, 2.0, lt1)
      }
    }
    "Dark-Style-2" =>
      if is_final_row {
        add(0, 2.0, dk1)
      }
    _ => ()
  }
  borders
}

///|
fn pptx_emit_table(
  shape : PptxXmlNode,
  object : @core.ObjectBuilder,
  x : Double,
  y : Double,
  width : Double,
  theme : Map[String, UInt32],
  fonts : PptxThemeFonts,
  font_ctx : PptxFontContext,
) -> Unit raise {
  let lines = pptx_table_lines(shape)
  if lines.is_empty() {
    return
  }
  let table = pptx_child(
    pptx_child(pptx_child(Some(shape), "graphic"), "graphicData"),
    "tbl",
  )
  let table_props = pptx_child(table, "tblPr")
  let style_id = match pptx_child(table_props, "tableStyleId") {
    Some(value) => value.text.to_string()
    None => ""
  }
  let first_row = pptx_attribute(
    match table_props { Some(value) => value.element; None => shape.element },
    "firstRow",
    "0",
  ) == "1"
  let band_row = pptx_attribute(
    match table_props { Some(value) => value.element; None => shape.element },
    "bandRow",
    "0",
  ) == "1"
  let last_row = pptx_attribute(
    match table_props { Some(value) => value.element; None => shape.element },
    "lastRow",
    "0",
  ) == "1"
  let first_col = pptx_attribute(
    match table_props { Some(value) => value.element; None => shape.element },
    "firstCol",
    "0",
  ) == "1"
  let last_col = pptx_attribute(
    match table_props { Some(value) => value.element; None => shape.element },
    "lastCol",
    "0",
  ) == "1"
  let rows = pptx_children(table)
  let grid : Array[Double] = []
  match pptx_child(table, "tblGrid") {
    Some(value) =>
      for column in pptx_children(Some(value)) {
        if column.element.name.local_name == "gridCol" {
          grid.push(pptx_measure(pptx_attribute(column.element, "w", ""), 0.0))
        }
      }
    None => ()
  }
  let row_heights : Array[Double] = []
  for row in rows {
    if row.element.name.local_name != "tr" {
      continue
    }
    row_heights.push(
      match pptx_attribute(row.element, "h", "") {
        "" => 14.4
        value => (@string.parse_double(value) catch { _ => 182880.0 }) / 12700.0
      },
    )
  }
  let row_count = row_heights.length()
  let col_count = if grid.length() > 0 { grid.length() } else { 1 }
  let mut row_index = 0
  let mut row_top = y
  for row in rows {
    if row.element.name.local_name != "tr" {
      continue
    }
    let row_height = row_heights[row_index]
    let cells = pptx_children(Some(row))
    let mut cell_count = 0
    for cell in cells {
      if cell.element.name.local_name == "tc" {
        cell_count += 1
      }
    }
    if cell_count == 0 {
      continue
    }
    let cell_width = width / cell_count.to_double()
    let mut cell_index = 0.0
    let mut cell_x = x
    for cell in cells {
      if cell.element.name.local_name != "tc" || pptx_cell_is_vmerge(cell) {
        continue
      }
      let span = pptx_cell_grid_span(cell)
      let grid_index = cell_index.to_int()
      let mut column_width = if grid_index >= 0 && grid_index < grid.length() {
        grid[grid_index]
      } else {
        cell_width
      }
      if span > 1 && grid_index >= 0 && grid_index + span <= grid.length() {
        column_width = 0.0
        for k in 0..<span {
          column_width += grid[grid_index + k]
        }
      }
      let row_span = pptx_cell_row_span(cell)
      let mut cell_height = row_height
      if row_span > 1 && row_index + row_span <= row_heights.length() {
        cell_height = 0.0
        for k in 0..<row_span {
          cell_height += row_heights[row_index + k]
        }
      }
      let cell_props = pptx_child(Some(cell), "tcPr")
      let explicit_paint = match pptx_fill_element(cell_props) {
        Some(fill) => Some(pptx_resolve_paint(fill, theme, None))
        None => None
      }
      let style_fill = pptx_table_style_fill(
        theme, style_id, first_row, band_row, last_row, first_col, last_col,
        row_index, grid_index, row_count, col_count,
      )
      match explicit_paint {
        Some(PptxPaintSolid(color, _)) => {
          object.fill_color(color)
          object.fill_rect(
            Float::from_double(cell_x),
            Float::from_double(row_top),
            Float::from_double(column_width),
            Float::from_double(cell_height),
          )
        }
        Some(PptxPaintGradient(node, paint_theme)) => {
          match pptx_gradient_node(
            Some(node),
            cell_x,
            row_top,
            column_width,
            cell_height,
            paint_theme,
          ) {
            Some(paint) => {
              object.fill_paint(object.add_paint(paint))
              object.fill_rect(
                Float::from_double(cell_x),
                Float::from_double(row_top),
                Float::from_double(column_width),
                Float::from_double(cell_height),
              )
            }
            None => ()
          }
        }
        Some(PptxPaintNone) => ()
        None =>
          match style_fill {
            Some(color) => {
              object.fill_color(color)
              object.fill_rect(
                Float::from_double(cell_x),
                Float::from_double(row_top),
                Float::from_double(column_width),
                Float::from_double(cell_height),
              )
            }
            None => ()
          }
      }
      let explicit_borders = pptx_cell_borders(cell, theme)
      let borders = if explicit_borders.is_empty() {
        pptx_table_style_borders(
          theme, style_id, first_row, last_row, first_col, last_col,
          row_index, row_count, grid_index, col_count,
        )
      } else {
        explicit_borders
      }
      for border in borders {
        let (side, border_width, border_color, border_dash) = border
        let coordinates : Array[Double] = match side {
          0 => [cell_x, row_top, cell_x + column_width, row_top]
          1 =>
            [
              cell_x + column_width,
              row_top,
              cell_x + column_width,
              row_top + cell_height,
            ]
          2 =>
            [
              cell_x,
              row_top + cell_height,
              cell_x + column_width,
              row_top + cell_height,
            ]
          3 => [cell_x, row_top, cell_x, row_top + cell_height]
          4 =>
            [
              cell_x,
              row_top,
              cell_x + column_width,
              row_top + cell_height,
            ]
          _ =>
            [
              cell_x + column_width,
              row_top,
              cell_x,
              row_top + cell_height,
            ]
        }
        let path : @core.Path = { verbs: b"\x00\x01", coordinates, }
        object.line(Float::from_double(border_width), 0, 0, 8.0F)
        pptx_apply_chart_dash(object, border_dash)
        object.stroke_color(border_color)
        object.stroke_path(object.add_path(@core.Inline(path)))
      }
      cell_x += column_width
      cell_index += span.to_double()
    }
    row_top += row_height
    row_index += 1
  }
  let minor = fonts.minor
  let index = object.add_font({
    hash: None,
    family: minor,
    weight: 400,
    style: 0,
  })
  object.font(index, 12.0)
  object.fill_color(0x000000ffU)
  let mut text_row = 0
  let semantic_props = match table_props { Some(value) => value.element; None => shape.element }
  let header_row = pptx_bool(semantic_props, "firstRow", false)
  let header_col = pptx_bool(semantic_props, "firstCol", false)
  let mut in_table = false
  let mut logical_row = -1
  let mut text_top = y
  for row in rows {
    if row.element.name.local_name != "tr" {
      continue
    }
    logical_row += 1
    let row_height = row_heights[text_row]
    let cells = pptx_children(Some(row))
    let mut cell_count = 0
    for cell in cells {
      if cell.element.name.local_name == "tc" {
        cell_count += 1
      }
    }
    if cell_count == 0 {
      continue
    }
    let cell_width = width / cell_count.to_double()
    let mut cell_index = 0.0
    let mut cell_x = x
    let mut logical_col = -1
    for cell in cells {
      if cell.element.name.local_name != "tc" { continue }
      logical_col += 1
      if pptx_cell_is_vmerge(cell) { continue }
      let span = pptx_cell_grid_span(cell)
      let grid_index = cell_index.to_int()
      let mut column_width = if grid_index >= 0 && grid_index < grid.length() {
        grid[grid_index]
      } else {
        cell_width
      }
      if span > 1 && grid_index >= 0 && grid_index + span <= grid.length() {
        column_width = 0.0
        for k in 0..<span {
          column_width += grid[grid_index + k]
        }
      }
      let text = pptx_cell_text(cell)
      if text != "" {
        let size = pptx_cell_text_size(cell)
        let italic = pptx_cell_italic(cell)
        let style_text = pptx_table_style_text(
          theme, style_id, first_row, last_row, first_col, last_col,
          text_row, grid_index, row_count, col_count,
        )
        let (bold, color) = match style_text {
          Some((value, is_bold)) => (
            if is_bold { 700 } else { pptx_cell_bold(cell) },
            value,
          )
          None => (pptx_cell_bold(cell), pptx_cell_color(cell, theme))
        }
        let margin_left = pptx_cell_margin(cell, "marL", 7.2)
        let margin_right = pptx_cell_margin(cell, "marR", 7.2)
        let margin_top = pptx_cell_margin(cell, "marT", 3.6)
        let margin_bottom = pptx_cell_margin(cell, "marB", 3.6)
        let inner = Double::max(1.0, column_width - margin_left - margin_right)
        let align = match pptx_cell_alignment(cell) {
          "center" => 1
          "right" => 2
          _ => 0
        }
        let props : PptxParagraphProps = {
          level: 0,
          align,
          mar_l: 0.0,
          indent: 0.0,
          ln_pct: 1.0,
          ln_pts: 0.0,
          bef_pct: 0.0,
          bef_pts: 0.0,
          aft_pct: 0.0,
          aft_pts: 0.0,
        }
        let chars = pptx_char_to_styled(
          font_ctx,
          text,
          minor,
          fonts.minor_ea,
          bold,
          italic,
          size,
          color,
        )
        let layout = pptx_layout_paragraph(
          chars, props, "", 0.0, minor, bold, italic, color, "", inner, font_ctx,
        )
        let mut total = 0.0
        for line in layout.lines {
          total += line.height
        }
        let mut text_y = match pptx_cell_vertical_anchor(cell) {
          "center" => text_top + (row_height - total) / 2.0
          "bottom" => text_top + row_height - margin_bottom - total
          _ => text_top + margin_top
        }
        if !pptx_bool(cell.element, "hMerge", false) &&
          !pptx_bool(cell.element, "vMerge", false) && pptx_trim(text) != "" {
          if !in_table { object.mark(9, ""); in_table = true }
          object.mark(2, pptx_table_cell_mark(
            logical_row, logical_col, pptx_cell_row_span(cell), span,
            row_count, col_count, header_row, header_col,
          ))
        }
        let mut previous_wrap : Byte = 1
        for i, line in layout.lines {
          if i > 0 {
            object.mark(previous_wrap, "")
          }
          previous_wrap = line.wrap
          let mut offset = 0.0
          match align {
            1 => offset = Double::max(0.0, (inner - line.width) / 2.0)
            2 => offset = Double::max(0.0, inner - line.width)
            _ => ()
          }
          let baseline = text_y + line.height - line.desc
          for item in line.items {
            let font = pptx_font_ref(
              font_ctx,
              object,
              item.face,
              item.choice,
              item.record_family,
              item.record_weight,
              item.record_style,
              item.text,
            )
            object.font(font, Float::from_double(item.size))
            object.fill_color(item.color)
            object.fill_text(
              item.text,
              Float::from_double(
                cell_x + margin_left + offset + line.start + item.x,
              ),
              Float::from_double(baseline),
              Float::from_double(item.advance),
            )
          }
          text_y += line.height
        }
      }
      cell_x += column_width
      cell_index += span.to_double()
    }
    text_top += row_height
    text_row += 1
  }
  if in_table { object.mark(11, "") }
}

///|
fn pptx_ellipse_path(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
) -> @core.Path {
  let cx = x + width / 2.0
  let cy = y + height / 2.0
  let rx = width / 2.0
  let ry = height / 2.0
  let verbs : Array[Byte] = [0]
  let coordinates : Array[Double] = [cx + rx, cy]
  for i in 1..<49 {
    let angle = 2.0 * 3.141592653589793 * i.to_double() / 48.0
    verbs.push(1)
    coordinates.push(cx + rx * @math.cos(angle))
    coordinates.push(cy + ry * @math.sin(angle))
  }
  verbs.push(4)
  { verbs: Bytes::from_array(verbs), coordinates, }
}

///|
fn pptx_rotated_rect_path_at(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  rotation : Double,
  cx : Double,
  cy : Double,
) -> @core.Path {
  let radians = rotation * 3.141592653589793 / 180.0
  let sine = @math.sin(radians)
  let cosine = @math.cos(radians)
  let corners = [
    (x, y),
    (x + width, y),
    (x + width, y + height),
    (x, y + height),
  ]
  let verbs : Array[Byte] = [0, 1, 1, 1, 4]
  let coordinates : Array[Double] = []
  for corner in corners {
    let (px, py) = corner
    let dx = px - cx
    let dy = py - cy
    coordinates.push(cx + dx * cosine - dy * sine)
    coordinates.push(cy + dx * sine + dy * cosine)
  }
  { verbs: Bytes::from_array(verbs), coordinates, }
}

///|
fn pptx_rotated_rect_path(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  rotation : Double,
) -> @core.Path {
  pptx_rotated_rect_path_at(
    x,
    y,
    width,
    height,
    rotation,
    x + width / 2.0,
    y + height / 2.0,
  )
}

///|
fn pptx_rotate_path(
  path : @core.Path,
  cx : Double,
  cy : Double,
  rotation : Double,
) -> @core.Path {
  if rotation == 0.0 {
    return path
  }
  let radians = rotation * 3.141592653589793 / 180.0
  let sine = @math.sin(radians)
  let cosine = @math.cos(radians)
  let coordinates : Array[Double] = []
  let mut index = 0
  while index + 1 < path.coordinates.length() {
    let dx = path.coordinates[index] - cx
    let dy = path.coordinates[index + 1] - cy
    coordinates.push(cx + dx * cosine - dy * sine)
    coordinates.push(cy + dx * sine + dy * cosine)
    index += 2
  }
  { verbs: path.verbs, coordinates, }
}

///|
fn pptx_round_rect_path(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  radius : Double,
) -> @core.Path {
  let r = Double::min(radius, Double::min(width, height) / 2.0)
  if r <= 0.0 {
    return {
      verbs: b"\x00\x01\x01\x01\x04",
      coordinates: [x, y, x + width, y, x + width, y + height, x, y + height],
    }
  }
  let verbs : Array[Byte] = [0]
  let coordinates : Array[Double] = [x + r, y]
  verbs.push(1)
  coordinates.push(x + width - r)
  coordinates.push(y)
  let corners : Array[(Double, Double, Double)] = [
    (x + width - r, y + r, -3.141592653589793 / 2.0),
    (x + width - r, y + height - r, 0.0),
    (x + r, y + height - r, 3.141592653589793 / 2.0),
    (x + r, y + r, 3.141592653589793),
  ]
  for corner in corners {
    let (cx, cy, start) = corner
    for index in 1..<9 {
      let angle = start + 3.141592653589793 / 2.0 * index.to_double() / 8.0
      verbs.push(1)
      coordinates.push(cx + r * @math.cos(angle))
      coordinates.push(cy + r * @math.sin(angle))
    }
  }
  verbs.push(4)
  { verbs: Bytes::from_array(verbs), coordinates, }
}

///|
fn pptx_chart_values(node : PptxXmlNode?, child_name : String) -> Array[String] {
  let cache = pptx_child(
    pptx_child(pptx_child(node, child_name), "numRef"),
    "numCache",
  )
  let cache = match cache {
    Some(value) => Some(value)
    None =>
      pptx_child(pptx_child(pptx_child(node, child_name), "strRef"), "strCache")
  }
  let values : Array[String] = []
  for point in pptx_children(cache) {
    if point.element.name.local_name == "pt" {
      let index = @string.parse_int(
        pptx_attribute(point.element, "idx", "0"),
      ) catch {
        _ => -1
      }
      let text = match pptx_child(Some(point), "v") {
        Some(value) => value.text.to_string()
        None => ""
      }
      if index >= 0 {
        while values.length() <= index {
          values.push("")
        }
        values[index] = text
      } else {
        values.push(text)
      }
    }
  }
  values
}

///|
fn pptx_line_path(
  values : Array[Double],
  maximum : Double,
  minimum : Double,
  flip : Bool,
  blanks : Array[Bool],
  blanks_mode : String,
  left : Double,
  top : Double,
  width : Double,
  height : Double,
) -> @core.Path {
  let verbs : Array[Byte] = []
  let coordinates : Array[Double] = []
  let count = values.length().to_double()
  let mut started = false
  for index, value in values {
    let blank = index < blanks.length() && blanks[index]
    if blank {
      if blanks_mode == "gap" {
        started = false
        continue
      } else if blanks_mode == "span" {
        continue
      }
    }
    if started {
      verbs.push(1)
    } else {
      verbs.push(0)
      started = true
    }
    let x = if count <= 1.0 {
      left + width / 2.0
    } else {
      left + width * index.to_double() / (count - 1.0)
    }
    let y = top + height - height * pptx_chart_fraction(value, minimum, maximum, flip)
    coordinates.push(x)
    coordinates.push(y)
  }
  { verbs: Bytes::from_array(verbs), coordinates, }
}

///|
fn pptx_area_path(
  values : Array[Double],
  maximum : Double,
  minimum : Double,
  flip : Bool,
  blanks : Array[Bool],
  blanks_mode : String,
  left : Double,
  top : Double,
  width : Double,
  height : Double,
) -> @core.Path {
  let verbs : Array[Byte] = []
  let coordinates : Array[Double] = []
  let count = values.length().to_double()
  let bottom = top + height
  let mut started = false
  let mut last_x = left
  for index, value in values {
    if index < blanks.length() && blanks[index] && blanks_mode != "zero" {
      if blanks_mode == "gap" && started {
        verbs.push(1)
        coordinates.push(last_x)
        coordinates.push(bottom)
        verbs.push(4)
        started = false
      }
      continue
    }
    let x = if count <= 1.0 {
      left + width / 2.0
    } else {
      left + width * index.to_double() / (count - 1.0)
    }
    let y = bottom - height * pptx_chart_fraction(value, minimum, maximum, flip)
    if !started {
      verbs.push(0)
      coordinates.push(x)
      coordinates.push(bottom)
      started = true
    }
    verbs.push(1)
    coordinates.push(x)
    coordinates.push(y)
    last_x = x
  }
  if started {
    verbs.push(1)
    coordinates.push(last_x)
    coordinates.push(bottom)
    verbs.push(4)
  }
  { verbs: Bytes::from_array(verbs), coordinates, }
}

///|
fn pptx_radar_path(
  values : Array[Double],
  maximum : Double,
  cx : Double,
  cy : Double,
  radius : Double,
) -> @core.Path {
  let verbs : Array[Byte] = []
  let coordinates : Array[Double] = []
  let count = values.length()
  if count == 0 {
    return { verbs: Bytes::from_array([]), coordinates, }
  }
  for index, value in values {
    let angle = -3.141592653589793 / 2.0 +
      2.0 * 3.141592653589793 * index.to_double() / count.to_double()
    let distance = radius * value / maximum
    verbs.push(if index == 0 { 0 } else { 1 })
    coordinates.push(cx + @math.cos(angle) * distance)
    coordinates.push(cy + @math.sin(angle) * distance)
  }
  verbs.push(4)
  { verbs: Bytes::from_array(verbs), coordinates, }
}

///|
fn pptx_pie_path(
  cx : Double,
  cy : Double,
  radius : Double,
  start : Double,
  sweep : Double,
) -> @core.Path {
  let verbs : Array[Byte] = [0]
  let coordinates : Array[Double] = [cx, cy]
  let steps = 32
  for index in 0..<(steps + 1) {
    let angle = start + sweep * index.to_double() / steps.to_double()
    verbs.push(1)
    coordinates.push(cx + radius * @math.cos(angle))
    coordinates.push(cy + radius * @math.sin(angle))
  }
  verbs.push(4)
  { verbs: Bytes::from_array(verbs), coordinates, }
}

///|
fn pptx_circle_path(cx : Double, cy : Double, radius : Double) -> @core.Path {
  let verbs : Array[Byte] = [0]
  let coordinates : Array[Double] = [cx, cy]
  let steps = 64
  for index in 0..<steps {
    let angle = 2.0 * 3.141592653589793 * index.to_double() /
      steps.to_double()
    verbs.push(1)
    coordinates.push(cx + radius * @math.cos(angle))
    coordinates.push(cy + radius * @math.sin(angle))
  }
  verbs.push(4)
  { verbs: Bytes::from_array(verbs), coordinates, }
}

///|
fn pptx_chart_explosions(series : PptxXmlNode) -> Array[Double] {
  let out : Array[Double] = []
  for child in series.children {
    if child.element.name.local_name != "dPt" {
      continue
    }
    let index_node = pptx_child(Some(child), "idx")
    let explosion_node = pptx_child(Some(child), "explosion")
    if index_node is None || explosion_node is None {
      continue
    }
    let index = @string.parse_int(
      pptx_attribute(index_node.unwrap().element, "val", "0"),
    ) catch {
      _ => -1
    }
    if index < 0 {
      continue
    }
    let value = @string.parse_double(
      pptx_attribute(explosion_node.unwrap().element, "val", "0"),
    ) catch {
      _ => 0.0
    }
    while out.length() <= index {
      out.push(0.0)
    }
    out[index] = value
  }
  out
}

///|
fn pptx_chart_point_colors(
  series : PptxXmlNode,
  theme : Map[String, UInt32],
) -> Array[UInt32] {
  let out : Array[UInt32] = []
  for child in series.children {
    if child.element.name.local_name != "dPt" {
      continue
    }
    let index_node = pptx_child(Some(child), "idx")
    if index_node is None {
      continue
    }
    let index = @string.parse_int(
      pptx_attribute(index_node.unwrap().element, "val", "0"),
    ) catch {
      _ => -1
    }
    if index < 0 {
      continue
    }
    let color = match
      pptx_node_color(pptx_child(Some(child), "spPr"), "solidFill", theme) {
      Some(value) => value
      None => 0U
    }
    while out.length() <= index {
      out.push(0U)
    }
    if color != 0U {
      out[index] = color
    }
  }
  out
}

///|
fn[T] pptx_reverse(values : Array[T]) -> Unit {
  let copy = values.copy()
  values.clear()
  for index in 0..<copy.length() {
    values.push(copy[copy.length() - 1 - index])
  }
}

///|
fn pptx_series_blank(item : PptxChartSeries, index : Int) -> Bool {
  index < item.blanks.length() && item.blanks[index]
}

///|
fn pptx_series_point_color(item : PptxChartSeries, index : Int) -> UInt32 {
  if index < item.point_colors.length() && item.point_colors[index] != 0U {
    item.point_colors[index]
  } else {
    item.color
  }
}

///|
fn pptx_apply_chart_dash(
  object : @core.ObjectBuilder,
  dash : String,
) -> Unit {
  let segments : Array[Float] = match dash {
    "dash" | "sysDash" => [4.0F, 3.0F]
    "dot" | "sysDot" => [1.0F, 2.0F]
    "dashDot" | "dashDotDot" => [4.0F, 2.0F, 1.0F, 2.0F]
    "lgDash" | "lgDashDot" | "lgDashDotDot" => [8.0F, 3.0F]
    _ => []
  }
  object.dash(segments, 0.0F)
}

///|
fn pptx_series_border_width(item : PptxXmlNode) -> Double {
  let line = match pptx_child(Some(item), "spPr") {
    Some(sp_pr) => pptx_child(Some(sp_pr), "ln")
    None => None
  }
  match line {
    Some(value) =>
      match pptx_attribute(value.element, "w", "") {
        "" => 0.0
        raw =>
          (@string.parse_double(raw) catch { _ => 0.0 }) / 12700.0
      }
    None => 0.0
  }
}

///|
fn pptx_series_border_color(
  item : PptxXmlNode,
  theme : Map[String, UInt32],
) -> UInt32 {
  let line = match pptx_child(Some(item), "spPr") {
    Some(sp_pr) => pptx_child(Some(sp_pr), "ln")
    None => None
  }
  pptx_node_color(line, "solidFill", theme).unwrap_or(0x000000ffU)
}

///|
fn pptx_series_border_dash(item : PptxXmlNode) -> String {
  let line = match pptx_child(Some(item), "spPr") {
    Some(sp_pr) => pptx_child(Some(sp_pr), "ln")
    None => None
  }
  match pptx_child(line, "prstDash") {
    Some(value) => pptx_attribute(value.element, "val", "solid")
    None => "solid"
  }
}

///|
fn pptx_series_line_width(item : PptxXmlNode) -> Double {
  let line = match pptx_child(Some(item), "spPr") {
    Some(sp_pr) => pptx_child(Some(sp_pr), "ln")
    None => None
  }
  match line {
    Some(value) =>
      match pptx_attribute(value.element, "w", "") {
        "" => 2.0
        width => (@string.parse_double(width) catch { _ => 25400.0 }) /
          12700.0
      }
    None => 2.0
  }
}

///|
fn pptx_series_dash(item : PptxXmlNode) -> String {
  let line = match pptx_child(Some(item), "spPr") {
    Some(sp_pr) => pptx_child(Some(sp_pr), "ln")
    None => None
  }
  match pptx_child(line, "prstDash") {
    Some(value) => pptx_attribute(value.element, "val", "solid")
    None => "solid"
  }
}

///|
fn pptx_series_marker_color(
  item : PptxXmlNode,
  theme : Map[String, UInt32],
) -> UInt32? {
  let marker = pptx_child(Some(item), "marker")
  pptx_node_color(pptx_child(marker, "spPr"), "solidFill", theme)
}

///|
fn pptx_series_marker_border_width(item : PptxXmlNode) -> Double {
  let marker = pptx_child(Some(item), "marker")
  let line = pptx_child(pptx_child(marker, "spPr"), "ln")
  match line {
    Some(value) =>
      match pptx_attribute(value.element, "w", "") {
        "" => 0.0
        raw =>
          (@string.parse_double(raw) catch { _ => 0.0 }) / 12700.0
      }
    None => 0.0
  }
}

///|
fn pptx_series_marker_border_color(
  item : PptxXmlNode,
  theme : Map[String, UInt32],
) -> UInt32 {
  let marker = pptx_child(Some(item), "marker")
  let line = pptx_child(pptx_child(marker, "spPr"), "ln")
  pptx_node_color(line, "solidFill", theme).unwrap_or(0x000000ffU)
}

///|
fn pptx_series_marker(item : PptxXmlNode) -> (String, Double) {
  let marker = pptx_child(Some(item), "marker")
  let symbol = match pptx_child(marker, "symbol") {
    Some(value) => pptx_attribute(value.element, "val", "square")
    None => "square"
  }
  let size = match pptx_child(marker, "size") {
    Some(value) =>
      @string.parse_double(pptx_attribute(value.element, "val", "4")) catch {
        _ => 4.0
      }
    None => 4.0
  }
  (symbol, size)
}

///|
fn pptx_draw_chart_marker(
  object : @core.ObjectBuilder,
  item : PptxChartSeries,
  px : Double,
  py : Double,
) -> Unit raise {
  if item.marker_symbol == "none" {
    return
  }
  match item.marker_color {
    Some(color) => object.fill_color(color)
    None => ()
  }
  if item.marker_border_width > 0.0 {
    object.line(Float::from_double(item.marker_border_width), 0, 0, 8.0F)
    object.stroke_color(item.marker_border_color)
  }
  let half = item.marker_size / 2.0
  if item.marker_symbol == "circle" {
    let path = object.add_path(
      @core.Inline(pptx_circle_path(px, py, half)),
    )
    object.fill_path(path, 0)
    if item.marker_border_width > 0.0 {
      object.stroke_path(path)
    }
  } else if item.marker_symbol == "diamond" {
    let path = object.add_path(
      @core.Inline({
        verbs: b"\x00\x01\x01\x01\x01\x04",
        coordinates: [
          px, py - half, px + half, py, px, py + half, px - half, py, px,
          py - half,
        ],
      }),
    )
    object.fill_path(path, 0)
    if item.marker_border_width > 0.0 {
      object.stroke_path(path)
    }
  } else {
    object.fill_rect(
      Float::from_double(px - half),
      Float::from_double(py - half),
      Float::from_double(item.marker_size),
      Float::from_double(item.marker_size),
    )
    if item.marker_border_width > 0.0 {
      object.stroke_rect(
        Float::from_double(px - half),
        Float::from_double(py - half),
        Float::from_double(item.marker_size),
        Float::from_double(item.marker_size),
      )
    }
  }
}

///|
fn pptx_draw_bar_border(
  object : @core.ObjectBuilder,
  item : PptxChartSeries,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
) -> Unit raise {
  if item.border_width > 0.0 {
    object.line(Float::from_double(item.border_width), 0, 0, 8.0F)
    pptx_apply_chart_dash(object, item.border_dash)
    object.stroke_color(item.border_color)
    object.stroke_rect(
      Float::from_double(x),
      Float::from_double(y),
      Float::from_double(width),
      Float::from_double(height),
    )
  }
}

///|
priv struct PptxChartSeries {
  name : String
  categories : Array[String]
  values : Array[Double]
  blanks : Array[Bool]
  bubble_sizes : Array[Double]
  explosions : Array[Double]
  point_colors : Array[UInt32]
  color : UInt32
  line_width : Double
  dash : String
  border_width : Double
  border_color : UInt32
  border_dash : String
  marker_color : UInt32?
  marker_border_width : Double
  marker_border_color : UInt32
  marker_symbol : String
  marker_size : Double
}

///|
fn pptx_chart_series_name(series : PptxXmlNode) -> String {
  let names = pptx_chart_values(Some(series), "tx")
  if names.is_empty() {
    ""
  } else {
    names[0]
  }
}

///|
fn pptx_chart_nice_axis(
  maximum : Double,
  axis_length : Double,
) -> (Double, Double) {
  if maximum <= 0.0 {
    return (1.0, 1.0)
  }
  let mut max_steps = (axis_length / 40.0 + 0.5).to_int()
  if max_steps < 2 {
    max_steps = 2
  }
  if max_steps > 10 {
    max_steps = 10
  }
  let mut hi = maximum * 1.05
  let mut step = 1.0
  let magnitude = @math.pow(
    10.0,
    @math.log10(hi / max_steps.to_double()).floor(),
  )
  for multiplier in [1.0, 2.0, 5.0, 10.0, 20.0, 50.0] {
    step = multiplier * magnitude
    if @math.ceil(hi / step - 1.0e-9) <= max_steps.to_double() {
      break
    }
  }
  hi = @math.ceil(hi / step - 1.0e-9) * step
  (step, hi)
}

///|
fn pptx_chart_tick_text(value : Double) -> String {
  if (value - value.round()).abs() < 1.0e-9 {
    value.to_int().to_string()
  } else {
    let rounded = (value * 10.0 + 0.5).to_int().to_double() / 10.0
    rounded.to_string()
  }
}

///|
fn pptx_chart_format_number(value : Double, code : String) -> String {
  if code == "" {
    return pptx_chart_tick_text(value)
  }
  let first = match code.find(";") {
    Some(index) => code[:index].to_owned()
    None => code
  }
  let percent = first.contains("%")
  let money = first.contains("$")
  let display = if percent { value * 100.0 } else { value }
  let parts = first.split(".").to_array()
  let mut decimals = 0
  if parts.length() > 1 {
    let decimal_part = parts[1]
    for ch in decimal_part {
      if ch == '0' || ch == '#' {
        decimals += 1
      } else {
        break
      }
    }
  }
  if decimals > 6 {
    decimals = 6
  }
  let mut scale = 1
  for _ in 0..<decimals {
    scale *= 10
  }
  let scaled = (display * scale.to_double() +
    (if display >= 0.0 { 0.5 } else { -0.5 })).to_int()
  let negative = scaled < 0
  let absolute = if negative { -scaled } else { scaled }
  let whole = absolute / scale
  let fraction = absolute % scale
  let whole_text = whole.to_string()
  let text = StringBuilder()
  if negative {
    text.write_char('-')
  }
  if money {
    text.write_char('$')
  }
  for index, ch in whole_text {
    if index > 0 && (whole_text.length() - index) % 3 == 0 &&
      first.contains("#,##") {
      text.write_char(',')
    }
    text.write_char(ch)
  }
  if decimals > 0 {
    text.write_char('.')
    let fraction_text = fraction.to_string()
    for _ in 0..<(decimals - fraction_text.length()) {
      text.write_char('0')
    }
    text.write_string(fraction_text)
  }
  if percent {
    text.write_char('%')
  }
  text.to_string()
}

///|
fn pptx_chart_percent_text(
  value : Double,
  total : Double,
  code : String,
) -> String {
  if total <= 0.0 {
    return "0%"
  }
  let percent_code = if code.contains("%") { code } else { "0%" }
  pptx_chart_format_number(value / total, percent_code)
}

///|
fn pptx_chart_collect_text(node : PptxXmlNode, out : StringBuilder) -> Unit {
  let name = node.element.name.local_name
  if name == "t" || name == "v" {
    out.write_string(node.text.to_string())
  }
  for child in node.children {
    pptx_chart_collect_text(child, out)
  }
}

///|
fn pptx_chart_fraction(
  value : Double,
  low : Double,
  high : Double,
  flip : Bool,
) -> Double {
  if high <= low {
    0.0
  } else {
    let fraction = (value - low) / (high - low)
    if flip { 1.0 - fraction } else { fraction }
  }
}

///|
fn pptx_chart_line_style(
  sp_pr : PptxXmlNode?,
  theme : Map[String, UInt32],
  default_color : UInt32,
  default_width : Double,
) -> (UInt32, Double) {
  let line = pptx_child(sp_pr, "ln")
  let color = match pptx_node_color(line, "solidFill", theme) {
    Some(value) => value
    None => default_color
  }
  let width = match line {
    Some(value) =>
      match pptx_attribute(value.element, "w", "") {
        "" => default_width
        raw => {
          let parsed = (@string.parse_double(raw) catch { _ => 0.0 }) /
            12700.0
          if parsed > 0.0 { parsed } else { default_width }
        }
      }
    None => default_width
  }
  (color, width)
}

///|
fn pptx_chart_tx_size(node : PptxXmlNode?, default : Double) -> Double {
  let text = pptx_child(node, "txPr")
  let paragraph = pptx_child(text, "p")
  let ppr = pptx_child(paragraph, "pPr")
  let rpr = pptx_child(ppr, "defRPr")
  match rpr {
    Some(value) =>
      match pptx_attribute(value.element, "sz", "") {
        "" => default
        size => {
          let parsed = (@string.parse_double(size) catch { _ => 0.0 }) / 100.0
          if parsed >= 2.0 && parsed <= 72.0 {
            parsed
          } else {
            default
          }
        }
      }
    None => default
  }
}

///|
fn pptx_chart_tx_color(
  node : PptxXmlNode?,
  theme : Map[String, UInt32],
  default : UInt32,
) -> UInt32 {
  let text = pptx_child(node, "txPr")
  let paragraph = pptx_child(text, "p")
  let ppr = pptx_child(paragraph, "pPr")
  let rpr = pptx_child(ppr, "defRPr")
  match pptx_node_color(rpr, "solidFill", theme) {
    Some(value) => value
    None => default
  }
}

///|
fn pptx_chart_title_text(chart_space : PptxXmlNode?) -> String {
  match pptx_child(chart_space, "title") {
    Some(value) => {
      let out = StringBuilder()
      pptx_chart_collect_text(value, out)
      out.to_string().trim().to_owned()
    }
    None => ""
  }
}

///|
fn pptx_chart_table_show(chart_space : PptxXmlNode?) -> (Bool, Bool) {
  match pptx_child(chart_space, "dTable") {
    Some(value) =>
      (
        pptx_attribute(value.element, "showCatName", "1") != "0",
        pptx_attribute(value.element, "showVal", "1") != "0",
      )
    None => (true, true)
  }
}

///|
fn pptx_chart_data_label_size(chart_space : PptxXmlNode?) -> Double {
  let labels = pptx_child(chart_space, "dLbls")
  let text = pptx_child(labels, "txPr")
  let paragraph = pptx_child(text, "p")
  let ppr = pptx_child(paragraph, "pPr")
  let rpr = pptx_child(ppr, "defRPr")
  match rpr {
    Some(value) =>
      match pptx_attribute(value.element, "sz", "") {
        "" => 7.0
        size => {
          let parsed = (@string.parse_double(size) catch { _ => 700.0 }) /
            100.0
          if parsed >= 2.0 && parsed <= 72.0 {
            parsed
          } else {
            7.0
          }
        }
      }
    None => 7.0
  }
}

///|
fn pptx_chart_deleted_labels(chart_space : PptxXmlNode?) -> Array[Bool] {
  let labels = pptx_child(chart_space, "dLbls")
  let out : Array[Bool] = []
  for child in pptx_children(labels) {
    if child.element.name.local_name != "dLbl" {
      continue
    }
    let index_node = pptx_child(Some(child), "idx")
    if index_node is None {
      continue
    }
    let index = @string.parse_int(
      pptx_attribute(index_node.unwrap().element, "val", "0"),
    ) catch {
      _ => -1
    }
    if index < 0 {
      continue
    }
    let delete = match pptx_child(Some(child), "delete") {
      Some(value) => pptx_attribute(value.element, "val", "0") != "0"
      None => false
    }
    while out.length() <= index {
      out.push(false)
    }
    out[index] = delete
  }
  out
}

///|
fn pptx_chart_custom_labels(chart_space : PptxXmlNode?) -> Array[String] {
  let labels = pptx_child(chart_space, "dLbls")
  let out : Array[String] = []
  for child in pptx_children(labels) {
    if child.element.name.local_name != "dLbl" {
      continue
    }
    let index_node = pptx_child(Some(child), "idx")
    let tx = pptx_child(Some(child), "tx")
    if index_node is None || tx is None {
      continue
    }
    let index = @string.parse_int(
      pptx_attribute(index_node.unwrap().element, "val", "0"),
    ) catch {
      _ => -1
    }
    if index < 0 {
      continue
    }
    let text = StringBuilder()
    pptx_chart_collect_text(tx.unwrap(), text)
    while out.length() <= index {
      out.push("")
    }
    out[index] = text.to_string()
  }
  out
}

///|
fn pptx_chart_data_label_italic(chart_space : PptxXmlNode?) -> Bool {
  let labels = pptx_child(chart_space, "dLbls")
  let text = pptx_child(labels, "txPr")
  let paragraph = pptx_child(text, "p")
  let ppr = pptx_child(paragraph, "pPr")
  let rpr = pptx_child(ppr, "defRPr")
  match rpr {
    Some(value) =>
      ["1", "true", "on"].contains(
        pptx_attribute(value.element, "i", "0"),
      )
    None => false
  }
}

///|
fn pptx_chart_data_label_bold(chart_space : PptxXmlNode?) -> Bool {
  let labels = pptx_child(chart_space, "dLbls")
  let text = pptx_child(labels, "txPr")
  let paragraph = pptx_child(text, "p")
  let ppr = pptx_child(paragraph, "pPr")
  let rpr = pptx_child(ppr, "defRPr")
  match rpr {
    Some(value) =>
      ["1", "true", "on"].contains(
        pptx_attribute(value.element, "b", "0"),
      )
    None => false
  }
}

///|
fn pptx_chart_data_label_color(
  chart_space : PptxXmlNode?,
  theme : Map[String, UInt32],
) -> UInt32 {
  let labels = pptx_child(chart_space, "dLbls")
  let text = pptx_child(labels, "txPr")
  let paragraph = pptx_child(text, "p")
  let ppr = pptx_child(paragraph, "pPr")
  let rpr = pptx_child(ppr, "defRPr")
  match pptx_node_color(rpr, "solidFill", theme) {
    Some(value) => value
    None => 0x000000ffU
  }
}

///|
fn pptx_chart_label(
  object : @core.ObjectBuilder,
  font : Int32,
  size : Double,
  color : UInt32,
  text : String,
  x : Double,
  y : Double,
) -> Unit raise {
  object.mark(0, "")
  object.font(font, Float::from_double(size))
  object.fill_color(color)
  object.fill_text(
    text,
    Float::from_double(x),
    Float::from_double(y),
    Float::from_double(pptx_text_width(text, size)),
  )
}

///|
fn pptx_emit_chart(
  shape : PptxXmlNode,
  pptx_package : @ooxml.OoxmlPackage,
  part : String,
  object : @core.ObjectBuilder,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  theme : Map[String, UInt32],
  fonts : PptxThemeFonts,
) -> Unit raise {
  let chart = pptx_child(
    pptx_child(pptx_child(Some(shape), "graphic"), "graphicData"),
    "chart",
  )
  let rel_id = match chart {
    Some(value) => pptx_attribute_any(value.element, "id", "")
    None => ""
  }
  if rel_id == "" {
    return
  }
  let mut target = ""
  for rel in pptx_package.relationships(part) {
    if rel.id == rel_id {
      target = rel.target
    }
  }
  if target == "" {
    return
  }
  let root = pptx_package.read(target) catch {
    _ => raise PptxInvalid("PPTX chart part is missing")
  }
  let root = pptx_parse_xml(@utf8.decode_lossy(root[:], ignore_bom=true))
  let chart_space = pptx_child(Some(root), "chart")
  let plot_area = pptx_child(chart_space, "plotArea")
  let bar = pptx_child(plot_area, "barChart")
  let line_chart = pptx_child(plot_area, "lineChart")
  let area_chart = pptx_child(plot_area, "areaChart")
  let scatter_chart = pptx_child(plot_area, "scatterChart")
  let radar_chart = pptx_child(plot_area, "radarChart")
  let bubble_chart = pptx_child(plot_area, "bubbleChart")
  let pie_chart = pptx_child(plot_area, "pieChart")
  let doughnut_chart = pptx_child(plot_area, "doughnutChart")
  let chart = match bar {
    Some(value) => value
    None =>
      match line_chart {
        Some(value) => value
        None =>
          match pie_chart {
            Some(value) => value
            None =>
              match doughnut_chart {
                Some(value) => value
                None =>
                  match area_chart {
                Some(value) => value
                None =>
                  match scatter_chart {
                    Some(value) => value
                    None =>
                      match radar_chart {
                        Some(value) => value
                        None =>
                          match bubble_chart {
                            Some(value) => value
                            None => return
                          }
                      }
                  }
                }
              }
          }
      }
  }
  let kind = chart.element.name.local_name
  let is_bar = kind == "barChart"
  let is_area = kind == "areaChart"
  let is_scatter = kind == "scatterChart"
  let is_bubble = kind == "bubbleChart"
  let is_radar = kind == "radarChart"
  let is_doughnut = kind == "doughnutChart"
  let is_pie = kind == "pieChart" || is_doughnut
  let vary_colors = match pptx_child(Some(chart), "varyColors") {
    Some(value) => pptx_attribute(value.element, "val", "0") != "0"
    None => false
  }
  let axis_flip = match pptx_child(pptx_child(plot_area, "valAx"), "scaling") {
    Some(scaling) =>
      match pptx_child(Some(scaling), "orientation") {
        Some(value) => pptx_attribute(value.element, "val", "minMax") == "maxMin"
        None => false
      }
    None => false
  }
  let reverse_categories = match pptx_child(
    pptx_child(plot_area, "catAx"), "scaling",
  ) {
    Some(scaling) =>
      match pptx_child(Some(scaling), "orientation") {
        Some(value) => pptx_attribute(value.element, "val", "minMax") == "maxMin"
        None => false
      }
    None => false
  }
  let blanks_mode = match pptx_child(Some(chart), "dispBlanksAs") {
    Some(value) => pptx_attribute(value.element, "val", "zero")
    None => "zero"
  }
  let horizontal = is_bar &&
    (match pptx_child(Some(chart), "barDir") {
      Some(value) => pptx_attribute(value.element, "val", "col") == "bar"
      None => false
    })
  let grouping = match pptx_child(Some(chart), "grouping") {
    Some(value) => pptx_attribute(value.element, "val", "clustered")
    None => "clustered"
  }
  let stacked = is_bar &&
    (grouping == "stacked" || grouping == "percentStacked")
  let percent_stacked = is_bar && grouping == "percentStacked"
  let show_values = match pptx_child(Some(chart), "dLbls") {
    Some(labels) =>
      match pptx_child(Some(labels), "showVal") {
        Some(value) => pptx_attribute(value.element, "val", "1") != "0"
        None => false
      }
    None => false
  }
  let show_label_categories = match pptx_child(Some(chart), "dLbls") {
    Some(labels) =>
      match pptx_child(Some(labels), "showCatName") {
        Some(value) => pptx_attribute(value.element, "val", "0") != "0"
        None => false
      }
    None => false
  }
  let show_label_series = match pptx_child(Some(chart), "dLbls") {
    Some(labels) =>
      match pptx_child(Some(labels), "showSerName") {
        Some(value) => pptx_attribute(value.element, "val", "0") != "0"
        None => false
      }
    None => false
  }
  let label_format = match pptx_child(Some(chart), "dLbls") {
    Some(labels) =>
      match pptx_child(Some(labels), "numFmt") {
        Some(format) => pptx_attribute(format.element, "formatCode", "")
        None => ""
      }
    None => ""
  }
  let data_label_size = pptx_chart_data_label_size(Some(chart))
  let data_label_color = pptx_chart_data_label_color(Some(chart), theme)
  let custom_labels = pptx_chart_custom_labels(Some(chart))
  let deleted_labels = pptx_chart_deleted_labels(Some(chart))
  let data_label_pos = match pptx_child(
    pptx_child(Some(chart), "dLbls"), "dLblPos",
  ) {
    Some(value) => pptx_attribute(value.element, "val", "bestFit")
    None => "bestFit"
  }
  let label_separator = match pptx_child(
    pptx_child(Some(chart), "dLbls"), "separator",
  ) {
    Some(value) => {
      let text = value.text.to_string()
      if text == "" { " " } else { text }
    }
    None => " "
  }
  let palette = [
    0x4472c4ffU, 0xed7d31ffU, 0xa5a5a5ffU, 0xffc000ffU, 0x5b9bd5ffU, 0x70ad47ffU,
  ]
  let series : Array[PptxChartSeries] = []
  for item in pptx_children(Some(chart)) {
    if item.element.name.local_name != "ser" {
      continue
    }
    let values : Array[Double] = []
    let blanks : Array[Bool] = []
    for value in pptx_chart_values(
      Some(item),
      if is_scatter || is_bubble { "yVal" } else { "val" },
    ) {
      blanks.push(value.trim() == "")
      values.push(@string.parse_double(value) catch { _ => 0.0 })
    }
    let bubble_sizes : Array[Double] = []
    if is_bubble {
      for value in pptx_chart_values(Some(item), "bubbleSize") {
        bubble_sizes.push(@string.parse_double(value) catch { _ => 0.0 })
      }
    }
    let categories = pptx_chart_values(
      Some(item),
      if is_scatter || is_bubble { "xVal" } else { "cat" },
    )
    let color = match
      pptx_node_color(pptx_child(Some(item), "spPr"), "solidFill", theme) {
      Some(value) => value
      None => palette[series.length() % palette.length()]
    }
    let (marker_symbol, marker_size) = pptx_series_marker(item)
    series.push({
      name: pptx_chart_series_name(item),
      categories,
      values,
      blanks,
      bubble_sizes,
      explosions: pptx_chart_explosions(item),
      point_colors: pptx_chart_point_colors(item, theme),
      color,
      line_width: pptx_series_line_width(item),
      dash: pptx_series_dash(item),
      border_width: pptx_series_border_width(item),
      border_color: pptx_series_border_color(item, theme),
      border_dash: pptx_series_border_dash(item),
      marker_color: pptx_series_marker_color(item, theme),
      marker_border_width: pptx_series_marker_border_width(item),
      marker_border_color: pptx_series_marker_border_color(item, theme),
      marker_symbol,
      marker_size,
    })
  }
  if percent_stacked && !series.is_empty() {
    let count = series[0].values.length()
    for index in 0..<count {
      let mut total = 0.0
      for item in series {
        if index < item.values.length() {
          total += item.values[index]
        }
      }
      if total > 0.0 {
        for item in series {
          if index < item.values.length() {
            item.values[index] = item.values[index] / total * 100.0
          }
        }
      }
    }
  }
  if vary_colors {
    for item in series {
      while item.point_colors.length() < item.values.length() {
        item.point_colors.push(0U)
      }
      for index in 0..<item.values.length() {
        if item.point_colors[index] == 0U {
          item.point_colors[index] = palette[index % palette.length()]
        }
      }
    }
  }
  if reverse_categories && !is_scatter && !is_bubble {
    for item in series {
      pptx_reverse(item.point_colors)
      pptx_reverse(item.categories)
      pptx_reverse(item.values)
      pptx_reverse(item.blanks)
    }
  }
  if series.is_empty() {
    return
  }
  let minor = fonts.minor
  let chart_sp_pr = pptx_child(Some(root), "spPr")
  match pptx_fill_element(chart_sp_pr) {
    Some(fill) =>
      match pptx_resolve_paint(fill, theme, None) {
        PptxPaintSolid(color, _) => {
          object.fill_color(color)
          object.fill_rect(
            Float::from_double(x),
            Float::from_double(y),
            Float::from_double(width),
            Float::from_double(height),
          )
        }
        PptxPaintGradient(node, paint_theme) =>
          match pptx_gradient_node(
            Some(node), x, y, width, height, paint_theme,
          ) {
            Some(paint) => {
              object.fill_paint(object.add_paint(paint))
              object.fill_rect(
                Float::from_double(x),
                Float::from_double(y),
                Float::from_double(width),
                Float::from_double(height),
              )
            }
            None => ()
          }
        PptxPaintNone => ()
      }
    None => ()
  }
  if pptx_child(chart_sp_pr, "ln") is Some(_) {
    let (border_color, border_width) = pptx_chart_line_style(
      chart_sp_pr, theme, 0x000000ffU, 1.0,
    )
    let chart_dash = match pptx_child(
      pptx_child(chart_sp_pr, "ln"), "prstDash",
    ) {
      Some(value) => pptx_attribute(value.element, "val", "solid")
      None => "solid"
    }
    object.line(Float::from_double(border_width), 0, 0, 8.0F)
    pptx_apply_chart_dash(object, chart_dash)
    object.stroke_color(border_color)
    object.stroke_rect(
      Float::from_double(x),
      Float::from_double(y),
      Float::from_double(width),
      Float::from_double(height),
    )
  }
  let label_font = object.add_font({
    hash: None,
    family: minor,
    weight: 400,
    style: 0,
  })
  let label_bold = pptx_chart_data_label_bold(Some(chart))
  let label_italic = pptx_chart_data_label_italic(Some(chart))
  let data_label_font = if label_bold || label_italic {
    object.add_font({
      hash: None,
      family: minor,
      weight: if label_bold { 700 } else { 400 },
      style: if label_italic { 1 } else { 0 },
    })
  } else {
    label_font
  }
  let label_size = 8.0
  let black = 0x000000ffU
  // An explicit c:title wins; Office titles a one-series chart with its
  // series name when the chart has no title of its own.
  let explicit_title = pptx_chart_title_text(chart_space)
  let auto_title_deleted = match
    pptx_child(chart_space, "autoTitleDeleted") {
    Some(value) => pptx_attribute(value.element, "val", "0") != "0"
    None => false
  }
  let title = if explicit_title != "" {
    explicit_title
  } else if !auto_title_deleted &&
    series.length() == 1 &&
    series[0].name != "" {
    series[0].name
  } else {
    ""
  }
  let mut plot_x = x + 20.0
  let mut plot_y = y + 20.0
  let mut plot_width = Double::max(1.0, width - 40.0)
  let mut plot_height = Double::max(1.0, height - 40.0)
  if title != "" {
    let title_node = pptx_child(chart_space, "title")
    let title_size = pptx_chart_tx_size(title_node, 10.0)
    let title_color = pptx_chart_tx_color(title_node, theme, black)
    pptx_chart_label(
      object,
      label_font,
      title_size,
      title_color,
      title,
      x + width / 2.0 - pptx_text_width(title, title_size) / 2.0,
      y + 12.0,
    )
    let title_overlay = match pptx_child(title_node, "overlay") {
      Some(value) => pptx_attribute(value.element, "val", "0") != "0"
      None => false
    }
    if !title_overlay {
      plot_y += 16.0
      plot_height = Double::max(1.0, plot_height - 16.0)
    }
  }
  // legend
  let legend = pptx_child(chart_space, "legend")
  if legend is Some(_) {
    let entries : Array[String] = []
    let entry_colors : Array[UInt32] = []
    let deleted : Array[Int] = []
    for child in legend.unwrap().children {
      if child.element.name.local_name == "legendEntry" {
        let index = match pptx_child(Some(child), "idx") {
          Some(value) =>
            @string.parse_int(pptx_attribute(value.element, "val", "0")) catch {
              _ => -1
            }
          None => -1
        }
        let remove = match pptx_child(Some(child), "delete") {
          Some(value) => pptx_attribute(value.element, "val", "0") != "0"
          None => false
        }
        if index >= 0 && remove {
          deleted.push(index)
        }
      }
    }
    let overlay = match pptx_child(legend, "overlay") {
      Some(value) => pptx_attribute(value.element, "val", "0") != "0"
      None => false
    }
    let legend_size = pptx_chart_tx_size(legend, label_size)
    let legend_color = pptx_chart_tx_color(legend, theme, black)
    if is_pie {
      for index, category in series[0].categories {
        if deleted.contains(index) {
          continue
        }
        entries.push(category)
        let point = if index < series[0].point_colors.length() &&
          series[0].point_colors[index] != 0U {
          series[0].point_colors[index]
        } else {
          palette[index % palette.length()]
        }
        entry_colors.push(point)
      }
    } else {
      for index, item in series {
        if deleted.contains(index) {
          continue
        }
        entries.push(item.name)
        entry_colors.push(item.color)
      }
    }
    let position = match pptx_child(legend, "legendPos") {
      Some(value) => pptx_attribute(value.element, "val", "r")
      None => "r"
    }
    if ["b", "t"].contains(position) {
      let width_sum = entries.fold(init=0.0, (sum, value) => {
        sum + pptx_text_width(value, legend_size) + 18.0
      })
      let mut legend_x = x + (width - width_sum) / 2.0
      let legend_y = if position == "b" { y + height - 8.0 } else { y + 12.0 }
      for index, entry in entries {
        object.fill_color(entry_colors[index])
        object.fill_rect(
          Float::from_double(legend_x),
          Float::from_double(legend_y - 8.0),
          8.0F,
          8.0F,
        )
        pptx_chart_label(
          object,
          label_font,
          legend_size,
          legend_color,
          entry,
          legend_x + 10.0,
          legend_y,
        )
        legend_x += pptx_text_width(entry, legend_size) + 18.0
      }
      if position == "b" && !overlay {
        plot_height = Double::max(1.0, plot_height - 12.0)
      }
    } else if position == "l" {
      let mut legend_y = plot_y + 4.0
      for index, entry in entries {
        object.fill_color(entry_colors[index])
        object.fill_rect(
          Float::from_double(x + 2.0),
          Float::from_double(legend_y - 8.0),
          8.0F,
          8.0F,
        )
        pptx_chart_label(
          object,
          label_font,
          legend_size,
          legend_color,
          entry,
          x + 12.0,
          legend_y,
        )
        legend_y += 12.0
      }
      if !overlay {
        plot_x += 64.0
        plot_width = Double::max(1.0, plot_width - 64.0)
      }
    } else {
      let mut legend_y = plot_y + 4.0
      for index, entry in entries {
        object.fill_color(entry_colors[index])
        object.fill_rect(
          Float::from_double(x + width - 60.0),
          Float::from_double(legend_y - 8.0),
          8.0F,
          8.0F,
        )
        pptx_chart_label(
          object,
          label_font,
          legend_size,
          legend_color,
          entry,
          x + width - 50.0,
          legend_y,
        )
        legend_y += 12.0
      }
      if !overlay {
        plot_width = Double::max(1.0, plot_width - 64.0)
      }
    }
  }
  if is_scatter || is_bubble {
    let scatter_cat_axis = pptx_child(plot_area, "catAx")
    let scatter_val_axis = pptx_child(plot_area, "valAx")
    let scatter_cat_title = pptx_chart_title_text(scatter_cat_axis)
    let scatter_val_title = pptx_chart_title_text(scatter_val_axis)
    let mut x_min = 1.0e300
    let mut x_max = -1.0e300
    let mut y_min = 1.0e300
    let mut y_max = -1.0e300
    for item in series {
      for index, value in item.values {
        if index < item.categories.length() {
          let x = @string.parse_double(item.categories[index]) catch {
            _ => 0.0
          }
          x_min = Double::min(x_min, x)
          x_max = Double::max(x_max, x)
          y_min = Double::min(y_min, value)
          y_max = Double::max(y_max, value)
        }
      }
    }
    if x_max <= x_min || y_max <= y_min {
      x_max = x_min + 1.0
      y_max = y_min + 1.0
    }
    let mut max_bubble = 0.0
    if is_bubble {
      for item in series {
        for size in item.bubble_sizes {
          max_bubble = Double::max(max_bubble, size)
        }
      }
    }
    let bubble_size_rep = match pptx_child(Some(chart), "sizeRepresents") {
      Some(value) => pptx_attribute(value.element, "val", "area")
      None => "area"
    }
    let show_neg_bubbles = match pptx_child(Some(chart), "showNegBubbles") {
      Some(value) => pptx_attribute(value.element, "val", "0") != "0"
      None => false
    }
    let bubble_scale = match pptx_child(Some(chart), "bubbleScale") {
      Some(value) =>
        @string.parse_double(pptx_attribute(value.element, "val", "100")) catch {
          _ => 100.0
        }
      None => 100.0
    }
    object.line(1.0F, 0, 0, 8.0F)
    object.stroke_color(0xbfbfbffFU)
    object.stroke_rect(
      Float::from_double(plot_x),
      Float::from_double(plot_y),
      Float::from_double(plot_width),
      Float::from_double(plot_height),
    )
    for item in series {
      object.fill_color(item.color)
      for index, value in item.values {
        if index >= item.categories.length() ||
          pptx_series_blank(item, index) {
          continue
        }
        let x = @string.parse_double(item.categories[index]) catch {
          _ => 0.0
        }
        let px = plot_x +
          (x - x_min) / (x_max - x_min) * plot_width
        let py = plot_y + plot_height -
          (value - y_min) / (y_max - y_min) * plot_height
        if is_bubble {
          let raw_size = if index < item.bubble_sizes.length() {
            item.bubble_sizes[index]
          } else {
            0.0
          }
          if raw_size < 0.0 && !show_neg_bubbles {
            continue
          }
          let bubble_size = raw_size.abs()
          let ratio = if max_bubble > 0.0 {
            bubble_size / max_bubble
          } else {
            0.0
          }
          let radius = if max_bubble > 0.0 {
            2.0 +
            (if bubble_size_rep == "w" {
              ratio
            } else {
              ratio.sqrt()
            }) *
            12.0 *
            bubble_scale /
            100.0
          } else {
            2.0
          }
          object.fill_color(pptx_series_point_color(item, index))
          let path = object.add_path(
            @core.Inline(pptx_circle_path(px, py, radius)),
          )
          object.fill_path(path, 0)
        } else {
          object.fill_color(pptx_series_point_color(item, index))
          pptx_draw_chart_marker(object, item, px, py)
        }
        if show_values {
          let mut label_text = if show_label_categories &&
            index < item.categories.length() {
            item.categories[index] + label_separator + pptx_chart_format_number(value, label_format)
          } else {
            pptx_chart_format_number(value, label_format)
          }
          if show_label_series && item.name != "" {
            label_text = item.name + label_separator + label_text
          }
          if index < custom_labels.length() &&
            custom_labels[index] != "" {
            label_text = custom_labels[index]
          }
          if index < deleted_labels.length() && deleted_labels[index] {
            label_text = ""
          }
          let label_width = pptx_text_width(label_text, data_label_size)
          let (label_x, label_y) = if data_label_pos == "l" {
            (px - label_width - 3.0, py - 9.0)
          } else if data_label_pos == "t" {
            (px - label_width / 2.0, py - 9.0)
          } else if data_label_pos == "b" {
            (px - label_width / 2.0, py + 12.0)
          } else if data_label_pos == "ctr" {
            (px - label_width / 2.0, py - 4.0)
          } else {
            (px + 3.0, py - 9.0)
          }
          pptx_chart_label(
            object,
            label_font,
            data_label_size,
            data_label_color,
            label_text,
            label_x,
            label_y,
          )
        }
      }
    }
    if scatter_cat_title != "" {
      let node = pptx_child(scatter_cat_axis, "title")
      let size = pptx_chart_tx_size(node, 8.0)
      let color = pptx_chart_tx_color(node, theme, black)
      let title_width = pptx_text_width(scatter_cat_title, size)
      pptx_chart_label(
        object,
        label_font,
        size,
        color,
        scatter_cat_title,
        x + width / 2.0 - title_width / 2.0,
        y + height - 8.0,
      )
    }
    if scatter_val_title != "" {
      let node = pptx_child(scatter_val_axis, "title")
      let size = pptx_chart_tx_size(node, 8.0)
      let color = pptx_chart_tx_color(node, theme, black)
      pptx_chart_label(
        object,
        label_font,
        size,
        color,
        scatter_val_title,
        x + 2.0,
        plot_y + 2.0,
      )
    }
    if pptx_child(chart_space, "dTable") is Some(_) {
      let categories = series[0].categories
      if !categories.is_empty() {
        let (table_cat, table_val) = pptx_chart_table_show(chart_space)
        let table_height = (series.length() + 1).to_double() * 12.0 + 4.0
        let table_x = plot_x
        let table_y = y + height - table_height
        let name_width = 60.0
        let value_width = Double::max(
          1.0,
          (plot_width - name_width) / categories.length().to_double(),
        )
        object.fill_color(0xffffffffU)
        object.fill_rect(
          Float::from_double(table_x),
          Float::from_double(table_y),
          Float::from_double(plot_width),
          Float::from_double(table_height),
        )
        if table_cat {
          for col, category in categories {
            let width = pptx_text_width(category, data_label_size)
            pptx_chart_label(
              object,
              label_font,
              data_label_size,
              black,
              category,
              table_x + name_width + value_width * col.to_double() +
              (value_width - width) / 2.0,
              table_y + 1.0,
            )
          }
        }
        if table_val {
          for row_index, item in series {
            let row_y = table_y + 12.0 * (row_index + 1).to_double()
            pptx_chart_label(
              object,
              label_font,
              data_label_size,
              black,
              item.name,
              table_x + 2.0,
              row_y + 1.0,
            )
            for col, value in item.values {
              if col < categories.length() {
                let text = pptx_chart_tick_text(value)
                let width = pptx_text_width(text, data_label_size)
                pptx_chart_label(
                  object,
                  label_font,
                  data_label_size,
                  black,
                  text,
                  table_x + name_width + value_width * col.to_double() +
                  (value_width - width) / 2.0,
                  row_y + 1.0,
                )
              }
            }
          }
        }
      }
    }
    return
  }
  if is_radar {
    let radar_cat_axis = pptx_child(plot_area, "catAx")
    let radar_val_axis = pptx_child(plot_area, "valAx")
    let radar_cat_title = pptx_chart_title_text(radar_cat_axis)
    let radar_val_title = pptx_chart_title_text(radar_val_axis)
    let categories = series[0].categories
    if categories.is_empty() {
      return
    }
    let mut maximum = 0.0
    for item in series {
      for value in item.values {
        maximum = Double::max(maximum, value)
      }
    }
    if maximum <= 0.0 {
      maximum = 1.0
    }
    let cx = plot_x + plot_width / 2.0
    let cy = plot_y + plot_height / 2.0
    let radius = Double::min(plot_width, plot_height) / 2.0 - 12.0
    object.line(0.5F, 0, 0, 8.0F)
    object.stroke_color(0xbfbfbffFU)
    for index, _ in categories {
      let angle = -3.141592653589793 / 2.0 +
        2.0 * 3.141592653589793 * index.to_double() /
        categories.length().to_double()
      let path = object.add_path(
        @core.Inline({
          verbs: Bytes::from_array([0, 1]),
          coordinates: [
            cx,
            cy,
            cx + @math.cos(angle) * radius,
            cy + @math.sin(angle) * radius,
          ],
        }),
      )
      object.stroke_path(path)
    }
    for item in series {
      let path = object.add_path(
        @core.Inline(
          pptx_radar_path(item.values, maximum, cx, cy, radius),
        ),
      )
      object.line(Float::from_double(item.line_width), 0, 0, 8.0F)
      object.stroke_color(item.color)
      pptx_apply_chart_dash(object, item.dash)
      object.stroke_path(path)
      object.fill_color(item.color)
      for index, value in item.values {
        if pptx_series_blank(item, index) {
          continue
        }
        let angle = -3.141592653589793 / 2.0 +
          2.0 * 3.141592653589793 * index.to_double() /
          item.values.length().to_double()
        let distance = radius * value / maximum
        object.fill_rect(
          Float::from_double(cx + @math.cos(angle) * distance - 2.0),
          Float::from_double(cy + @math.sin(angle) * distance - 2.0),
          4.0,
          4.0,
        )
        if show_values {
          let mut label_text = if show_label_categories &&
            index < categories.length() {
            categories[index] + label_separator + pptx_chart_format_number(value, label_format)
          } else {
            pptx_chart_format_number(value, label_format)
          }
          if show_label_series && item.name != "" {
            label_text = item.name + label_separator + label_text
          }
          if index < custom_labels.length() &&
            custom_labels[index] != "" {
            label_text = custom_labels[index]
          }
          if index < deleted_labels.length() && deleted_labels[index] {
            label_text = ""
          }
          let px = cx + @math.cos(angle) * distance
          let py = cy + @math.sin(angle) * distance
          let label_width = pptx_text_width(label_text, data_label_size)
          let (label_x, label_y) = if data_label_pos == "l" {
            (px - label_width - 3.0, py - 9.0)
          } else if data_label_pos == "t" {
            (px - label_width / 2.0, py - 9.0)
          } else if data_label_pos == "b" {
            (px - label_width / 2.0, py + 12.0)
          } else if data_label_pos == "ctr" {
            (px - label_width / 2.0, py - 4.0)
          } else {
            (px + 3.0, py - 9.0)
          }
          pptx_chart_label(
            object,
            label_font,
            data_label_size,
            data_label_color,
            label_text,
            label_x,
            label_y,
          )
        }
      }
    }
    for index, category in categories {
      let angle = -3.141592653589793 / 2.0 +
        2.0 * 3.141592653589793 * index.to_double() /
        categories.length().to_double()
      let width = pptx_text_width(category, data_label_size)
      pptx_chart_label(
        object,
        label_font,
        data_label_size,
        black,
        category,
        cx + @math.cos(angle) * (radius + 8.0) - width / 2.0,
        cy + @math.sin(angle) * (radius + 8.0),
      )
    }
    if radar_cat_title != "" {
      let node = pptx_child(radar_cat_axis, "title")
      let size = pptx_chart_tx_size(node, 8.0)
      let color = pptx_chart_tx_color(node, theme, black)
      let title_width = pptx_text_width(radar_cat_title, size)
      pptx_chart_label(
        object,
        label_font,
        size,
        color,
        radar_cat_title,
        x + width / 2.0 - title_width / 2.0,
        y + height - 8.0,
      )
    }
    if radar_val_title != "" {
      let node = pptx_child(radar_val_axis, "title")
      let size = pptx_chart_tx_size(node, 8.0)
      let color = pptx_chart_tx_color(node, theme, black)
      pptx_chart_label(
        object,
        label_font,
        size,
        color,
        radar_val_title,
        x + 2.0,
        plot_y + 2.0,
      )
    }
    if pptx_child(chart_space, "dTable") is Some(_) {
      let table_height = (series.length() + 1).to_double() * 12.0 + 4.0
      let table_x = plot_x
      let table_y = y + height - table_height
      let name_width = 60.0
      let value_width = Double::max(
        1.0,
        (plot_width - name_width) / categories.length().to_double(),
      )
      object.fill_color(0xffffffffU)
      object.fill_rect(
        Float::from_double(table_x),
        Float::from_double(table_y),
        Float::from_double(plot_width),
        Float::from_double(table_height),
      )
      for col, category in categories {
        let width = pptx_text_width(category, data_label_size)
        pptx_chart_label(
          object,
          label_font,
          data_label_size,
          black,
          category,
          table_x + name_width + value_width * col.to_double() +
          (value_width - width) / 2.0,
          table_y + 1.0,
        )
      }
      for row_index, item in series {
        let row_y = table_y + 12.0 * (row_index + 1).to_double()
        pptx_chart_label(
          object,
          label_font,
          data_label_size,
          black,
          item.name,
          table_x + 2.0,
          row_y + 1.0,
        )
        for col, value in item.values {
          if col < categories.length() {
            let text = pptx_chart_tick_text(value)
            let width = pptx_text_width(text, data_label_size)
            pptx_chart_label(
              object,
              label_font,
              data_label_size,
              black,
              text,
              table_x + name_width + value_width * col.to_double() +
              (value_width - width) / 2.0,
              row_y + 1.0,
            )
          }
        }
      }
    }
    return
  }
  if is_pie {
    let values = series[0].values
    let pie_labels = match pptx_child(Some(chart), "dLbls") {
      Some(labels) => {
        let show_val = match pptx_child(Some(labels), "showVal") {
          Some(value) => pptx_attribute(value.element, "val", "0") != "0"
          None => false
        }
        let show_percent = match pptx_child(Some(labels), "showPercent") {
          Some(value) => pptx_attribute(value.element, "val", "1") != "0"
          None => !show_val
        }
        let show_cat = match pptx_child(Some(labels), "showCatName") {
          Some(value) => pptx_attribute(value.element, "val", "0") != "0"
          None => false
        }
        let show_ser = match pptx_child(Some(labels), "showSerName") {
          Some(value) => pptx_attribute(value.element, "val", "0") != "0"
          None => false
        }
        (show_val, show_percent, show_cat, show_ser)
      }
      None => (false, true, false, false)
    }
    let total = values.fold(init=0.0, (sum, value) => sum + value)
    if total <= 0.0 {
      return
    }
    let cx = x + width / 2.0
    let cy = y + height / 2.0 + 8.0
    let radius = Double::min(width, height) / 2.0 - 24.0
    let hole_size = if is_doughnut {
      match pptx_child(Some(chart), "holeSize") {
        Some(value) =>
          @string.parse_double(pptx_attribute(value.element, "val", "50")) catch {
            _ => 50.0
          }
        None => 50.0
      }
    } else {
      0.0
    }
    let hole_radius = radius * hole_size / 100.0
    let label_pos = match pptx_child(
      pptx_child(Some(chart), "dLbls"), "dLblPos",
    ) {
      Some(value) => pptx_attribute(value.element, "val", "bestFit")
      None => "bestFit"
    }
    let label_radius = if is_doughnut {
      match label_pos {
        "outEnd" => radius * 1.1
        "inEnd" => hole_radius * 0.7
        "ctr" => (radius + hole_radius) / 2.0
        _ => (radius + hole_radius) / 2.0
      }
    } else {
      match label_pos {
        "outEnd" => radius * 1.15
        "inEnd" => radius * 0.45
        "ctr" => radius * 0.6
        _ => radius * 0.7
      }
    }
    let pie_leader_lines = match pptx_child(
      pptx_child(Some(chart), "dLbls"), "showLeaderLines",
    ) {
      Some(value) => pptx_attribute(value.element, "val", "1") != "0"
      None => true
    }
    let first_angle = match pptx_child(Some(chart), "firstSliceAng") {
      Some(value) =>
        @string.parse_double(pptx_attribute(value.element, "val", "0")) catch {
          _ => 0.0
        }
      None => 0.0
    }
    let mut start = -3.141592653589793 / 2.0 +
      first_angle * 3.141592653589793 / 180.0
    let explosions = series[0].explosions
    for index, value in values {
      let sweep = 2.0 * 3.141592653589793 * value / total
      let mid = start + sweep / 2.0
      let explosion = if index < explosions.length() {
        explosions[index]
      } else {
        0.0
      }
      let offset = radius * explosion / 100.0
      let slice_cx = cx + @math.cos(mid) * offset
      let slice_cy = cy + @math.sin(mid) * offset
      let path = object.add_path(
        @core.Inline(pptx_pie_path(slice_cx, slice_cy, radius, start, sweep)),
      )
      let fill = if index < series[0].point_colors.length() &&
        series[0].point_colors[index] != 0U {
        series[0].point_colors[index]
      } else {
        palette[index % palette.length()]
      }
      object.fill_color(fill)
      object.fill_path(path, 0)
      let parts : Array[String] = []
      if pie_labels.3 && series[0].name != "" {
        parts.push(series[0].name)
      }
      if pie_labels.2 && index < series[0].categories.length() {
        parts.push(series[0].categories[index])
      }
      if pie_labels.0 {
        parts.push(pptx_chart_format_number(value, label_format))
      }
      if pie_labels.1 {
        parts.push(pptx_chart_percent_text(value, total, label_format))
      }
      let mut label = parts.join(label_separator)
      if index < custom_labels.length() && custom_labels[index] != "" {
        label = custom_labels[index]
      }
      if index < deleted_labels.length() && deleted_labels[index] {
        label = ""
      }
      if label != "" {
        let label_width = pptx_text_width(label, data_label_size)
        let label_x = slice_cx +
          @math.cos(mid) * label_radius - label_width / 2.0
        let label_y = slice_cy + @math.sin(mid) * label_radius
        if pie_leader_lines && label_radius > radius {
          let path = object.add_path(
            @core.Inline({
              verbs: Bytes::from_array([0, 1, 4]),
              coordinates: [
                slice_cx + @math.cos(mid) * radius,
                slice_cy + @math.sin(mid) * radius,
                label_x + label_width / 2.0,
                label_y,
              ],
            }),
          )
          let leader_lines = pptx_child(chart_space, "leaderLines")
          let leader_sp_pr = pptx_child(leader_lines, "spPr")
          let (leader_color, leader_width) = pptx_chart_line_style(
            leader_sp_pr, theme, 0x808080ffU, 0.75,
          )
          let leader_dash = match pptx_child(
            pptx_child(leader_sp_pr, "ln"), "prstDash",
          ) {
            Some(value) => pptx_attribute(value.element, "val", "solid")
            None => "solid"
          }
          object.line(Float::from_double(leader_width), 0, 0, 8.0F)
          pptx_apply_chart_dash(object, leader_dash)
          object.stroke_color(leader_color)
          object.stroke_path(path)
        }
        pptx_chart_label(
          object,
          label_font,
          data_label_size,
          data_label_color,
          label,
          label_x,
          label_y,
        )
      }
      start += sweep
    }
    if is_doughnut && hole_radius > 0.0 {
      let hole = object.add_path(
        @core.Inline(pptx_circle_path(cx, cy, hole_radius)),
      )
      object.fill_color(0xffffffffU)
      object.fill_path(hole, 0)
    }
    let categories = series[0].categories
    if pptx_child(chart_space, "dTable") is Some(_) && !categories.is_empty() {
      let (table_cat, table_val) = pptx_chart_table_show(chart_space)
      let table_height = (series.length() + 1).to_double() * 12.0 + 4.0
      let table_x = plot_x
      let table_y = y + height - table_height
      let name_width = 60.0
      let value_width = Double::max(
        1.0,
        (plot_width - name_width) / categories.length().to_double(),
      )
      object.fill_color(0xffffffffU)
      object.fill_rect(
        Float::from_double(table_x),
        Float::from_double(table_y),
        Float::from_double(plot_width),
        Float::from_double(table_height),
      )
      if table_cat {
        for col, category in categories {
          let width = pptx_text_width(category, data_label_size)
          pptx_chart_label(
            object,
            label_font,
            data_label_size,
            black,
            category,
            table_x + name_width + value_width * col.to_double() +
            (value_width - width) / 2.0,
            table_y + 1.0,
          )
        }
      }
      if table_val {
        for row_index, item in series {
          let row_y = table_y + 12.0 * (row_index + 1).to_double()
          for col, value in item.values {
            if col < categories.length() {
              let text = pptx_chart_tick_text(value)
              let width = pptx_text_width(text, data_label_size)
              pptx_chart_label(
                object,
                label_font,
                data_label_size,
                black,
                text,
                table_x + name_width + value_width * col.to_double() +
                (value_width - width) / 2.0,
                row_y + 1.0,
              )
            }
          }
        }
      }
    }
    return
  }
  let categories = series[0].categories
  let cat_axis = pptx_child(plot_area, "catAx")
  let val_axis = pptx_child(plot_area, "valAx")
  let cat_axis_title = pptx_chart_title_text(cat_axis)
  let val_axis_title = pptx_chart_title_text(val_axis)
  let data_table = pptx_child(chart_space, "dTable")
  let show_data_table = data_table is Some && !categories.is_empty()
  let mut show_cat = true
  let mut show_ser = true
  let mut show_val = true
  let mut show_grid = true
  match data_table {
    Some(value) => {
      show_cat = pptx_attribute(value.element, "showCatName", "1") != "0"
      show_ser = pptx_attribute(value.element, "showSerName", "1") != "0"
      show_val = pptx_attribute(value.element, "showVal", "1") != "0"
      show_grid = [
        "showHorzBorder", "showVertBorder", "showOutline",
      ].any(fn(key) {
        pptx_attribute(value.element, key, "1") != "0"
      })
    }
    None => ()
  }
  let header_rows = if show_cat { 1 } else { 0 }
  let table_rows = series.length() + header_rows
  let table_height = if show_data_table {
    table_rows.to_double() * 12.0 + 4.0
  } else {
    0.0
  }
  if show_data_table {
    plot_height = Double::max(1.0, plot_height - table_height)
  }
  let count = Double::max(1.0, categories.length().to_double())
  let slot = if horizontal { plot_height / count } else { plot_width / count }
  let gap_width = match pptx_child(Some(chart), "gapWidth") {
    Some(value) =>
      @string.parse_double(pptx_attribute(value.element, "val", "150")) catch {
        _ => 150.0
      }
    None => 150.0
  }
  let overlap = match pptx_child(Some(chart), "overlap") {
    Some(value) =>
      @string.parse_double(pptx_attribute(value.element, "val", "0")) catch {
        _ => 0.0
      }
    None => 0.0
  }
  let cluster_width = slot * 100.0 / (100.0 + Double::max(gap_width, 0.0))
  let mut maximum = 0.0
  let mut minimum = 0.0
  if stacked {
    for index in 0..<categories.length() {
      let mut sum = 0.0
      for item in series {
        if index < item.values.length() {
          sum += item.values[index]
        }
      }
      maximum = Double::max(maximum, sum)
      minimum = Double::min(minimum, sum)
    }
  } else {
    for item in series {
      for value in item.values {
        maximum = Double::max(maximum, value)
        minimum = Double::min(minimum, value)
      }
    }
  }
  if percent_stacked {
    maximum = 100.0
    minimum = 0.0
  }
  let (nice_step, nice_high) = pptx_chart_nice_axis(
    maximum,
    if horizontal {
      plot_width
    } else {
      plot_height
    },
  )
  let mut step = nice_step
  let mut axis_high = nice_high
  let mut axis_low = 0.0
  let mut axis_low_explicit = false
  let mut minor_unit = 0.0
  let mut minor_gridlines = false
  let mut axis_format = ""
  // value axis labels
  let value_axis_visible = match pptx_child(plot_area, "valAx") {
    Some(value) =>
      pptx_attribute(value.element, "delete", "0") != "1" &&
      (match pptx_child(Some(value), "tickLblPos") {
        Some(position) =>
          pptx_attribute(position.element, "val", "nextTo") != "none"
        None => true
      })
    None => false
  }
  let mut gridlines = false
  match pptx_child(plot_area, "valAx") {
    Some(value) => {
      gridlines = pptx_child(Some(value), "majorGridlines") is Some(_)
      minor_gridlines = pptx_child(Some(value), "minorGridlines") is Some(_)
      let major_unit = match pptx_child(Some(value), "majorUnit") {
        Some(unit) =>
          @string.parse_double(pptx_attribute(unit.element, "val", "0")) catch {
            _ => 0.0
          }
        None => 0.0
      }
      if major_unit > 0.0 {
        step = major_unit
        axis_high = @math.ceil(maximum / step - 1.0e-9) * step
        if axis_high <= 0.0 {
          axis_high = step
        }
      }
      minor_unit = match pptx_child(Some(value), "minorUnit") {
        Some(unit) =>
          @string.parse_double(pptx_attribute(unit.element, "val", "0")) catch {
            _ => 0.0
          }
        None => 0.0
      }
      axis_format = match pptx_child(Some(value), "numFmt") {
        Some(format) => pptx_attribute(format.element, "formatCode", "")
        None => ""
      }
      let scaling = pptx_child(Some(value), "scaling")
      match pptx_child(scaling, "min") {
        Some(minimum_node) => {
          let axis_min = @string.parse_double(
            pptx_attribute(minimum_node.element, "val", "0"),
          ) catch {
            _ => 0.0
          }
          if axis_min < axis_high {
            axis_low = axis_min
            axis_low_explicit = true
          }
        }
        None => ()
      }
      match pptx_child(scaling, "max") {
        Some(maximum_node) => {
          let axis_max = @string.parse_double(
            pptx_attribute(maximum_node.element, "val", "0"),
          ) catch {
            _ => 0.0
          }
          if axis_max > 0.0 {
            axis_high = axis_max
          }
        }
        None => ()
      }
    }
    None => ()
  }
  if !axis_low_explicit && minimum < axis_low {
    axis_low = minimum
  }
  if axis_high <= axis_low {
    axis_high = axis_low + 1.0
  }
  if minor_unit <= 0.0 {
    minor_unit = step / 5.0
  }
  let val_axis_node = pptx_child(plot_area, "valAx")
  let cat_axis_node = pptx_child(plot_area, "catAx")
  let tick_label_size = pptx_chart_tx_size(val_axis_node, label_size)
  let tick_label_color = pptx_chart_tx_color(val_axis_node, theme, black)
  let cat_label_size = pptx_chart_tx_size(cat_axis_node, label_size)
  let cat_label_color = pptx_chart_tx_color(cat_axis_node, theme, black)
  let (major_grid_color, major_grid_width) = pptx_chart_line_style(
    pptx_child(pptx_child(val_axis_node, "majorGridlines"), "spPr"),
    theme,
    0xd9d9d9ffU,
    0.75,
  )
  let major_grid_dash = match pptx_child(
    pptx_child(
      pptx_child(pptx_child(val_axis_node, "majorGridlines"), "spPr"), "ln",
    ), "prstDash",
  ) {
    Some(value) => pptx_attribute(value.element, "val", "solid")
    None => "solid"
  }
  let (minor_grid_color, minor_grid_width) = pptx_chart_line_style(
    pptx_child(pptx_child(val_axis_node, "minorGridlines"), "spPr"),
    theme,
    0xf2f2f2ffU,
    0.5,
  )
  let minor_grid_dash = match pptx_child(
    pptx_child(
      pptx_child(pptx_child(val_axis_node, "minorGridlines"), "spPr"), "ln",
    ), "prstDash",
  ) {
    Some(value) => pptx_attribute(value.element, "val", "solid")
    None => "solid"
  }
  match pptx_fill_element(pptx_child(plot_area, "spPr")) {
    Some(fill) =>
      match pptx_resolve_paint(fill, theme, None) {
        PptxPaintSolid(color, _) => {
          object.fill_color(color)
          object.fill_rect(
            Float::from_double(plot_x),
            Float::from_double(plot_y),
            Float::from_double(plot_width),
            Float::from_double(plot_height),
          )
        }
        PptxPaintGradient(node, paint_theme) =>
          match pptx_gradient_node(
            Some(node),
            plot_x,
            plot_y,
            plot_width,
            plot_height,
            paint_theme,
          ) {
            Some(paint) => {
              object.fill_paint(object.add_paint(paint))
              object.fill_rect(
                Float::from_double(plot_x),
                Float::from_double(plot_y),
                Float::from_double(plot_width),
                Float::from_double(plot_height),
              )
            }
            None => ()
          }
        PptxPaintNone => ()
      }
    None => ()
  }
  if axis_low < 0.0 {
    let zero = pptx_chart_fraction(0.0, axis_low, axis_high, axis_flip)
    object.fill_color(0x808080ffU)
    if horizontal {
      object.fill_rect(
        Float::from_double(plot_x + plot_width * zero - 0.5),
        Float::from_double(plot_y),
        1.0F,
        Float::from_double(plot_height),
      )
    } else {
      object.fill_rect(
        Float::from_double(plot_x),
        Float::from_double(
          plot_y + plot_height - plot_height * zero - 0.5,
        ),
        Float::from_double(plot_width),
        1.0F,
      )
    }
  }
  let tick_mark_mode = match pptx_child(val_axis_node, "majorTickMark") {
    Some(value) => pptx_attribute(value.element, "val", "none")
    None => "none"
  }
  let minor_tick_mode = match pptx_child(val_axis_node, "minorTickMark") {
    Some(value) => pptx_attribute(value.element, "val", "none")
    None => "none"
  }
  let tick_lbl_skip = match pptx_child(val_axis_node, "tickLblSkip") {
    Some(value) =>
      Double::max(
        1.0,
        (@string.parse_double(pptx_attribute(value.element, "val", "1")) catch {
          _ => 1.0
        }),
      ).to_int()
    None => 1
  }
  let mut tick_index = 0
  let mut tick = axis_low
  while value_axis_visible && tick <= axis_high + step * 1.0e-6 {
    if minor_gridlines {
      for index in 1..<5 {
        let value = tick + minor_unit * index.to_double()
        if value > axis_high + 1.0e-6 {
          break
        }
        let grid_fraction = pptx_chart_fraction(
          value, axis_low, axis_high, axis_flip,
        )
        let coordinates : Array[Double] = if horizontal {
          [
            plot_x + plot_width * grid_fraction,
            plot_y,
            plot_x + plot_width * grid_fraction,
            plot_y + plot_height,
          ]
        } else {
          [
            plot_x,
            plot_y + plot_height - plot_height * grid_fraction,
            plot_x + plot_width,
            plot_y + plot_height - plot_height * grid_fraction,
          ]
        }
        object.line(Float::from_double(minor_grid_width), 0, 0, 8.0F)
        pptx_apply_chart_dash(object, minor_grid_dash)
        object.stroke_color(minor_grid_color)
        let path = object.add_path(
          @core.Inline({ verbs: Bytes::from_array([0, 1]), coordinates }),
        )
        object.stroke_path(path)
      }
    }
    if gridlines {
      let grid_fraction = pptx_chart_fraction(
        tick, axis_low, axis_high, axis_flip,
      )
      let coordinates : Array[Double] = if horizontal {
        [
          plot_x + plot_width * grid_fraction,
          plot_y,
          plot_x + plot_width * grid_fraction,
          plot_y + plot_height,
        ]
      } else {
        [
          plot_x,
          plot_y + plot_height - plot_height * grid_fraction,
          plot_x + plot_width,
          plot_y + plot_height - plot_height * grid_fraction,
        ]
      }
      object.line(Float::from_double(major_grid_width), 0, 0, 8.0F)
      pptx_apply_chart_dash(object, major_grid_dash)
      object.stroke_color(major_grid_color)
      let path = object.add_path(
        @core.Inline({ verbs: Bytes::from_array([0, 1]), coordinates }),
      )
      object.stroke_path(path)
    }
    if tick_mark_mode != "none" {
      let mark_fraction = pptx_chart_fraction(
        tick, axis_low, axis_high, axis_flip,
      )
      let coordinates : Array[Double] = if horizontal {
        let base = plot_y + plot_height
        let end = match tick_mark_mode {
          "in" => base - 3.0
          "out" => base + 3.0
          "cross" => base + 3.0
          _ => base
        }
        let start = if tick_mark_mode == "cross" { base - 3.0 } else { base }
        [plot_x + plot_width * mark_fraction, start,
         plot_x + plot_width * mark_fraction, end]
      } else {
        let base = plot_x
        let end = match tick_mark_mode {
          "in" => base + 3.0
          "out" => base - 3.0
          "cross" => base + 3.0
          _ => base
        }
        let start = if tick_mark_mode == "cross" { base - 3.0 } else { base }
        [start, plot_y + plot_height - plot_height * mark_fraction,
         end, plot_y + plot_height - plot_height * mark_fraction]
      }
      object.line(0.75F, 0, 0, 8.0F)
      object.stroke_color(0x808080ffU)
      let mark_path = object.add_path(
        @core.Inline({ verbs: Bytes::from_array([0, 1]), coordinates }),
      )
      object.stroke_path(mark_path)
    }
    if minor_tick_mode != "none" {
      for minor_index in 1..<5 {
        let minor_value = tick + minor_unit * minor_index.to_double()
        if minor_value > axis_high + 1.0e-6 {
          break
        }
        let minor_fraction = pptx_chart_fraction(
          minor_value, axis_low, axis_high, axis_flip,
        )
        let mark_coordinates : Array[Double] = if horizontal {
          let base = plot_y + plot_height
          let end = match minor_tick_mode {
            "in" => base - 2.0
            "out" => base + 2.0
            "cross" => base + 2.0
            _ => base
          }
          let start = if minor_tick_mode == "cross" { base - 2.0 } else { base }
          [plot_x + plot_width * minor_fraction, start,
           plot_x + plot_width * minor_fraction, end]
        } else {
          let base = plot_x
          let end = match minor_tick_mode {
            "in" => base + 2.0
            "out" => base - 2.0
            "cross" => base + 2.0
            _ => base
          }
          let start = if minor_tick_mode == "cross" { base - 2.0 } else { base }
          [start, plot_y + plot_height - plot_height * minor_fraction,
           end, plot_y + plot_height - plot_height * minor_fraction]
        }
        object.line(0.5F, 0, 0, 8.0F)
        object.stroke_color(0x808080ffU)
        let mark_path = object.add_path(
          @core.Inline({ verbs: Bytes::from_array([0, 1]), coordinates: mark_coordinates }),
        )
        object.stroke_path(mark_path)
      }
    }
    if tick_index % tick_lbl_skip == 0 {
    let display_tick = if axis_flip {
      axis_high + axis_low - tick
    } else {
      tick
    }
    let text = pptx_chart_format_number(display_tick, axis_format)
    if horizontal {
      pptx_chart_label(
        object,
        label_font,
        tick_label_size,
        tick_label_color,
        text,
        plot_x + plot_width * pptx_chart_fraction(tick, axis_low, axis_high, axis_flip) - 6.0,
        y + height - 6.0,
      )
    } else {
      let label_width = pptx_text_width(text, tick_label_size)
      pptx_chart_label(
        object,
        label_font,
        tick_label_size,
        tick_label_color,
        text,
        plot_x - label_width - 4.0,
        plot_y + plot_height - plot_height * pptx_chart_fraction(tick, axis_low, axis_high, axis_flip),
      )
    }
    }
    tick_index += 1
    tick += step
  }
  // category labels
  let category_axis_visible = match pptx_child(plot_area, "catAx") {
    Some(value) =>
      pptx_attribute(value.element, "delete", "0") != "1" &&
      (match pptx_child(Some(value), "tickLblPos") {
        Some(position) =>
          pptx_attribute(position.element, "val", "nextTo") != "none"
        None => true
      })
    None => true
  }
  let cat_tick_skip = match pptx_child(cat_axis_node, "tickLblSkip") {
    Some(value) =>
      Double::max(
        1.0,
        (@string.parse_double(pptx_attribute(value.element, "val", "1")) catch {
          _ => 1.0
        }),
      ).to_int()
    None => 1
  }
  let cat_minor_tick_mark = match pptx_child(cat_axis_node, "minorTickMark") {
    Some(value) => pptx_attribute(value.element, "val", "none")
    None => "none"
  }
  let cat_tick_mark = match pptx_child(cat_axis_node, "majorTickMark") {
    Some(value) => pptx_attribute(value.element, "val", "none")
    None => "none"
  }
  for index, category in categories {
    if !category_axis_visible || index % cat_tick_skip != 0 {
      continue
    }
    if horizontal {
      let label_width = pptx_text_width(category, cat_label_size)
      pptx_chart_label(
        object,
        label_font,
        cat_label_size,
        cat_label_color,
        category,
        plot_x - label_width - 4.0,
        plot_y + slot * index.to_double() + slot / 2.0,
      )
    } else {
      let label_width = pptx_text_width(category, cat_label_size)
      pptx_chart_label(
        object,
        label_font,
        cat_label_size,
        cat_label_color,
        category,
        plot_x + slot * index.to_double() + (slot - label_width) / 2.0,
        y + height - 4.0,
      )
    }
  }
  if category_axis_visible && cat_tick_mark != "none" {
    for index in 0..<categories.length() {
      let coordinates : Array[Double] = if horizontal {
        let base = plot_x
        let center = plot_y + slot * index.to_double() + slot / 2.0
        let end = match cat_tick_mark {
          "in" => base + 3.0
          "out" => base - 3.0
          "cross" => base + 3.0
          _ => base
        }
        let start = if cat_tick_mark == "cross" { base - 3.0 } else { base }
        [start, center, end, center]
      } else {
        let base = plot_y + plot_height
        let center = plot_x + slot * index.to_double() + slot / 2.0
        let end = match cat_tick_mark {
          "in" => base - 3.0
          "out" => base + 3.0
          "cross" => base + 3.0
          _ => base
        }
        let start = if cat_tick_mark == "cross" { base - 3.0 } else { base }
        [center, start, center, end]
      }
      object.line(0.75F, 0, 0, 8.0F)
      object.stroke_color(0x808080ffU)
      let path = object.add_path(
        @core.Inline({ verbs: Bytes::from_array([0, 1]), coordinates }),
      )
      object.stroke_path(path)
    }
  }
  if category_axis_visible && cat_minor_tick_mark != "none" {
    for index in 1..<categories.length() {
      let coordinates : Array[Double] = if horizontal {
        let base = plot_x
        let center = plot_y + slot * index.to_double()
        let end = match cat_minor_tick_mark {
          "in" => base + 2.0
          "out" => base - 2.0
          "cross" => base + 2.0
          _ => base
        }
        let start = if cat_minor_tick_mark == "cross" { base - 2.0 } else { base }
        [start, center, end, center]
      } else {
        let base = plot_y + plot_height
        let center = plot_x + slot * index.to_double()
        let end = match cat_minor_tick_mark {
          "in" => base - 2.0
          "out" => base + 2.0
          "cross" => base + 2.0
          _ => base
        }
        let start = if cat_minor_tick_mark == "cross" { base - 2.0 } else { base }
        [center, start, center, end]
      }
      object.line(0.5F, 0, 0, 8.0F)
      object.stroke_color(0x808080ffU)
      let path = object.add_path(
        @core.Inline({ verbs: Bytes::from_array([0, 1]), coordinates }),
      )
      object.stroke_path(path)
    }
  }
  let (plot_border_color, plot_border_width) = pptx_chart_line_style(
    pptx_child(plot_area, "spPr"), theme, 0xbfbfbffFU, 1.0,
  )
  let plot_border_dash = match pptx_child(
    pptx_child(pptx_child(plot_area, "spPr"), "ln"), "prstDash",
  ) {
    Some(value) => pptx_attribute(value.element, "val", "solid")
    None => "solid"
  }
  object.line(Float::from_double(plot_border_width), 0, 0, 8.0F)
  pptx_apply_chart_dash(object, plot_border_dash)
  object.stroke_color(plot_border_color)
  object.stroke_rect(
    Float::from_double(plot_x),
    Float::from_double(plot_y),
    Float::from_double(plot_width),
    Float::from_double(plot_height),
  )
  let series_count = series.length().to_double()
  if horizontal {
    if stacked {
      for index in 0..<categories.length() {
        let mut positive = 0.0
        let mut negative = 0.0
        for item in series {
          if index < item.values.length() {
            if pptx_series_blank(item, index) {
              continue
            }
            let value = item.values[index]
            let start = if value >= 0.0 { positive } else { negative }
            let next = start + value
            let start_fraction = pptx_chart_fraction(
              start, axis_low, axis_high, axis_flip,
            )
            let next_fraction = pptx_chart_fraction(
              next, axis_low, axis_high, axis_flip,
            )
            let bar_width = plot_width *
              (next_fraction - start_fraction).abs()
            let bar_x = plot_x +
              plot_width * Double::min(start_fraction, next_fraction)
            object.fill_color(pptx_series_point_color(item, index))
            let bar_y = plot_y +
              slot * index.to_double() +
              (slot - cluster_width) / 2.0
            object.fill_rect(
              Float::from_double(bar_x),
              Float::from_double(bar_y),
              Float::from_double(bar_width),
              Float::from_double(cluster_width),
            )
            pptx_draw_bar_border(
              object, item, bar_x, bar_y, bar_width, cluster_width,
            )
            if value >= 0.0 {
              positive = next
            } else {
              negative = next
            }
          }
        }
      }
    } else {
      let bar_width = cluster_width / series_count
      let step = bar_width * (1.0 - Double::min(overlap, 100.0) / 100.0)
      let total = step * (series_count - 1.0) + bar_width
      for index in 0..<categories.length() {
        for s, item in series {
          if index < item.values.length() {
            if pptx_series_blank(item, index) {
              continue
            }
            let value = item.values[index]
            let zero = pptx_chart_fraction(0.0, axis_low, axis_high, axis_flip)
            let fraction = pptx_chart_fraction(value, axis_low, axis_high, axis_flip)
            let bar_x = plot_x +
              plot_width * Double::min(fraction, zero)
            let bar_width_value = plot_width *
              (fraction - zero).abs()
            object.fill_color(pptx_series_point_color(item, index))
            let bar_y = plot_y +
              slot * index.to_double() +
              (slot - total) / 2.0 +
              step * s.to_double()
            object.fill_rect(
              Float::from_double(bar_x),
              Float::from_double(bar_y),
              Float::from_double(bar_width_value),
              Float::from_double(bar_width),
            )
            pptx_draw_bar_border(
              object, item, bar_x, bar_y, bar_width_value, bar_width,
            )
          }
        }
      }
    }
  } else if stacked {
    for index in 0..<categories.length() {
      let mut positive = 0.0
      let mut negative = 0.0
      for item in series {
        if index < item.values.length() {
          if pptx_series_blank(item, index) {
            continue
          }
          let value = item.values[index]
          let start = if value >= 0.0 { positive } else { negative }
          let next = start + value
          let start_fraction = pptx_chart_fraction(
            start, axis_low, axis_high, axis_flip,
          )
          let next_fraction = pptx_chart_fraction(
            next, axis_low, axis_high, axis_flip,
          )
          let bar_height = plot_height *
            (next_fraction - start_fraction).abs()
          let bar_y = plot_y + plot_height -
            plot_height * Double::max(start_fraction, next_fraction)
          object.fill_color(pptx_series_point_color(item, index))
          let bar_x = plot_x +
            slot * index.to_double() +
            (slot - cluster_width) / 2.0
          object.fill_rect(
            Float::from_double(bar_x),
            Float::from_double(bar_y),
            Float::from_double(cluster_width),
            Float::from_double(bar_height),
          )
          pptx_draw_bar_border(
            object, item, bar_x, bar_y, cluster_width, bar_height,
          )
          if value >= 0.0 {
            positive = next
          } else {
            negative = next
          }
        }
      }
    }
  } else if is_area {
    for item in series {
      if item.values.is_empty() {
        continue
      }
      let area_path = object.add_path(
        @core.Inline(
          pptx_area_path(
            item.values,
            axis_high,
            axis_low,
            axis_flip,
            item.blanks,
            blanks_mode,
            plot_x,
            plot_y,
            plot_width,
            plot_height,
          ),
        ),
      )
      object.fill_color(item.color)
      object.fill_path(area_path, 0)
      let line_path = object.add_path(
        @core.Inline(
          pptx_line_path(
            item.values,
            axis_high,
            axis_low,
            axis_flip,
            item.blanks,
            blanks_mode,
            plot_x,
            plot_y,
            plot_width,
            plot_height,
          ),
        ),
      )
      object.line(Float::from_double(item.line_width), 0, 0, 8.0F)
      object.stroke_color(item.color)
      pptx_apply_chart_dash(object, item.dash)
      object.stroke_path(line_path)
    }
  } else if line_chart is Some(_) {
    for item in series {
      if item.values.is_empty() {
        continue
      }
      let path = object.add_path(
        @core.Inline(
          pptx_line_path(
            item.values,
            axis_high,
            axis_low,
            axis_flip,
            item.blanks,
            blanks_mode,
            plot_x,
            plot_y,
            plot_width,
            plot_height,
          ),
        ),
      )
      object.line(Float::from_double(item.line_width), 0, 0, 8.0F)
      object.stroke_color(item.color)
      pptx_apply_chart_dash(object, item.dash)
      object.stroke_path(path)
      object.fill_color(item.color)
      let value_count = item.values.length().to_double()
      for index, value in item.values {
        let px = if value_count <= 1.0 {
          plot_x + plot_width / 2.0
        } else {
          plot_x + plot_width * index.to_double() / (value_count - 1.0)
        }
        let py = plot_y + plot_height - plot_height * pptx_chart_fraction(value, axis_low, axis_high, axis_flip)
        pptx_draw_chart_marker(object, item, px, py)
      }
    }
  } else {
    let bar_width = cluster_width / series_count
    let step = bar_width * (1.0 - Double::min(overlap, 100.0) / 100.0)
    let total = step * (series_count - 1.0) + bar_width
    for index in 0..<categories.length() {
      for s, item in series {
        if index < item.values.length() {
          if pptx_series_blank(item, index) {
            continue
          }
          let value = item.values[index]
          let zero = pptx_chart_fraction(0.0, axis_low, axis_high, axis_flip)
          let fraction = pptx_chart_fraction(value, axis_low, axis_high, axis_flip)
          let bar_height = plot_height * (fraction - zero).abs()
          let bar_y = plot_y + plot_height -
            plot_height * Double::max(fraction, zero)
          object.fill_color(pptx_series_point_color(item, index))
          let bar_x = plot_x +
            slot * index.to_double() +
            (slot - total) / 2.0 +
            step * s.to_double()
          object.fill_rect(
            Float::from_double(bar_x),
            Float::from_double(bar_y),
            Float::from_double(bar_width),
            Float::from_double(bar_height),
          )
          pptx_draw_bar_border(
            object, item, bar_x, bar_y, bar_width, bar_height,
          )
        }
      }
    }
  }
  if show_values && !is_pie && !is_scatter && !is_bubble && !is_radar {
    if stacked {
      for index in 0..<categories.length() {
        let mut positive = 0.0
        let mut negative = 0.0
        for item in series {
          if index >= item.values.length() {
            continue
          }
          let value = item.values[index]
          let start = if value >= 0.0 { positive } else { negative }
          let next = start + value
          let mut text = if show_label_categories &&
            index < categories.length() {
            categories[index] + label_separator + pptx_chart_format_number(value, label_format)
          } else {
            pptx_chart_format_number(value, label_format)
          }
          if show_label_series && item.name != "" {
            text = item.name + label_separator + text
          }
          if index < custom_labels.length() && custom_labels[index] != "" {
            text = custom_labels[index]
          }
          if index < deleted_labels.length() && deleted_labels[index] {
            text = ""
          }
          let label_width = pptx_text_width(text, data_label_size)
          let (label_x, label_y) = if horizontal {
            if value >= 0.0 {
              (
                plot_x + plot_width * pptx_chart_fraction(next, axis_low, axis_high, axis_flip) + 2.0,
                plot_y + slot * index.to_double() + slot * 0.3,
              )
            } else {
              (
                plot_x + plot_width * pptx_chart_fraction(next, axis_low, axis_high, axis_flip) - label_width - 2.0,
                plot_y + slot * index.to_double() + slot * 0.3,
              )
            }
          } else if value >= 0.0 {
            (
              plot_x + slot * index.to_double() + slot * 0.5 - label_width / 2.0,
              plot_y + plot_height -
              plot_height * pptx_chart_fraction(next, axis_low, axis_high, axis_flip) -
              9.0,
            )
          } else {
            (
              plot_x + slot * index.to_double() + slot * 0.5 - label_width / 2.0,
              plot_y + plot_height -
              plot_height * pptx_chart_fraction(next, axis_low, axis_high, axis_flip) +
              2.0,
            )
          }
          pptx_chart_label(
            object, data_label_font, data_label_size, data_label_color, text, label_x, label_y,
          )
          if value >= 0.0 {
            positive = next
          } else {
            negative = next
          }
        }
      }
    } else {
      for item in series {
        for index, value in item.values {
          let mut text = if show_label_categories &&
            index < categories.length() {
            categories[index] + label_separator + pptx_chart_format_number(value, label_format)
          } else {
            pptx_chart_format_number(value, label_format)
          }
          if show_label_series && item.name != "" {
            text = item.name + label_separator + text
          }
          if index < custom_labels.length() && custom_labels[index] != "" {
            text = custom_labels[index]
          }
          if index < deleted_labels.length() && deleted_labels[index] {
            text = ""
          }
          let label_width = pptx_text_width(text, data_label_size)
          let value_fraction = pptx_chart_fraction(value, axis_low, axis_high, axis_flip)
          let zero_fraction = pptx_chart_fraction(0.0, axis_low, axis_high, axis_flip)
          let (label_x, label_y) = if horizontal {
            let bar_x = if value >= 0.0 {
              match data_label_pos {
                "ctr" =>
                  plot_x + plot_width *
                  ((value_fraction + zero_fraction) / 2.0) -
                  label_width / 2.0
                "inEnd" =>
                  plot_x + plot_width * value_fraction - label_width - 2.0
                "inBase" => plot_x + plot_width * zero_fraction + 2.0
                _ => plot_x + plot_width * value_fraction + 2.0
              }
            } else {
              match data_label_pos {
                "ctr" =>
                  plot_x + plot_width *
                  ((value_fraction + zero_fraction) / 2.0) -
                  label_width / 2.0
                "inEnd" => plot_x + plot_width * value_fraction + 2.0
                "inBase" =>
                  plot_x + plot_width * zero_fraction - label_width - 2.0
                _ =>
                  plot_x + plot_width * value_fraction - label_width - 2.0
              }
            }
            (bar_x, plot_y + slot * index.to_double() + slot * 0.3)
          } else if line_chart is Some(_) || is_area {
            let px = plot_x +
              plot_width * index.to_double() /
              Double::max(1.0, (item.values.length() - 1).to_double())
            let py = plot_y + plot_height -
              plot_height * pptx_chart_fraction(value, axis_low, axis_high, axis_flip)
            if data_label_pos == "b" {
              (px - label_width / 2.0, py + 12.0)
            } else if data_label_pos == "l" {
              (px - label_width - 4.0, py + 4.0)
            } else if data_label_pos == "r" {
              (px + 4.0, py + 4.0)
            } else if data_label_pos == "ctr" {
              (px - label_width / 2.0, py + 4.0)
            } else {
              (px - label_width / 2.0, py - 9.0)
            }
          } else if value >= 0.0 {
            let top = plot_y + plot_height - plot_height * value_fraction
            let base = plot_y + plot_height - plot_height * zero_fraction
            let y = match data_label_pos {
              "ctr" => (top + base) / 2.0 - 4.0
              "inEnd" => top + 2.0
              "inBase" => base - 9.0
              _ => top - 9.0
            }
            (
              plot_x + slot * index.to_double() + slot * 0.5 - label_width / 2.0,
              y,
            )
          } else {
            let bottom = plot_y + plot_height - plot_height * value_fraction
            let base = plot_y + plot_height - plot_height * zero_fraction
            let y = match data_label_pos {
              "ctr" => (bottom + base) / 2.0 - 4.0
              "inEnd" => bottom - 9.0
              "inBase" => base + 2.0
              _ => bottom + 2.0
            }
            (
              plot_x + slot * index.to_double() + slot * 0.5 - label_width / 2.0,
              y,
            )
          }
          pptx_chart_label(
            object, data_label_font, data_label_size, data_label_color, text, label_x, label_y,
          )
        }
      }
    }
  }
  if cat_axis_title != "" {
    let node = pptx_child(cat_axis, "title")
    let size = pptx_chart_tx_size(node, 8.0)
    let color = pptx_chart_tx_color(node, theme, black)
    let width = pptx_text_width(cat_axis_title, size)
    pptx_chart_label(
      object,
      label_font,
      size,
      color,
      cat_axis_title,
      plot_x + plot_width / 2.0 - width / 2.0,
      y + height - 8.0,
    )
  }
  if val_axis_title != "" {
    let node = pptx_child(val_axis, "title")
    let size = pptx_chart_tx_size(node, 8.0)
    let color = pptx_chart_tx_color(node, theme, black)
    pptx_chart_label(
      object,
      label_font,
      size,
      color,
      val_axis_title,
      x + 2.0,
      plot_y + 2.0,
    )
  }
  if show_data_table {
    let table_x = plot_x
    let table_y = y + height - table_height
    let name_width = if show_ser { 60.0 } else { 0.0 }
    let value_width = Double::max(
      1.0,
      (plot_width - name_width) / count,
    )
    let row_height = 12.0
    object.fill_color(0xffffffffU)
    object.fill_rect(
      Float::from_double(table_x),
      Float::from_double(table_y),
      Float::from_double(plot_width),
      Float::from_double(table_height),
    )
    if show_grid {
      object.line(0.5F, 0, 0, 8.0F)
      object.stroke_color(0x80808080U)
      let table_columns = categories.length() +
        (if show_ser { 1 } else { 0 })
      for row in 0..<table_rows {
        for col in 0..<table_columns {
          let cell_x = if show_ser && col == 0 {
            table_x
          } else {
            let value_col = if show_ser { col - 1 } else { col }
            table_x + name_width + value_width * value_col.to_double()
          }
          let cell_w = if show_ser && col == 0 {
            name_width
          } else {
            value_width
          }
          object.stroke_rect(
            Float::from_double(cell_x),
            Float::from_double(table_y + row_height * row.to_double()),
            Float::from_double(cell_w),
            Float::from_double(row_height),
          )
        }
      }
    }
    if show_cat {
      for col, category in categories {
        let width = pptx_text_width(category, data_label_size)
        pptx_chart_label(
          object,
          label_font,
          data_label_size,
          black,
          category,
          table_x +
          name_width +
          value_width * col.to_double() +
          (value_width - width) / 2.0,
          table_y + 1.0,
        )
      }
    }
    for row_index, item in series {
      let row_y = table_y +
        row_height * (row_index + header_rows).to_double()
      if show_ser {
        pptx_chart_label(
          object,
          label_font,
          data_label_size,
          black,
          item.name,
          table_x + 2.0,
          row_y + 1.0,
        )
      }
      if show_val {
        for col, value in item.values {
          if col < categories.length() {
            let text = pptx_chart_tick_text(value)
            let width = pptx_text_width(text, data_label_size)
            pptx_chart_label(
              object,
              label_font,
              data_label_size,
              black,
              text,
              table_x +
              name_width +
              value_width * col.to_double() +
              (value_width - width) / 2.0,
              row_y + 1.0,
            )
          }
        }
      }
    }
  }
}

///|
fn pptx_u32_be(data : Bytes, offset : Int32) -> Int32 {
  (data[offset].to_int() << 24) |
  (data[offset + 1].to_int() << 16) |
  (data[offset + 2].to_int() << 8) |
  data[offset + 3].to_int()
}

///|
fn pptx_png_size(data : Bytes) -> (Int32, Int32)? {
  if data.length() < 24 || data[:8] != b"\x89PNG\r\n\x1a\n"[:] {
    return None
  }
  Some((pptx_u32_be(data, 16), pptx_u32_be(data, 20)))
}

///|
fn pptx_src_rect(shape : PptxXmlNode) -> (Double, Double, Double, Double)? {
  let rect = pptx_child(pptx_child(Some(shape), "blipFill"), "srcRect")
  match rect {
    Some(value) => {
      let factor = fn(name) {
        (@string.parse_double(pptx_attribute(value.element, name, "0")) catch {
          _ => 0.0
        }) /
        100000.0
      }
      let left = factor("l")
      let top = factor("t")
      let right = factor("r")
      let bottom = factor("b")
      if left <= 0.0 && top <= 0.0 && right <= 0.0 && bottom <= 0.0 {
        None
      } else {
        Some((left, top, right, bottom))
      }
    }
    None => None
  }
}

///|
fn pptx_picture_alpha(shape : PptxXmlNode) -> Double? {
  let blip = pptx_child(pptx_child(Some(shape), "blipFill"), "blip")
  let fix = pptx_child(blip, "alphaModFix")
  match fix {
    Some(value) =>
      match pptx_attribute(value.element, "amt", "") {
        "" => None
        text =>
          Some((@string.parse_double(text) catch { _ => 100000.0 }) / 100000.0)
      }
    None => None
  }
}

///|
/// Detect a PresentationML package.
pub fn detect(data : Bytes) -> Bool {
  if data.length() < 4 || data[0] != b'P' || data[1] != b'K' {
    return false
  }
  let pkg = @ooxml.open_ooxml(data) catch { _ => return false }
  match pkg.relationship_of_type("", "/officeDocument") {
    Some(rel) =>
      rel.target == "ppt/presentation.xml" || rel.target.has_prefix("ppt/")
    None => {
      ignore(pkg.read("ppt/presentation.xml")) catch {
        _ => return false
      }
      true
    }
  }
}

///|
/// Convert the supported PresentationML shape/text subset to BDF.
///
/// The host supplies the fonts it found (a PowerPoint font directory, for
/// example) as `db`; with faces, text measures real glyphs and the faces it
/// uses are embedded as subsets. With no database text keeps upstream's
/// estimated metrics, no font parts are written, and one warning says so.
pub fn convert(
  data : Bytes,
  title~ : String = "",
  pages~ : String = "",
  db~ : @fontdb.Database? = None,
) -> PptxResult raise {
  let presentation = pptx_presentation(data) catch {
    InvalidPptx(message) => raise PptxInvalid(message)
    error => raise PptxInvalid(error.to_string())
  }
  let pkg = @ooxml.open_ooxml(data) catch {
    _ => raise PptxInvalid("invalid PPTX package")
  }
  let meta : Map[String, Json] = {
    "source": Json::string("pptx"),
    "generator": Json::string("bdf-go/0.1"),
  }
  let core = pkg.core_properties()
  let dc : Map[String, Json] = Map([])
  let put = (key : String, values : Array[String]) => {
    if values.is_empty() {
      return
    }
    if key == "subject" {
      dc[key] = Json::array(values.map(Json::string))
    } else {
      dc[key] = Json::string(values[0])
    }
  }
  put("title", core.title)
  put("creator", core.creator)
  put("subject", core.subject)
  put("description", core.description)
  put("identifier", core.identifier)
  put("language", core.language)
  put("created", core.created)
  put("modified", core.modified)
  if core.language.is_empty() {
    let language = pptx_default_language(presentation)
    if language != "" {
      put("language", [language])
    }
  }
  if title != "" {
    dc["title"] = Json::string(title)
  }
  if !dc.is_empty() {
    meta["dc"] = Json::object(dc)
  }
  let writer = @core.DocumentWriter::new(meta=Json::object(meta))
  let theme = pptx_theme_colors(pkg)
  let theme_fonts = pptx_theme_fonts(pkg)
  let (theme_fills, theme_bg_fills, theme_lines) = pptx_theme_style_lists(pkg)
  let warnings : Array[String] = []
  let warned : Map[String, Bool] = Map([])
  let fonts = @canvas.Fonts::new(db)
  let has_fonts = fonts.has_fonts()
  let missing : Map[Int32, Bool] = Map([])
  if !has_fonts {
    warnings.push(
      "no fonts found; text is laid out with estimated metrics and not embedded",
    )
  }
  let output_pages : Array[Json] = []
  let index_runs : Array[@core.IndexRun] = []
  let index_budget = @render.TextExtractionBudget::new()
  let cache = pptx_new_render_cache()
  let mut visible_count = 0L
  for slide in presentation.slides {
    if !slide.hidden {
      visible_count += 1L
    }
  }
  let selected = if pages == "" {
    None
  } else {
    let spans = @convert.parse_pages(pages) catch { _ => None }
    @convert.page_numbers(spans, visible_count)
  }
  // The link map must be complete before rendering the first page.
  let link_pages : Map[String, Int32] = Map([])
  let mut link_visible = 0L
  let mut link_count = 0
  for slide in presentation.slides {
    if slide.hidden {
      continue
    }
    link_visible += 1L
    if selected is Some(values) && !values.contains(link_visible) {
      continue
    }
    link_count += 1
    link_pages[slide.part] = link_count
  }
  let mut visible_index = 0L
  for slide in presentation.slides {
    if slide.hidden {
      continue
    }
    visible_index += 1L
    if selected is Some(values) && !values.contains(visible_index) {
      continue
    }
    let page_index = output_pages.length()
    let root = pptx_read_xml(pkg, slide.part)
    output_pages.push(
      pptx_render_page(
        pkg,
        writer,
        theme,
        theme_fonts,
        theme_fills,
        theme_bg_fills,
        theme_lines,
        presentation.default_text_style,
        slide.part,
        root,
        presentation.width,
        presentation.height,
        page_index,
        link_pages,
        link_count,
        index_runs,
        index_budget,
        cache,
        warnings,
        warned,
        fonts,
        missing,
      ),
    )
  }
  if output_pages.is_empty() {
    let object = @core.ObjectBuilder::new()
    let hash = writer.add_part("obj", object.encode())
    output_pages.push(
      Json::object({
        "w": Json::number(
          presentation.width,
          repr=presentation.width.to_string(),
        ),
        "h": Json::number(
          presentation.height,
          repr=presentation.height.to_string(),
        ),
        "layers": Json::array([
          Json::object({
            "role": Json::string("body"),
            "obj": Json::string(hash),
          }),
        ]),
      }),
    )
  }
  let view : Map[String, Json] = {
    "id": Json::string("slides"),
    "kind": Json::string("fixed"),
    "pages": Json::array(output_pages),
  }
  if title != "" {
    view["title"] = Json::string(title)
  } else if !core.title.is_empty() {
    view["title"] = Json::string(core.title[0])
  }
  if !index_runs.is_empty() {
    let encoded = @core.encode_text_index(index_runs) catch { _ => b"" }
    if encoded.length() > 0 {
      view["textIndex"] = Json::string(writer.add_part("idx", encoded))
    }
  }
  writer.add_view(Json::object(view))
  let count = output_pages.length()
  let embedded_fonts = cache.embedded_fonts
  if has_fonts {
    match pptx_missing_glyph_warning(missing) {
      Some(message) => warnings.push(message)
      None => ()
    }
  }
  {
    bdf: writer.write_single(),
    pages: count,
    summary: "\{count} slide(s), \{embedded_fonts} embedded font(s)",
    warnings,
  }
}

///|
fn pptx_table_cell_ref(row : Int32, col : Int32) -> String {
  let mut column = col + 1
  let mut name = ""
  while column > 0 {
    let digit = (column - 1) % 26
    name = Char::from_int(65 + digit).to_string() + name
    column = (column - 1) / 26
  }
  name + (row + 1).to_string()
}

///|
fn pptx_table_cell_mark(row : Int32, col : Int32, rows : Int32, cols : Int32, row_count : Int32, col_count : Int32, first_row : Bool, first_col : Bool) -> String {
  let end_row = row + Int32::min(rows, Int32::max(1, row_count - row)) - 1
  let end_col = col + Int32::min(cols, Int32::max(1, col_count - col)) - 1
  let mut value = pptx_table_cell_ref(row, col)
  if end_row > row || end_col > col { value += ":" + pptx_table_cell_ref(end_row, end_col) }
  if first_row && row == 0 { value += " col" }
  else if first_col && col == 0 { value += " row" }
  value
}
