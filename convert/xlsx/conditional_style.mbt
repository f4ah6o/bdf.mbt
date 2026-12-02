///|
priv struct XlsxConditionalStyle {
  mut bold : Bool?
  mut italic : Bool?
  mut strike : Bool?
  mut underline : String?
  mut color : XlsxColor?
  mut fill : XlsxFill?
  mut border : XlsxBorder?
}

///|
// Skip a duplicate table differential component; upstream keeps the first.
fn xlsx_skip_table_differential(
  reader : @xml.NamespaceReader,
  empty : Bool,
) -> Unit raise {
  if empty {
    return
  }
  let mut depth = 1
  while depth > 0 {
    match reader.read_event().kind {
      Start(_) => depth += 1
      End(_) => depth -= 1
      Eof => raise InvalidXlsxInput("xlsx: unexpected EOF")
      _ => ()
    }
  }
}

///|
fn XlsxWorkbook::xlsx_conditional_style(
  self : XlsxWorkbook,
  wanted : Int32,
  for_table~ : Bool = false,
  source~ : String? = None,
) -> XlsxConditionalStyle raise {
  let text = match source {
    Some(value) => value
    None => {
      let part = match self.ooxml_package.relationship_of_type(self.part, "/styles") {
        Some(rel) => rel.target
        None =>
          raise InvalidXlsxInput(
            "xlsx: plain conversion does not support conditional formatting",
          )
      }
      let bytes = self.ooxml_package.read(part) catch {
        _ =>
          raise InvalidXlsxInput(
            "xlsx: plain conversion does not support conditional formatting",
          )
      }
      @utf8.decode_lossy(bytes[:], ignore_bom=true)
    }
  }
  if text.contains("<!ENTITY") {
    raise InvalidXlsxInput("xlsx: the part declares entities")
  }
  let reader = @xml.NamespaceReader::from_string(text)
  let result : XlsxConditionalStyle = {
    bold: None,
    italic: None,
    strike: None,
    underline: None,
    color: None,
    fill: None,
    border: None,
  }
  let mut depth = 0
  let mut dxfs_depth = -1
  let mut dxf_depth = -1
  let mut font_depth = -1
  let mut index = 0
  let mut found_font = false
  let mut found_fill = false
  let mut found_border = false
  while true {
    let event = reader.read_event()
    match event.kind {
      Start(element) | Empty(element) => {
        let name = element.name.local_name
        if depth == 1 && name == "dxfs" && event.kind is Start(_) {
          dxfs_depth = depth + 1
        } else if depth == dxfs_depth && name == "dxf" {
          if index == wanted {
            if event.kind is Empty(_) {
              if for_table {
                return result
              } else {
                xlsx_reject_conditional()
              }
            }
            dxf_depth = depth + 1
          }
          index += 1
        } else if depth == dxf_depth {
          if name == "font" {
            if found_font {
              if !for_table {
                xlsx_reject_conditional()
              }
              xlsx_skip_table_differential(reader, event.kind is Empty(_))
              continue
            }
            found_font = true
            if event.kind is Start(_) {
              font_depth = depth + 1
            }
          } else if name == "fill" {
            if found_fill {
              if !for_table {
                xlsx_reject_conditional()
              }
              xlsx_skip_table_differential(reader, event.kind is Empty(_))
              continue
            }
            found_fill = true
            let fill = xlsx_read_fill(reader, event.kind is Empty(_))
            if fill.gradient is Some(_) {
              xlsx_reject_conditional()
            }
            if fill.pattern == "" &&
              (fill.foreground.kind != 0 || fill.background.kind != 0) {
              fill.pattern = "solid"
            }
            if fill.pattern == "solid" && fill.background.kind != 0 {
              fill.foreground = fill.background
            }
            if fill.pattern != "" && fill.pattern != "solid" {
              xlsx_reject_conditional()
            }
            result.fill = if fill.pattern == "" { None } else { Some(fill) }
            continue
          } else if name == "border" {
            if found_border {
              if !for_table {
                xlsx_reject_conditional()
              }
              xlsx_skip_table_differential(reader, event.kind is Empty(_))
              continue
            }
            found_border = true
            result.border = Some(
              xlsx_read_border(reader, element, event.kind is Empty(_)),
            )
            continue
          } else if !for_table {
            xlsx_reject_conditional()
          }
        } else if depth == font_depth {
          if event.kind is Start(_) && !for_table {
            xlsx_reject_conditional()
          }
          match name {
            "b" => result.bold = Some(xlsx_bool_or(element, "val", true))
            "i" => result.italic = Some(xlsx_bool_or(element, "val", true))
            "strike" => result.strike = Some(xlsx_bool_or(element, "val", true))
            "u" => {
              let value = xlsx_attr(element, "val", "single")
              if value != "single" &&
                value != "double" &&
                value != "none" &&
                !for_table {
                xlsx_reject_conditional()
              }
              result.underline = Some(if value == "none" { "" } else { value })
            }
            "color" => {
              let color = xlsx_color(element)
              result.color = if color.kind != 0 { Some(color) } else { None }
            }
            _ => if !for_table { xlsx_reject_conditional() }
          }
        }
        if event.kind is Start(_) {
          depth += 1
        } else if depth == 0 {
          break
        }
      }
      End(_) => {
        depth -= 1
        if depth + 1 == font_depth {
          font_depth = -1
        }
        if depth + 1 == dxf_depth {
          if !found_font && !found_fill && !found_border && !for_table {
            xlsx_reject_conditional()
          }
          return result
        }
        if depth + 1 == dxfs_depth {
          dxfs_depth = -1
        }
        if depth == 0 {
          break
        }
      }
      Eof =>
        if depth == 0 {
          break
        } else {
          raise InvalidXlsxInput("xlsx: unexpected EOF")
        }
      _ => ()
    }
  }
  raise InvalidXlsxInput(
    "xlsx: plain conversion does not support conditional formatting",
  )
}

