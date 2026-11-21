///|
// Accept only the XML shape whose physical row footprint can be measured
// without building cell layout, glyphs, or drawing commands.
fn docx_preview_table_node(
  node : DocxXmlNode,
  name : String,
  attrs : Array[String],
  children : Array[String],
) -> Bool {
  let ns = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
  guard node.name() == name &&
    node.element.name.namespace_uri == Some(ns) &&
    node.text.to_string().trim().is_empty() &&
    node.element.attributes.length() == attrs.length() &&
    node.element.attributes.all(attr => {
      attr.name.namespace_uri == Some(ns) &&
      attrs.contains(attr.name.local_name)
    }) &&
    node.children.length() == children.length() else {
    return false
  }
  for i, child in node.children {
    if child.name() != children[i] {
      return false
    }
  }
  true
}

///|
fn docx_preview_table_positive(node : DocxXmlNode, attr : String) -> Int32? {
  let value = @string.parse_int(docx_attribute(node.element, attr, "")) catch {
    _ => return None
  }
  if value > 0 && value <= 28800 {
    Some(value)
  } else {
    None
  }
}

///|
fn docx_preview_fixed_table_xml(node : DocxXmlNode) -> Bool {
  guard docx_preview_table_node(node, "tbl", [], ["tblPr", "tblGrid", "tr"]) &&
    node.children is [props, grid, row] &&
    docx_preview_table_node(props, "tblPr", [], ["tblW", "tblLayout"]) &&
    props.children is [width, layout] &&
    docx_preview_table_node(width, "tblW", ["w", "type"], []) &&
    docx_attribute(width.element, "type", "") == "dxa" &&
    docx_preview_table_positive(width, "w") is Some(twips) &&
    docx_preview_table_node(layout, "tblLayout", ["type"], []) &&
    docx_attribute(layout.element, "type", "") == "fixed" &&
    docx_preview_table_node(grid, "tblGrid", [], ["gridCol"]) &&
    grid.children is [column] &&
    docx_preview_table_node(column, "gridCol", ["w"], []) &&
    docx_preview_table_positive(column, "w") == Some(twips) &&
    docx_preview_table_node(row, "tr", [], ["trPr", "tc"]) &&
    row.children is [row_props, cell] &&
    docx_preview_table_node(row_props, "trPr", [], ["cantSplit", "trHeight"]) &&
    row_props.children is [cant_split, height] &&
    docx_preview_table_node(cant_split, "cantSplit", [], []) &&
    docx_preview_table_node(height, "trHeight", ["val", "hRule"], []) &&
    docx_attribute(height.element, "hRule", "") == "exact" &&
    docx_preview_table_positive(height, "val") is Some(_) &&
    docx_preview_table_node(cell, "tc", [], ["tcPr", "p"]) &&
    cell.children is [cell_props, paragraph] &&
    docx_preview_table_node(cell_props, "tcPr", [], ["tcW"]) &&
    cell_props.children is [cell_width] &&
    docx_preview_table_node(cell_width, "tcW", ["w", "type"], []) &&
    docx_attribute(cell_width.element, "type", "") == "dxa" &&
    docx_preview_table_positive(cell_width, "w") == Some(twips) else {
    return false
  }
  guard docx_preview_node(paragraph, "body") &&
    paragraph.children is [run] &&
    run.children is [text] else {
    return false
  }
  // Keep the first slice to a single literal run. Control characters and
  // anything that could introduce script-dependent wrapping use batch layout.
  text.text
  .to_string()
  .iter()
  .all(ch => {
    ch == ' ' ||
    (ch >= 'a' && ch <= 'z') ||
    (ch >= 'A' && ch <= 'Z') ||
    (ch >= '0' && ch <= '9')
  })
}

///|
fn docx_preview_fixed_table_height(
  table : DocxTable,
  body_width : Double,
  pitch : Double,
) -> Double? {
  guard table.layout_type == "fixed" &&
    table.width_type == "dxa" &&
    table.width > 0.0 &&
    body_width >= 36.0 &&
    table.width < body_width &&
    table.cell_spacing == 0.0 &&
    table.ind == 0.0 &&
    table.grid is [column] &&
    column == table.width &&
    table.rows is [row] &&
    row.exact &&
    row.cant_split &&
    !row.header &&
    row.grid_before == 0 &&
    row.height > 1.0 &&
    row.cells is [cell] &&
    cell.span == 1 &&
    cell.col == 0 &&
    cell.row_span == 1 &&
    cell.blocks is [DocxParaBlock(paragraph)] else {
    return None
  }
  let (top, left, bottom, right) = docx_table_cell_margins(table, cell)
  // For one column with no spacing or indents the emitted table grid equals
  // its declared width; the normal cell layout subtracts these same margins.
  let inner = table.width - left - right
  guard inner > 1.0 &&
    docx_preview_single_line_height(paragraph, inner, pitch) is Some(line) &&
    top +
    docx_para_before(paragraph.props) +
    line +
    docx_para_after(paragraph.props) +
    bottom <
    row.height else {
    return None
  }
  // docx_flow_emit_table consumes the exact row and then advances one point.
  Some(row.height + 1.0)
}
