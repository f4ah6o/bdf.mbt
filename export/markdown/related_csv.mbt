///|
priv struct RelatedCsv {
  document : @core.Document
  tables : Map[String, @core.Table]
  links : Map[String, String]
  names : Map[String, Bool]
  part_sizes : Map[String, Int32]
  files : Array[MarkdownFile]
  warnings : Array[String]
  mut count : Int32
  mut remaining : Int32
}

///|
fn RelatedCsv::new(
  document : @core.Document,
  files : Array[MarkdownFile],
  warnings : Array[String],
) -> RelatedCsv {
  let by_id : Map[String, @core.Table] = Map([])
  for table in document.manifest.tables {
    by_id[table.id] = table
  }
  let part_sizes : Map[String, Int32] = Map([])
  for part in document.manifest.parts {
    part_sizes[part.hash] = Int32::max(part.size, part.length)
  }
  {
    document,
    tables: by_id,
    links: Map([]),
    names: Map([]),
    part_sizes,
    files,
    warnings,
    count: 0,
    remaining: 67108864,
  }
}

///|
fn RelatedCsv::filename(self : RelatedCsv, id : String) -> String {
  let first = id.split(".").next().unwrap_or("").to_string().to_lower()
  let device = first == "con" ||
    first == "prn" ||
    first == "aux" ||
    first == "nul" ||
    (
      first.length() == 4 &&
      (first.has_prefix("com") || first.has_prefix("lpt")) &&
      first[3] >= 49 &&
      first[3] <= 57
    )
  let safe = id.length() <= 96 &&
    !id.has_prefix(".") &&
    !id.has_suffix(".") &&
    !device &&
    id
    .iter()
    .all(ch => {
      (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '_' ||
      ch == '-' ||
      ch == '.'
    })
  let mut name = id + ".csv"
  if !safe || self.names.contains(name.to_lower()) {
    let stem = "table-" + @core.hash_of(@utf8.encode(id))
    name = stem + ".csv"
    let mut index = 2
    while self.names.contains(name.to_lower()) {
      name = stem + "-" + index.to_string() + ".csv"
      index += 1
    }
  }
  self.names[name.to_lower()] = true
  name
}

///|
fn RelatedCsv::write_file(self : RelatedCsv, table : @core.Table) -> String {
  let prefix = "table " + table.id + ": "
  if self.part_sizes.get(table.part).unwrap_or(0) > 67108864 {
    self.warnings.push(prefix + "Parquet input exceeds 64 MiB")
    return ""
  }
  if self.remaining <= 0 {
    self.warnings.push(prefix + "CSV output exceeds the byte limit")
    return ""
  }
  let data = self.document.part(table.part) catch {
    _ => {
      self.warnings.push(prefix + "its part is missing")
      return ""
    }
  }
  let (bytes, warnings) = @parquet.decode_csv(data, max_bytes=self.remaining) catch {
    @parquet.InvalidTable(message) | Failure(message) => {
      self.warnings.push(prefix + message)
      return ""
    }
    _ => {
      self.warnings.push(prefix + "parquet: could not decode table")
      return ""
    }
  }
  for warning in warnings {
    self.warnings.push(prefix + warning)
  }
  let name = self.filename(table.id)
  self.remaining -= bytes.length()
  self.files.push({ name, bytes, })
  self.count += 1
  let title = if table.title == "" { table.id } else { table.title }
  let title = title
    .replace_all(old="\r\n", new=" ")
    .replace_all(old="\r", new=" ")
    .replace_all(old="\n", new=" ")
  "[" +
  markdown_escape(title) +
  ": " +
  table.rows.to_string() +
  " rows × " +
  table.columns.length().to_string() +
  " columns](" +
  name +
  ")"
}

///|
fn RelatedCsv::link(self : RelatedCsv, id : String) -> String {
  if self.links.get(id) is Some(link) {
    return link
  }
  let link = match self.tables.get(id) {
    Some(table) => self.write_file(table)
    None => ""
  }
  self.links[id] = link
  link
}

///|
fn RelatedCsv::sheet_links(
  self : RelatedCsv,
  view : @core.View,
  blocks : Array[String],
) -> Unit {
  for table in self.document.manifest.tables {
    if table.view == view.id && table.page == 0L {
      let link = self.link(table.id)
      if link != "" {
        blocks.push(link)
      }
    }
  }
}

///|
fn append_figure_text(
  content : @render.TextContent,
  index : Int32,
  options : MarkdownOptions,
  blocks : Array[String],
) -> Unit {
  for child in node_children(content.nodes, index) {
    for block in render_node(content, child, options) {
      blocks.push(block)
    }
  }
}

///|
// Go prunes figures that have no runs, images, or alternative text before
// consulting MARK DATA. A drawing bound or a DATA mark alone is insufficient.
fn related_figure_occupancy(
  content : @render.TextContent,
  matched_images : Map[Int32, Bool],
) -> Array[Bool] {
  let occupied = Array::make(content.nodes.length(), false)
  for run in content.runs {
    if run.node >= 0 {
      occupied[run.node] = true
    }
  }
  for index = content.nodes.length() - 1; index >= 0; index = index - 1 {
    let node = content.nodes[index]
    if occupied[index] ||
      matched_images.contains(index) ||
      (node.kind == "figure" && node.alt.unwrap_or("") != "") {
      occupied[index] = true
      if node.parent >= 0 {
        occupied[node.parent] = true
      }
    }
  }
  occupied
}

///|
fn related_figure_blocks(
  related : RelatedCsv,
  content : @render.TextContent,
  occupied : Array[Bool],
  grouped : Map[Int32, Array[String]],
  options : MarkdownOptions,
  can_order : Bool,
) -> Unit {
  for index, node in content.nodes {
    if node.parent != -1 || node.kind != "figure" || !occupied[index] {
      continue
    }
    let id = node.data.unwrap_or("")
    let entries = grouped.get(index).unwrap_or([])
    let alt = node.alt.unwrap_or("").trim().to_string()
    let has_image = entries.any(entry => entry != "")
    if alt == "" {
      append_figure_text(content, index, options, entries)
    } else if !has_image {
      if !can_order && !related.tables.contains(id) {
        // A sibling's attachment must not discard legacy guessed figure prose.
        append_figure_text(content, index, options, entries)
      }
      if !entries.any(entry => entry != "") {
        entries.push("*" + markdown_escape(alt) + "*")
      }
    }
    let link = related.link(id)
    if link != "" {
      entries.push(link)
    }
    if !entries.is_empty() {
      grouped[index] = entries
    }
  }
}