///|
// Invalid source style indices mean style zero even after synthetic formats are
// appended for conditional styles.
fn xlsx_normalize_conditional_styles(
  rows : Array[XlsxRow],
  format_count : Int32,
) -> Array[XlsxRow] {
  rows.map(row => {
    let cells = row.cells.map(cell => {
      if cell.style < 0 || cell.style >= format_count {
        { ..cell, style: 0, }
      } else {
        cell
      }
    })
    { ..row, cells, }
  })
}

///|
fn xlsx_apply_conditional_style(
  rows : Array[XlsxRow],
  styles : XlsxStyles,
  matched : Map[Int32, Map[Int32, Bool]],
  diff : XlsxConditionalStyle,
) -> Array[XlsxRow] {
  let new_formats : Map[Int32, Int32] = Map([])
  let conditional_fill = match diff.fill {
    Some(fill) => {
      let index = styles.fills.length()
      styles.fills.push(fill)
      Some(index)
    }
    None => None
  }
  let result : Array[XlsxRow] = []
  for row in rows {
    let columns = matched.get(row.index).unwrap_or(Map([]))
    let cells : Array[XlsxCell] = []
    for cell in row.cells {
      if !columns.contains(cell.column) {
        cells.push(cell)
        continue
      }
      let old_index = if cell.style < 0 ||
        cell.style >= styles.cell_formats.length() {
        0
      } else {
        cell.style
      }
      let new_index = match new_formats.get(old_index) {
        Some(index) => index
        None => {
          let format = styles.cell_formats[old_index]
          let font_index = if format.font < 0 ||
            format.font >= styles.fonts.length() {
            0
          } else {
            format.font
          }
          let old = styles.fonts[font_index]
          let font : XlsxFont = {
            name: old.name,
            size: old.size,
            bold: diff.bold.unwrap_or(old.bold),
            italic: diff.italic.unwrap_or(old.italic),
            underline: diff.underline.unwrap_or(old.underline),
            strike: diff.strike.unwrap_or(old.strike),
            color: diff.color.unwrap_or(old.color),
            vertical: old.vertical,
            scheme: old.scheme,
            family: old.family,
          }
          let new_font = styles.fonts.length()
          styles.fonts.push(font)
          let border = match diff.border {
            Some(diff_border) => {
              let base = if format.border >= 0 &&
                format.border < styles.borders.length() {
                styles.borders[format.border]
              } else {
                {
                  left: xlsx_empty_side(),
                  right: xlsx_empty_side(),
                  top: xlsx_empty_side(),
                  bottom: xlsx_empty_side(),
                  diagonal: xlsx_empty_side(),
                  diagonal_up: false,
                  diagonal_down: false,
                  vertical: xlsx_empty_side(),
                  horizontal: xlsx_empty_side(),
                }
              }
              let index = styles.borders.length()
              styles.borders.push({
                ..base,
                left: if diff_border.left.style != "" {
                  diff_border.left
                } else {
                  base.left
                },
                right: if diff_border.right.style != "" {
                  diff_border.right
                } else {
                  base.right
                },
                top: if diff_border.top.style != "" {
                  diff_border.top
                } else {
                  base.top
                },
                bottom: if diff_border.bottom.style != "" {
                  diff_border.bottom
                } else {
                  base.bottom
                },
              })
              index
            }
            None => format.border
          }
          let index = styles.cell_formats.length()
          styles.cell_formats.push({
            ..format,
            font: new_font,
            fill: conditional_fill.unwrap_or(format.fill),
            border,
          })
          new_formats[old_index] = index
          index
        }
      }
      cells.push({ ..cell, style: new_index, })
    }
    result.push({ ..row, cells, })
  }
  result
}


///|
// First-rule-wins merge of differential properties, as upstream applies the
// highest-priority rule that sets a property and lets lower-priority rules
// fill in the properties it leaves unset.
fn xlsx_merge_conditional_style(
  first : XlsxConditionalStyle,
  second : XlsxConditionalStyle,
) -> XlsxConditionalStyle {
  {
    bold: match first.bold {
      Some(value) => Some(value)
      None => second.bold
    },
    italic: match first.italic {
      Some(value) => Some(value)
      None => second.italic
    },
    strike: match first.strike {
      Some(value) => Some(value)
      None => second.strike
    },
    underline: match first.underline {
      Some(value) => Some(value)
      None => second.underline
    },
    color: match first.color {
      Some(value) => Some(value)
      None => second.color
    },
    fill: match first.fill {
      Some(value) => Some(value)
      None => second.fill
    },
    border: match first.border {
      Some(value) => Some(value)
      None => second.border
    },
  }
}

///|
// Blank cells show no text, so only their fill and border can change.
fn xlsx_conditional_blank_style(
  style : XlsxConditionalStyle,
) -> XlsxConditionalStyle {
  {
    bold: None,
    italic: None,
    strike: None,
    underline: None,
    color: None,
    fill: style.fill,
    border: style.border,
  }
}

///|
fn xlsx_conditional_color_equal(a : XlsxColor, b : XlsxColor) -> Bool {
  a.kind == b.kind &&
  a.rgb == b.rgb &&
  a.index == b.index &&
  a.tint == b.tint
}

///|
fn xlsx_conditional_side_equal(
  a : XlsxBorderSide,
  b : XlsxBorderSide,
) -> Bool {
  a.style == b.style && xlsx_conditional_color_equal(a.color, b.color)
}

///|
fn xlsx_conditional_fill_equal(a : XlsxFill, b : XlsxFill) -> Bool {
  a.pattern == b.pattern &&
  xlsx_conditional_color_equal(a.foreground, b.foreground) &&
  xlsx_conditional_color_equal(a.background, b.background) &&
  (match (a.gradient, b.gradient) {
    (None, None) => true
    _ => false
  })
}

///|
fn xlsx_conditional_border_equal(a : XlsxBorder, b : XlsxBorder) -> Bool {
  xlsx_conditional_side_equal(a.left, b.left) &&
  xlsx_conditional_side_equal(a.right, b.right) &&
  xlsx_conditional_side_equal(a.top, b.top) &&
  xlsx_conditional_side_equal(a.bottom, b.bottom) &&
  xlsx_conditional_side_equal(a.diagonal, b.diagonal) &&
  a.diagonal_up == b.diagonal_up &&
  a.diagonal_down == b.diagonal_down &&
  xlsx_conditional_side_equal(a.vertical, b.vertical) &&
  xlsx_conditional_side_equal(a.horizontal, b.horizontal)
}

///|
// Structural equality of merged differential styles, used to group the cells
// of a sheet so one conditional format is appended per distinct style.
fn xlsx_conditional_style_equal(
  a : XlsxConditionalStyle,
  b : XlsxConditionalStyle,
) -> Bool {
  let bool_equal = fn(a : Bool?, b : Bool?) -> Bool {
    match (a, b) {
      (None, None) => true
      (Some(x), Some(y)) => x == y
      _ => false
    }
  }
  let string_equal = fn(a : String?, b : String?) -> Bool {
    match (a, b) {
      (None, None) => true
      (Some(x), Some(y)) => x == y
      _ => false
    }
  }
  bool_equal(a.bold, b.bold) &&
  bool_equal(a.italic, b.italic) &&
  bool_equal(a.strike, b.strike) &&
  string_equal(a.underline, b.underline) &&
  (match (a.color, b.color) {
    (None, None) => true
    (Some(x), Some(y)) => xlsx_conditional_color_equal(x, y)
    _ => false
  }) &&
  (match (a.fill, b.fill) {
    (None, None) => true
    (Some(x), Some(y)) => xlsx_conditional_fill_equal(x, y)
    _ => false
  }) &&
  (match (a.border, b.border) {
    (None, None) => true
    (Some(x), Some(y)) => xlsx_conditional_border_equal(x, y)
    _ => false
  })
}

///|
// Table styles ignore differential number formats and other nonvisual fields.
fn XlsxWorkbook::xlsx_table_differential_style(
  self : XlsxWorkbook,
  wanted : Int32,
) -> XlsxConditionalStyle raise {
  if wanted >= 1000000000 {
    match xlsx_builtin_table_dxf(wanted - 1000000000) {
      Some(xml) =>
        self.xlsx_conditional_style(0, for_table=true, source=Some(xml))
      None =>
        raise InvalidXlsxInput("xlsx: unknown built-in table differential")
    }
  } else {
    self.xlsx_conditional_style(wanted, for_table=true)
  }
}
