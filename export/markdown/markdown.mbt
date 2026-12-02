///|
/// A Markdown export request that cannot be fulfilled.
pub suberror MarkdownError {
  MarkdownError(String)
}

///|
/// Options for writing a BDF document as Markdown.
pub(all) struct MarkdownOptions {
  views : Array[String]
  skip_roles : Array[String]
  internal_links : Bool
  keep_running : Bool
  tables : String
  images : String
}

///|
pub fn MarkdownOptions::new() -> MarkdownOptions {
  {
    views: [],
    skip_roles: ["header", "footer", "master", "background"],
    internal_links: false,
    keep_running: false,
    tables: "inline",
    images: "zip",
  }
}

///|
/// A file written beside the Markdown, such as an image for the zip mode.
pub(all) struct MarkdownFile {
  name : String
  bytes : Bytes
}

///|
pub(all) struct MarkdownResult {
  markdown : String
  files : Array[MarkdownFile]
  warnings : Array[String]
  views : Int32
  images : Int32
  tables : Int32
}

///|
fn has(array : Array[String], value : String) -> Bool {
  for item in array {
    if item == value {
      return true
    }
  }
  false
}

///|
fn role_skipped(options : MarkdownOptions, role : String) -> Bool {
  has(options.skip_roles, role)
}

///|
fn object_resolver(
  document : @core.Document,
) -> (String) -> @core.ObjectResources? raise {
  fn(hash) {
    let bytes = document.part(hash) catch { _ => return None }
    Some(@core.decode_object_resources(bytes)) catch {
      _ => None
    }
  }
}

///|
fn read_part(document : @core.Document, hash : String) -> Bytes raise {
  document.part(hash)
}

///|
fn selected_views(
  document : @core.Document,
  options : MarkdownOptions,
) -> Array[@core.View] raise {
  let selected : Array[@core.View] = []
  if options.views.length() > 0 {
    for id in options.views {
      let mut found = false
      for view in document.manifest.views {
        if view.id == id {
          selected.push(view)
          found = true
          break
        }
      }
      if !found {
        raise MarkdownError("markdownbdf: no view " + Json::string(id).stringify())
      }
    }
    return selected
  }
  for view in document.manifest.views {
    if view.kind == "scroll" {
      selected.push(view)
    }
  }
  if !selected.is_empty() {
    return selected
  }
  if document.manifest.views.is_empty() {
    raise MarkdownError("markdownbdf: the document has no views")
  }
  document.manifest.views
}

///|
fn clean_text(text : String) -> String {
  text.replace(old="\n", new=" ").trim().to_owned()
}

///|
// Preserve literal document text instead of letting it create Markdown syntax.
fn markdown_escape(text : String) -> String {
  let out = StringBuilder()
  for ch in text {
    if "\\*_`[]<>|~".contains(ch.to_string()) {
      out.write_char('\\')
    }
    out.write_char(ch)
  }
  out.to_string()
}

///|
fn markdown_escape_start(
  text : String,
  caption~ : Bool = false,
  tab_markers~ : Bool = false,
) -> String {
  let escape_tab = caption || tab_markers
  if text.has_prefix("#") || text.has_prefix("+ ") ||
    text.has_prefix("- ") || text.has_prefix("---") ||
    (escape_tab && (text.has_prefix("+\t") || text.has_prefix("-\t"))) ||
    (caption && (text == "+" || text == "-")) {
    return "\\" + text
  }
  let mut n = 0
  while n < text.length() && n < 9 && text[n].to_int() >= 48 && text[n].to_int() <= 57 {
    n += 1
  }
  if n > 0 && n < text.length() &&
    (text[n].to_int() == 46 || text[n].to_int() == 41) {
    let marker_end = n + 1
    let has_list_space = marker_end < text.length() &&
      (text[marker_end].to_int() == 32 ||
        (escape_tab && text[marker_end].to_int() == 9))
    if has_list_space || (caption && marker_end == text.length()) {
      return text[:n].to_owned() + "\\" + text[n:].to_owned()
    }
  }
  text
}

///|
fn node_text(text_index : MarkdownTextIndex, index : Int32) -> String {
  clean_text(@render.join_text(text_index.runs_for(index)))
}

///|
fn write_table_header_separator(
  out : StringBuilder,
  width : Int32,
  empty_header~ : Bool = false,
) -> Unit {
  if empty_header {
    out.write_string("|" + " |".repeat(width) + "\n")
  }
  out.write_string("|" + "---|".repeat(width) + "\n")
}

///|
// Drop unused cell marks before the positioned cells are merged. Empty runs
// and authoritative empty values still count as cell content.
fn populated_table_cells(
  content : @render.TextContent,
  image_containers : Map[Int32, Bool],
) -> @render.TextContent {
  if !content.nodes.any(node => node.kind == "table") {
    return content
  }
  let occupied = Array::make(content.nodes.length(), false)
  for run in content.runs {
    if run.node >= 0 && run.node < occupied.length() {
      occupied[run.node] = true
    }
  }
  let nodes = content.nodes.copy()
  // Extraction always places a parent before its descendants.
  let mut index = nodes.length()
  while index > 0 {
    index -= 1
    let node = nodes[index]
    let value = node.kind == "cell" && node.data is Some(_)
    let figure = node.kind == "figure" && node.alt.unwrap_or("") != ""
    if occupied[index] || value || figure || image_containers.contains(index) {
      if node.parent >= 0 && node.parent < index {
        occupied[node.parent] = true
      }
    } else if node.kind == "cell" &&
      node.parent >= 0 &&
      nodes[node.parent].kind == "table" {
      nodes[index] = { ..node, row: None, col: None, }
    }
  }
  { ..content, nodes, }
}

///|
fn unpositioned_cell_fragment(
  content : @render.TextContent,
  runs : Array[@render.TextRun],
  options : MarkdownOptions,
  complete~ : String? = None,
) -> String {
  let drawn = @render.join_text(runs)
  let linked = markdown_cell_link_fragment(
    content,
    runs,
    options,
    preserve_value=true,
  )
  match complete {
    Some(value) => {
      let label = markdown_drawn_cell_label(drawn, linked=linked is Some(_))
      let safe_link = if label == Some(value) { linked } else { None }
      markdown_format_cell_value(value, safe_link, preserve_value=true)
    }
    None => markdown_format_cell_value(drawn, linked, preserve_value=true)
  }
}

///|
fn unpositioned_cell_value(
  text_index : MarkdownTextIndex,
  index : Int32,
  options : MarkdownOptions,
) -> String? {
  let content = text_index.content
  let runs = text_index.runs_for(index, include_empty=true)
  let visible = runs.filter(run => run.text != "")
  if content.nodes[index].data is Some(value) {
    return Some(
      unpositioned_cell_fragment(
        content,
        visible,
        options,
        complete=Some(value),
      ),
    )
  }

  // Replace each outermost complete child as a unit. A child can have no
  // drawing runs, including an explicit empty value.
  let replacements : Array[(Int32, Int32, String)] = []
  if text_index.ranges() is Some(ranges) {
    let end = ranges.subtree_ends[index]
    for child = index + 1; child < end; {
      let node = content.nodes[child]
      if node.kind == "cell" && node.data is Some(value) {
        let next = ranges.subtree_ends[child]
        let text = unpositioned_cell_fragment(
          content,
          text_index.runs_for(child),
          options,
          complete=Some(value),
        )
        replacements.push((child, next, text))
        continue next
      }
      continue child + 1
    }
  }
  if replacements.is_empty() {
    return if runs.is_empty() {
      None
    } else {
      Some(unpositioned_cell_fragment(content, visible, options))
    }
  }

  let parts : Array[String] = []
  let pending : Array[@render.TextRun] = []
  let mut next = 0
  let mut skip_until = -1
  // Extractor leaf indices advance in drawing order. The intervals also place
  // values without drawing before any later siblings.
  for run in visible {
    while replacements.get(next) is Some((start, end, value)) &&
          start <= run.node {
      if !pending.is_empty() {
        parts.push(unpositioned_cell_fragment(content, pending, options))
        pending.clear()
      }
      parts.push(value)
      skip_until = end
      next += 1
    }
    if run.node >= skip_until {
      pending.push(run)
    }
  }
  if !pending.is_empty() {
    parts.push(unpositioned_cell_fragment(content, pending, options))
  }
  for i in next..<replacements.length() {
    let (_, _, value) = replacements[i]
    parts.push(value)
  }
  Some(parts.join("<br>"))
}

///|
fn unpositioned_table_markdown(
  text_index : MarkdownTextIndex,
  index : Int32,
  options : MarkdownOptions,
) -> String {
  let content = text_index.content
  let out = StringBuilder()
  let mut has_rows = false
  for child in text_index.children(index) {
    let node = content.nodes[child]
    if node.kind != "cell" {
      continue
    }
    guard unpositioned_cell_value(text_index, child, options) is Some(value) else {
      continue
    }
    if !has_rows {
      write_table_header_separator(out, 1, empty_header=true)
      has_rows = true
    }
    out.write_string("| ")
    out.write_string(value)
    out.write_string(" |\n")
  }
  out.to_string().trim_end(chars="\n").to_owned()
}

///|
fn table_markdown(
  text_index : MarkdownTextIndex,
  index : Int32,
  options : MarkdownOptions,
) -> String {
  let content = text_index.content
  let entries = @render.table_cell_values(content, table=index)
  guard !entries.is_empty() else {
    return unpositioned_table_markdown(text_index, index, options)
  }
  let complete_values : Map[(Int32, Int32), String] = Map([])
  if !content.links.is_empty() {
    for entry in entries {
      if entry.complete {
        let cell = entry.cell
        complete_values[(cell.row, cell.col)] = cell.text
      }
    }
  }
  let linked = markdown_table_links(content, index, options, complete_values~)
  let grid : Array[MarkdownSheetCell] = entries.map(entry => {
    let cell = entry.cell
    let text = markdown_format_cell_value(
      cell.text,
      linked.get((cell.row, cell.col)),
      preserve_value=entry.complete,
    )
    { row: cell.row, col: cell.col, cols: cell.cols, scope: cell.scope, text, }
  })
  if markdown_sheet_grid(grid) is Some(markdown) {
    return markdown
  }

  // Preserve values and ranges when the column extent is too wide for GFM.
  // The usual grid limits also apply to explicit tables outside sheet views.
  let out = StringBuilder()
  out.write_string("| Cell | Value |\n|---|---|\n")
  for index, entry in entries {
    let cell = entry.cell
    out.write_string("| R")
    out.write_string((cell.row.to_int64() + 1L).to_string())
    out.write_string("C")
    out.write_string((cell.col.to_int64() + 1L).to_string())
    if cell.rows > 1 || cell.cols > 1 {
      out.write_string(":R")
      out.write_string((cell.row.to_int64() + cell.rows.to_int64()).to_string())
      out.write_string("C")
      out.write_string((cell.col.to_int64() + cell.cols.to_int64()).to_string())
    }
    out.write_string(" | ")
    out.write_string(grid[index].text)
    out.write_string(" |\n")
  }
  out.to_string().trim_end(chars="\n").to_owned()
}

///|
fn is_root_prose_paragraph(node : @render.TextNode) -> Bool {
  node.kind == "paragraph" && node.parent == -1 && node.quote == 0 && !node.code
}

///|
fn render_node(
  text_index : MarkdownTextIndex,
  index : Int32,
  options : MarkdownOptions,
  in_cell~ : Bool = false,
  figure_paragraph~ : Bool = false,
  table_rendered~ : Ref[Bool]? = None,
  embedded_bold~ : MarkdownEmbeddedBold? = None,
) -> Array[String] {
  let content = text_index.content
  let blocks : Array[String] = []
  let node = content.nodes[index]
  match node.kind {
    "heading" => {
      let text = markdown_inline(
        content,
        text_index.runs_for(index, include_empty=true),
        options,
        heading=true,
        protect_links=!in_cell,
      )
      if text != "" && in_cell {
        blocks.push("**" + text + "**")
      } else if text != "" {
        let level = match node.level {
          Some(value) if value >= 1 && value <= 6 => value
          _ => 1
        }
        let marks = StringBuilder()
        for _ in 0..<level {
          marks.write_string("#")
        }
        blocks.push(marks.to_string() + " " + text)
      }
    }
    "paragraph" => {
      let ordinary_prose = !in_cell &&
        (is_root_prose_paragraph(node) || figure_paragraph)
      let quoted_prose = !in_cell && node.parent == -1 &&
        node.quote > 0 && !node.code
      let runs = text_index.runs_for(index, include_empty=true)
      let embedded_bold = if ordinary_prose && embedded_bold is Some(fonts) {
        if markdown_bold_boundaries(content, runs, options) {
          fonts.paragraph_bold(content, runs, options)
        } else if is_root_prose_paragraph(node) {
          match fonts.cached_bold_before_period(content, runs, options) {
            Some(flags) => Some(flags)
            None => fonts.bold_before_comma(content, runs, options)
          }
        } else {
          None
        }
      } else {
        None
      }
      // A neighboring figure can paint at the same coordinates. Only links
      // owned by this extracted paragraph can annotate newly recovered text.
      let inline_content = if figure_paragraph && !runs.is_empty() {
        { ..content, links: content.links.filter(link => link.node == index) }
      } else {
        content
      }
      let text = markdown_inline(
        inline_content,
        runs,
        options,
        protect_links=ordinary_prose || quoted_prose,
        preserve_nonbreaking_space=ordinary_prose || quoted_prose,
        embedded_bold~,
      )
      if text != "" {
        blocks.push(markdown_escape_start(text, tab_markers=ordinary_prose))
      }
    }
    "code" => {
      let text = node_text(text_index, index)
      if text != "" {
        blocks.push("```\n" + text + "\n```")
      }
    }
    "list" => {
      let marker = match node.list {
        Some(value) if value == "ordered" => "1."
        _ => "-"
      }
      for child in text_index.children(index) {
        if content.nodes[child].kind == "item" {
          let runs = text_index.runs_for(child, include_empty=true)
          let inline_scope = node.quote == 0 || (node.quote == 1 && !node.code)
          let plain_item = !in_cell && node.parent == -1 && inline_scope &&
            text_index.children(child).all(part =>
              plain_list_paragraph(content.nodes[part]),
            )
          let text = markdown_inline(
            content,
            runs,
            options,
            protect_links=plain_item && simple_list_runs(runs),
          )
          if text != "" {
            blocks.push(marker + " " + text)
          }
        }
      }
    }
    "table" => {
      let captions : Array[String] = []
      for child in text_index.children(index) {
        if content.nodes[child].kind != "caption" {
          continue
        }
        let runs = text_index.runs_for(child, include_empty=true)
        let mut trailing_cr = false
        for index, run in runs {
          // A CR and LF in adjacent runs still represent one break, even
          // across a style or link boundary. A run separator breaks the pair.
          let text = if trailing_cr && run.separator == 0 && run.text.has_prefix("\n") {
            run.text[1:].to_owned()
          } else {
            run.text
          }
          if run.separator != 0 || run.text != "" {
            trailing_cr = run.text.has_suffix("\r")
          }
          // Captions are inline text. Normalize line breaks before rendering
          // spans so the original characters cannot start a Markdown block.
          let text = markdown_code_text(text)
          let (_, _, mono) = markdown_font_style(run)
          let text = if !mono && (text.contains("!") || text.contains("&")) {
            markdown_cell_literal_entities(text)
          } else {
            text
          }
          if text != run.text {
            runs[index] = { ..run, text, }
          }
        }
        let text = markdown_inline(
          content,
          runs,
          options,
          escape_table_destination=true,
        )
        if text != "" {
          captions.push(text)
        }
      }
      if !captions.is_empty() {
        blocks.push(markdown_escape_start(captions.join(" "), caption=true))
      }
      let table = table_markdown(text_index, index, options)
      if table != "" {
        blocks.push(table)
        if table_rendered is Some(written) {
          written.val = true
        }
      }
    }
    "figure" => ()
    "cell" | "item" | "caption" => {
      let text = markdown_inline(content, text_index.runs_for(index, include_empty=true), options)
      if text != "" {
        blocks.push(markdown_escape_start(text))
      }
    }
    _ => {
      let text = markdown_inline(content, text_index.runs_for(index, include_empty=true), options)
      if text != "" {
        blocks.push(markdown_escape_start(text))
      } else {
        for child in text_index.children(index) {
          for block in render_node(text_index, child, options, in_cell~, table_rendered~) {
            blocks.push(block)
          }
        }
      }
    }
  }
  blocks
}

///|
fn is_explicit_root_code(node : @render.TextNode) -> Bool {
  node.kind == "paragraph" && node.parent == -1 && node.code
}

///|
fn explicit_code_line(content : @render.TextContent, index : Int32) -> String? {
  let line = StringBuilder()
  let mut has_run = false
  for run in content.runs {
    if run.node == index {
      if has_run && run.separator != 0 {
        line.write_char(' ')
      }
      line.write_string(run.text)
      has_run = true
    }
  }
  if has_run {
    Some(line.to_string().trim_end(chars=" ").to_owned())
  } else {
    None
  }
}

///|
fn code_block(lines : Array[String]) -> String {
  let body = lines.join("\n")
  let mut longest = 0
  let mut backticks = 0
  for char in body {
    if char == '`' {
      backticks += 1
      longest = Int32::max(longest, backticks)
    } else {
      backticks = 0
    }
  }
  let fence = "`".repeat(Int32::max(3, longest + 1))
  fence + "\n" + body + "\n" + fence
}

///|
fn quote_marker(depth : Int32) -> String {
  "> ".repeat(depth - 1) + ">"
}

///|
fn collect_quoted_blocks(
  entries : Array[(Int32, String)],
  index : MarkdownTextIndex,
  options : MarkdownOptions,
  embedded_bold : MarkdownEmbeddedBold?,
  bold_paragraphs : Array[(Int, Int32)],
  standalone_at : (Int, StandaloneMarkdownImage)?,
) -> Array[String] {
  let blocks : Array[String] = []
  let quote = StringBuilder()
  let mut separator_depth = 0
  let mut paragraph = 0
  for position, (depth, text) in entries {
    if depth == 0 {
      if !quote.is_empty() {
        blocks.push(quote.to_string())
        quote.reset()
      }
      // This must precede late-font slot registration for the target and
      // all following blocks.
      if standalone_at is Some((entry, image)) && entry == position && text != "" {
        blocks.push(image.block)
        image.placed = true
      }
      if bold_paragraphs.get(paragraph) is Some((entry, node)) && entry == position {
        paragraph += 1
        if text != "" && embedded_bold is Some(fonts) {
          fonts.queue_spaced_paragraph(blocks.length(), text, index, node, options)
        }
      }
      if text != "" {
        blocks.push(text)
      }
      continue
    }
    if !quote.is_empty() {
      // Even an empty node can end an inner quotation.
      separator_depth = Int32::min(separator_depth, depth)
    }
    if text == "" {
      continue
    }
    if !quote.is_empty() {
      quote.write_string("\n" + quote_marker(separator_depth) + "\n")
    }
    let marker = quote_marker(depth)
    let mut first = true
    for line in text.split("\n") {
      if !first {
        quote.write_char('\n')
      }
      first = false
      quote.write_string(marker)
      if line != "" {
        quote.write_char(' ')
        quote.write_stringview(line)
      }
    }
    separator_depth = depth
  }
  if !quote.is_empty() {
    blocks.push(quote.to_string())
  }
  blocks
}

///|
priv struct MarkdownVisibleList {
  normalized : (Int, Int)?
}

///|
priv struct MarkdownListEdge {
  fallback : String?
  has_sublist : Bool
}

///|
priv struct MarkdownLayerListEdges {
  mut first : MarkdownListEdge?
  mut last : MarkdownListEdge?
}

///|
fn append_markdown_block_group(
  blocks : Array[String],
  group : Array[String],
  edges : MarkdownLayerListEdges,
  previous : (Int, MarkdownListEdge)?,
) -> (Int, MarkdownListEdge)? {
  guard !group.is_empty() else { return previous }
  if edges.first is Some(first) &&
    previous is Some((index, last)) {
    // An output boundary without a visible block does not separate lists.
    if last.has_sublist || first.has_sublist {
      blocks[index] = blocks[index] + "\n\n<!-- -->"
    } else {
      if last.fallback is Some(text) {
        blocks[index] = text
      }
      if first.fallback is Some(text) {
        group[0] = text
      }
    }
  }
  blocks.append(group)
  edges.last.map(last => (blocks.length() - 1, last))
}

///|
fn markdown_list_edge(
  list : MarkdownVisibleList,
  text_index : MarkdownTextIndex,
  options : MarkdownOptions,
) -> MarkdownListEdge {
  let has_sublist = list.normalized is Some((root, _)) &&
    marked_list_has_sublist(text_index, root)
  let fallback = if has_sublist {
    None
  } else {
    list.normalized.map(location => {
      let (root, _) = location
      render_node(text_index, root, options).join("\n\n")
    })
  }
  { fallback, has_sublist }
}

///|
// An ASCII letter at the start rules out another Markdown block marker.
// Leave ambiguous punctuation and indentation on the existing path.
fn starts_ordinary_list_text(text : StringView) -> Bool {
  guard !text.is_empty() else { return false }
  let initial = text[0].to_int()
  (initial >= 65 && initial <= 90) || (initial >= 97 && initial <= 122)
}

///|
fn separates_compact_list(
  index : MarkdownTextIndex,
  root : Int32,
  blocks : Array[String],
) -> Bool {
  let node = index.content.nodes[root]
  guard node.quote == 0 && !node.code && blocks.length() == 1 else {
    return false
  }
  let block = blocks[0]
  if node.kind == "paragraph" {
    starts_ordinary_list_text(block[:]) &&
      !block.contains("\n") && !block.contains("\r") &&
      simple_list_runs(index.runs_for(root))
  } else {
    node.kind == "table" && block.has_prefix("| ") &&
      block.contains("\n|---") && block.split("\n").all(line => line.has_prefix("|"))
  }
}

///|
// Only a literal LF in one unstyled, unlinked replacement run is eligible.
// Every line must remain prose even if the LF changes Markdown parsing.
fn root_alt_text_with_lf(
  text_index : MarkdownTextIndex,
  index : Int32,
  options : MarkdownOptions,
) -> String? {
  let runs = text_index.runs_for(index, include_empty=true)
  guard runs.length() == 1 else { return None }
  let run = runs[0]
  guard run.alt_text &&
    run.text.contains("\n") &&
    markdown_font_style(run) == (false, false, false) &&
    markdown_run_link(text_index.content, run, { ..options, internal_links: true }) == "" else {
    return None
  }
  for ch in run.text {
    let code = ch.to_int()
    if (code < 32 && ch != '\n' && ch != '\t') ||
      ch == '\u{0085}' || ch == '\u{2028}' || ch == '\u{2029}' {
      return None
    }
  }
  for line in run.text.split("\n") {
    if line.is_empty() || line.trim(chars=markdown_prose_whitespace) != line ||
      !(starts_ordinary_list_text(line) || line[0].to_int() >= 0x80 ||
        line.has_prefix("(")) {
      return None
    }
  }
  Some(markdown_inline(
    text_index.content,
    runs,
    options,
    preserve_newlines=true,
    protect_links=true,
    preserve_nonbreaking_space=true,
  ))
}

///|
fn compact_list_lines(
  index : MarkdownTextIndex,
  root : Int32,
  blocks : Array[String],
) -> Bool {
  let list = index.content.nodes[root]
  guard list.quote == 0 && !list.code &&
    (list.list is None || list.list == Some("bullet")) &&
    blocks.length() >= 2 else {
    return false
  }
  let items = index.children(root)
  items.length() == blocks.length() &&
    items.all(item => {
      let paragraphs = index.children(item)
      index.content.nodes[item].kind == "item" &&
        paragraphs.length() == 1 &&
        index.content.nodes[paragraphs[0]].kind == "paragraph" &&
        plain_list_paragraph(index.content.nodes[paragraphs[0]]) &&
        index.children(paragraphs[0]).is_empty() &&
        simple_list_runs(index.runs_for(paragraphs[0]))
    }) &&
    blocks.all(block =>
      block.has_prefix("- ") && starts_ordinary_list_text(block[2:]) &&
        !block.contains("\n") && !block.contains("\r"),
    )
}

///|
fn render_text_only_figure(
  text_index : MarkdownTextIndex,
  index : Int32,
  options : MarkdownOptions,
) -> Array[String] {
  let node = text_index.content.nodes[index]
  guard text_index.ranges() is Some(_) &&
    node.quote == 0 && !node.code && node.alt.unwrap_or("") == "" &&
    node.data is None else {
    return []
  }
  let paragraphs = text_index.children(index)
  guard !paragraphs.is_empty() && paragraphs.all(child => {
    let paragraph = text_index.content.nodes[child]
    paragraph.kind == "paragraph" && paragraph.quote == 0 && !paragraph.code &&
      text_index.children(child).is_empty()
  }) else {
    return []
  }
  // Reject directly owned runs and any ownership order that would require
  // moving runs to group them by their child paragraph.
  let mut previous = index
  for run in text_index.runs_for(index, include_empty=true) {
    if run.node == index || run.node < previous {
      return []
    }
    previous = run.node
  }
  let blocks = []
  for paragraph in paragraphs {
    for block in render_node(text_index, paragraph, options, figure_paragraph=true) {
      // The paragraph-start protection applies to a single Markdown line.
      // Leave a figure on the old path if a run can open another block.
      if block.contains("\r") || block.contains("\n") {
        return []
      }
      blocks.push(escaped_list_marker(block).unwrap_or(block))
    }
  }
  blocks
}

///|
fn append_image_free_figure_alternatives(
  source : @render.TextContent,
  origins : Array[@render.FigureOrigin],
  image_nodes : Array[Int32],
  image_containers : Map[Int32, Bool],
  blocks : Map[Int32, Array[String]],
  outside_figures~ : Int = 0,
) -> Unit {
  // Every proven outside event has no origin, so it necessarily appears
  // among the unmatched placements. Any other unmatched placement is unknown.
  let unmatched = image_nodes.fold(init=0, (count, node) =>
    if node < 0 { count + 1 } else { count },
  )
  guard unmatched == outside_figures &&
    source.nodes.any(node => node.kind == "figure" && node.alt is Some(_)) else {
    return
  }
  let occupied : Map[Int32, Bool] = Map([])
  for index in image_nodes {
    occupied[index] = true
  }
  for run in source.runs {
    occupied[run.node] = true
  }
  for node in source.nodes {
    if node.parent >= 0 {
      occupied[node.parent] = true
    }
  }
  let paths : Map[String, Bool] = Map([])
  let seen_nodes : Map[Int32, Bool] = Map([])
  for origin in origins {
    let path = figure_path_key(origin.path)
    guard !paths.contains(path) && !seen_nodes.contains(origin.node) else {
      return
    }
    paths[path] = true
    seen_nodes[origin.node] = true
  }
  for index, node in source.nodes {
    guard node.kind == "figure" && node.parent == -1 && node.quote == 0 &&
      !node.code && node.data is None && node.alt is Some(payload) &&
      seen_nodes.contains(index) && !occupied.contains(index) &&
      !image_containers.contains(index) && !blocks.contains(index) else {
      continue
    }
    if markdown_figure_alt_literal(payload) is Some(literal) {
      blocks[index] = [literal]
    }
  }
}

///|
fn markdown_figure_alt_literal(payload : String) -> String? {
  let text = payload.trim(chars=" ")
  // Match Go's outer ASCII spaces. Keep other whitespace at the boundary
  // on the old path rather than dropping it to make emphasis parse.
  guard !text.is_empty() && text.length() == markdown_trim_prose(payload).length() &&
    !payload.iter().any(ch => {
      let code = ch.to_int()
      code < 32 || (code >= 127 && code <= 159) || code == 0x2028 || code == 0x2029
    }) else {
    return None
  }
  let text = text.to_owned()
  let escaped = markdown_escape(text)
  let parts = text.split("&")
  ignore(parts.next())
  let has_reference = parts.any(part => {
    if part.find(";") is Some(end) && end > 0 {
      part[:end].iter().all(ch =>
        ch.is_ascii_alphabetic() || ch.is_ascii_digit() || ch == '#',
      )
    } else {
      false
    }
  })
  // GFM autolinks operate on source text. Escaping inside one can change
  // its destination or turn part of the label into a separate link.
  if escaped != text || has_reference {
    if text.contains("://") || text.to_lower().contains("www.") || text.contains("@") {
      return None
    }
  }
  // Character references still parse when raw HTML is disabled.
  let literal = if has_reference {
    escaped.replace_all(old="&", new="&amp;")
  } else {
    escaped
  }
  Some("*" + literal + "*")
}

///|
fn structured_blocks(
  text_index : MarkdownTextIndex,
  options : MarkdownOptions,
  overrides~ : Map[Int32, Array[String]] = Map([]),
  text_only_figures~ : Bool = false,
  list_edges~ : MarkdownLayerListEdges? = None,
  table_rendered~ : Ref[Bool]? = None,
  embedded_bold~ : MarkdownEmbeddedBold? = None,
  standalone~ : StandaloneMarkdownImage? = None,
) -> Array[String] {
  let content = text_index.content
  let entries : Array[(Int32, String)] = []
  let bold_paragraphs : Array[(Int32, Int32)] = []
  let bold_candidates : Map[Int32, Bool] = Map([])
  if embedded_bold is Some(_) {
    for run in content.runs {
      if !run.alt_text && run.font is Some({ hash: Some(_), weight, .. }) &&
        weight < 600 && content.nodes.get(run.node) is Some(node) &&
        is_root_prose_paragraph(node) {
        bold_candidates[run.node] = true
      }
    }
  }
  let code_lines : Array[String] = []
  let mut code_depth = 0
  let mut previous_list : MarkdownVisibleList? = None
  let mut first_list : MarkdownVisibleList? = None
  let mut has_visible = false
  let mut previous_separates = false
  let mut standalone_at = None
  let mut pending_list : (Int32, Array[String])? = None
  for index, node in content.nodes {
    if node.parent != -1 {
      continue
    }
    let pending = pending_list
    let before_separates = previous_separates
    pending_list = None
    previous_separates = false
    let code_line = if is_explicit_root_code(node) {
      explicit_code_line(content, index)
    } else {
      None
    }
    if !code_lines.is_empty() && (code_line is None || node.quote != code_depth) {
      entries.push((code_depth, code_block(code_lines)))
      code_lines.clear()
      previous_list = None
    }
    if code_line is Some(line) {
      has_visible = true
      previous_list = None
      code_depth = node.quote
      code_lines.push(line)
      continue
    }
    let list_override = overrides.get(index)
    let root_list = node.kind == "list" && node.quote == 0
    let marked = if root_list && list_override is None {
      render_marked_list(text_index, index, options)
    } else {
      None
    }
    let mut rendered = match (list_override, marked) {
      (Some(blocks), _) => blocks
      (_, Some(list)) => [list]
      _ if text_only_figures && node.kind == "figure" =>
        render_text_only_figure(text_index, index, options)
      _ => render_node(text_index, index, options, table_rendered~)
    }
    if list_override is None && is_root_prose_paragraph(node) &&
      rendered.length() == 1 && escaped_list_marker(rendered[0]) is Some(literal) {
      rendered[0] = literal
    }
    // Check both actual neighboring root blocks before changing the item
    // separators. Empty or overridden blocks cannot prove a list boundary.
    previous_separates = list_override is None &&
      separates_compact_list(text_index, index, rendered)
    if previous_separates && pending is Some((start, lines)) {
      while entries.length() > start {
        ignore(entries.pop())
      }
      entries.push((0, lines.join("\n")))
    }
    if before_separates && root_list && list_override is None && marked is None &&
      compact_list_lines(text_index, index, rendered) {
      pending_list = Some((entries.length(), rendered))
    }
    if rendered.any(block => block != "") {
      // Bullet glyphs are preserved by the list renderer. Only ordered lists
      // need fallback labels when adjacent Markdown blocks would renumber them.
      if root_list && node.list == Some("ordered") {
        let nested_boundary = (marked is Some(_) && marked_list_has_sublist(text_index, index)) ||
          (previous_list is Some({ normalized: Some((root, _)) }) &&
            marked_list_has_sublist(text_index, root))
        let normalized = if previous_list is Some(_) && nested_boundary {
          // A blank line merges adjacent ordered lists. Keep the visible
          // boundary without flattening either list's nested items.
          entries.push((0, "<!-- -->"))
          if marked is Some(_) { Some((index, entries.length())) } else { None }
        } else if previous_list is Some(previous) {
          // Empty structures between these blocks do not separate CommonMark
          // lists. Restore source labels on both sides before joining them.
          if previous.normalized is Some((root, entry)) {
            let legacy = render_node(text_index, root, options)
            entries[entry] = (0, legacy.join("\n\n"))
            if first_list is Some(first) && first.normalized == Some((root, entry)) {
              first_list = Some({ normalized: None, })
            }
          }
          if marked is Some(_) {
            rendered = render_node(text_index, index, options)
          }
          None
        } else if marked is Some(_) {
          Some((index, entries.length()))
        } else {
          None
        }
        previous_list = Some({ normalized, })
      } else {
        previous_list = None
      }
      if !has_visible {
        first_list = previous_list
        has_visible = true
      }
    }
    if rendered.is_empty() || node.kind == "figure" {
      entries.push((node.quote, ""))
    }
    for block in rendered {
      if block != "" {
        if standalone is Some(image) && image.node == index &&
          list_override is None && pending is None && rendered.length() == 1 &&
          separates_compact_list(text_index, index, rendered) &&
          entries.last() is Some((0, previous)) && previous != "" {
          standalone_at = Some((entries.length(), image))
        }
        if list_override is None && bold_candidates.contains(index) {
          bold_paragraphs.push((entries.length(), index))
        }
        // Only the committed page pass has an embedded-font context. Keep
        // the probe and sheet outputs, and the LIST decisions above, intact.
        let block = if embedded_bold is Some(_) && list_override is None &&
          is_root_prose_paragraph(node) {
          root_alt_text_with_lf(text_index, index, options).unwrap_or(block)
        } else {
          block
        }
        entries.push((node.quote, block))
      }
    }
  }
  if !code_lines.is_empty() {
    entries.push((code_depth, code_block(code_lines)))
  }
  if list_edges is Some(edges) {
    edges.first = first_list.map(list => markdown_list_edge(list, text_index, options))
    edges.last = match (first_list, previous_list) {
      (Some(first), Some(last)) if first.normalized is Some(_) &&
        first.normalized == last.normalized => edges.first
      (_, Some(last)) => Some(markdown_list_edge(last, text_index, options))
      _ => None
    }
  }
  // Text alone changes, after the old block and LIST decisions are settled.
  for (position, index) in bold_paragraphs {
    let text = render_node(text_index, index, options, embedded_bold~)
    if text.get(0) is Some(value) {
      entries[position] = (0, escaped_list_marker(value).unwrap_or(value))
    }
  }
  collect_quoted_blocks(
    entries, text_index, options, embedded_bold, bold_paragraphs, standalone_at,
  )
}

///|
fn dominant_size(runs : Array[@render.TextRun]) -> Double {
  let sizes : Array[Double] = []
  for run in runs {
    if run.text.trim() != "" {
      sizes.push(run.size)
    }
  }
  if sizes.length() == 0 {
    return 10.0
  }
  sizes.sort()
  sizes[sizes.length() / 2]
}

///|
fn heading_level_for(size : Double, dominant : Double) -> Int32? {
  if dominant <= 0.0 {
    return None
  }
  if size >= dominant * 1.8 {
    Some(1)
  } else if size >= dominant * 1.4 {
    Some(2)
  } else if size >= dominant * 1.18 {
    Some(3)
  } else {
    None
  }
}

///|
// Empty runs can change style within a line, but only visible runs determine
// line order, geometry, and paragraph breaks.
fn markdown_guess_runs(
  source : Array[@render.TextRun],
) -> (Array[@render.TextRun], Map[(Int32, Int32), Array[@render.TextRun]]) {
  let visible : Array[@render.TextRun] = []
  let empty_between : Map[(Int32, Int32), Array[@render.TextRun]] = Map([])
  let pending : Array[@render.TextRun] = []
  for run in source {
    if run.text == "" {
      if !visible.is_empty() {
        pending.push(run)
      }
      continue
    }
    if !pending.is_empty() {
      if !visible.is_empty() {
        let previous = visible[visible.length() - 1]
        if previous.node == run.node {
          let on_baseline = pending.filter(empty =>
            empty.node == run.node &&
            ((empty.y - previous.y).abs() <= 0.5 || (empty.y - run.y).abs() <= 0.5),
          )
          if !on_baseline.is_empty() {
            empty_between[(previous.ordinal, run.ordinal)] = on_baseline
          }
        }
      }
      pending.clear()
    }
    visible.push(run)
  }
  (visible, empty_between)
}

///|
fn guess_blocks(
  content : @render.TextContent,
  options : MarkdownOptions,
  prose_preserved~ : Ref[Bool]? = None,
) -> Array[String] {
  let (runs, empty_between) = markdown_guess_runs(content.runs)
  if runs.length() == 0 {
    return []
  }
  // Use the neighboring baseline for ordering, while retaining the original
  // coordinates for link matching and inline script detection.
  let baselines : Map[Int32, Double] = Map([])
  for index, run in runs {
    let (shift, y) = markdown_shift_reference(runs, index)
    if shift != 0 {
      baselines[run.ordinal] = y
    }
  }
  runs.sort_by((a, b) => {
    let ay = baselines.get(a.ordinal).unwrap_or(a.y)
    let by = baselines.get(b.ordinal).unwrap_or(b.y)
    if (ay - by).abs() > 0.5 {
      ay.compare(by)
    } else {
      a.x.compare(b.x)
    }
  })
  let dominant = dominant_size(runs)
  let blocks : Array[String] = []
  let paragraph = StringBuilder()
  let mut paragraph_open = false
  let mut tab_markers = false
  let mut last_y = 0.0
  let mut last_height = 0.0
  let mut line_start = 0
  let mut previous_ordinal = -1
  while line_start < runs.length() {
    let first = runs[line_start]
    let line_y = baselines.get(first.ordinal).unwrap_or(first.y)
    let mut line_size = runs[line_start].size
    let mut line_end = line_start
    while line_end < runs.length() {
      let run = runs[line_end]
      let y = baselines.get(run.ordinal).unwrap_or(run.y)
      if (y - line_y).abs() > Double::max(run.size, line_size) * 0.5 {
        break
      }
      line_size = Double::max(line_size, run.size)
      line_end += 1
    }
    let line_runs : Array[@render.TextRun] = []
    for index in line_start..<line_end {
      let run = runs[index]
      if index > line_start &&
        empty_between.get((runs[index - 1].ordinal, run.ordinal)) is Some(empty) {
        line_runs.append(empty)
      }
      line_runs.push(run)
    }
    let level = heading_level_for(line_size, dominant)
    let protect_links = line_runs.all(run =>
      run.node == -1 ||
      (content.nodes.get(run.node) is Some(node) && is_root_prose_paragraph(node)),
    )
    let text = markdown_inline(
      content,
      line_runs,
      options,
      heading=level is Some(_),
      protect_links~,
      preserve_nonbreaking_space=protect_links && level is None,
    )
    let paragraph_break = paragraph_open && line_y - last_y > last_height * 1.8
    if prose_preserved is Some(check) && check.val {
      // Check the actual guessed line and block boundary against the legacy
      // extraction order and separators, without comparing Markdown syntax.
      let separator = if level is Some(_) || !paragraph_open || paragraph_break { 2 } else { 1 }
      check.val = text != "" && level is None && protect_links &&
        (line_start == 0 || runs[line_start].separator == separator)
      for index in line_start..<line_end {
        let run = runs[index]
        if run.ordinal <= previous_ordinal ||
          (index > line_start && run.separator != 0 && run.separator != 1) {
          check.val = false
          break
        }
        previous_ordinal = run.ordinal
      }
    }
    if text != "" {
      match level {
        Some(level) => {
          if paragraph_open {
            blocks.push(markdown_escape_start(paragraph.to_string(), tab_markers~))
            paragraph.reset()
            paragraph_open = false
          }
          let marks = StringBuilder()
          for _ in 0..<level {
            marks.write_string("#")
          }
          blocks.push(marks.to_string() + " " + text)
        }
        None => {
          if paragraph_break {
            blocks.push(markdown_escape_start(paragraph.to_string(), tab_markers~))
            paragraph.reset()
            paragraph_open = false
          }
          if paragraph_open {
            paragraph.write_string(" ")
          } else {
            // The first rendered line determines the paragraph's block marker.
            tab_markers = protect_links
          }
          paragraph.write_string(text)
          paragraph_open = true
        }
      }
      last_y = line_y
      last_height = line_size
    }
    line_start = line_end
  }
  if paragraph_open {
    blocks.push(markdown_escape_start(paragraph.to_string(), tab_markers~))
  }
  blocks
}

///|
fn content_blocks(
  text_index : MarkdownTextIndex,
  options : MarkdownOptions,
  list_edges~ : MarkdownLayerListEdges? = None,
  table_rendered~ : Ref[Bool]? = None,
  prose_preserved~ : Ref[Bool]? = None,
  structured_selected~ : Ref[Bool]? = None,
  text_only_figures~ : Bool = false,
  embedded_bold~ : MarkdownEmbeddedBold? = None,
  standalone~ : StandaloneMarkdownImage? = None,
) -> Array[String] {
  let content = text_index.content
  let mut has_structure = false
  let mut paragraphs = 0
  for node in content.nodes {
    match node.kind {
      "heading" | "list" | "table" | "figure" | "code" => has_structure = true
      "paragraph" => {
        paragraphs += 1
        if is_explicit_root_code(node) || (node.parent == -1 && node.quote > 0) {
          has_structure = true
        }
      }
      _ => ()
    }
  }
  if has_structure || paragraphs > 1 {
    let blocks = structured_blocks(
      text_index, options, text_only_figures~, list_edges~, table_rendered~, embedded_bold~, standalone~,
    )
    if blocks.length() > 0 {
      if structured_selected is Some(selected) {
        selected.val = true
      }
      return blocks
    }
  }
  let blocks = guess_blocks(content, options, prose_preserved~)
  for index, block in blocks {
    if escaped_list_marker(block) is Some(literal) {
      blocks[index] = literal
    }
  }
  blocks
}

///|
fn yaml_scalar(text : String) -> String {
  let mut plain = text != "" && text.trim().to_owned() == text
  if text.has_prefix("-") || text.has_prefix("?") {
    plain = false
  }
  for ch in text {
    if ch.to_int() < 32 || ":#\"'[]{},&*!|>%@`\\".contains(ch.to_string()) {
      plain = false
    }
  }
  if [
    "true", "false", "y", "n", "yes", "no", "on", "off", "null", "~", ".inf",
    "+.inf", ".nan",
  ].contains(text.to_lower()) {
    plain = false
  }
  // Decimal parsing alone misses YAML timestamps and base-prefixed integers.
  let number_start = if text.has_prefix("+") { 1 } else { 0 }
  if text.length() > number_start &&
    text[number_start] >= '0' && text[number_start] <= '9' {
    plain = false
  }
  let numeric = try {
    ignore(@string.parse_double(text))
    true
  } catch {
    _ => false
  }
  if numeric {
    plain = false
  }
  if plain { text } else { Json::string(text).stringify() }
}

///|
fn front_matter(meta : Json) -> String {
  let dc = match (if meta is Object(obj) { obj.get("dc") } else { None }) {
    Some(value) => value
    None => return ""
  }
  let fields : Array[String] = []
  for key in ["title", "creator", "contributor", "publisher", "subject", "description", "date", "created", "modified", "language", "identifier", "rights"] {
    let values : Array[String] = match (if dc is Object(obj) { obj.get(key) } else { None }) {
      Some(Json::String(text)) => [text]
      Some(Json::Array(items)) => {
        let parts : Array[String] = []
        for item in items {
          match item {
            Json::String(text) => parts.push(text)
            _ => ()
          }
        }
        parts
      }
      _ => []
    }
    if values.length() == 1 {
      fields.push(key + ": " + yaml_scalar(values[0]))
    } else if values.length() > 1 {
      fields.push(key + ": [" + values.map(yaml_scalar).join(", ") + "]")
    }
  }
  if fields.length() == 0 {
    return ""
  }
  "---\n" + fields.join("\n") + "\n---"
}

///|
fn view_blocks(
  document : @core.Document,
  view : @core.View,
  options : MarkdownOptions,
  files : Array[MarkdownFile],
  warnings : Array[String],
  emitted : Map[String, String],
  related : RelatedTables?,
  embedded_bold : MarkdownEmbeddedBold,
  view_base : Int,
) -> (Array[String], Int32) raise {
  let blocks : Array[String] = []
  let mut image_count = 0
  let resolve = object_resolver(document)
  if view.kind == "sheet" {
    let emit_picture = if options.images == "none" {
      None
    } else {
      Some((image : ImagePlacement) => {
        let already = emitted.contains(image.hash)
        let block = image_markdown(
          document, image, image.alt, options.images, files, warnings, emitted,
        )
        if block != "" && !already {
          image_count += 1
        }
        block
      })
    }
    let sheet = markdown_sheet_blocks(
      document, view, options, resolve, related, emit_picture~,
    ) catch {
      SheetTileReadError(hash) => {
        if !view.tiles.is_empty() {
          raise MarkdownError(
            "markdownbdf: object " + hash + " missing or invalid",
          )
        }
        warnings.push("sheet tile object could not be read")
        None
      }
      MarkdownError(message) => {
        warnings.push(message)
        None
      }
      @render.InvalidOperands(message) if
        !view.tiles.is_empty() && message == "objects draw objects too deep" =>
        raise MarkdownError("bdf: " + message)
      _ => {
        warnings.push("sheet cells could not be extracted")
        None
      }
    }
    match sheet {
      Some(values) => return (values, image_count)
      None => ()
    }
    let runs = @render.view_text_index(
      view,
      hash => read_part(document, hash),
      resolve,
    )
    let text = @core.index_plain_text(runs).trim().to_owned()
    if text != "" {
      blocks.push(text)
    }
    return (blocks, 0)
  }
  // Discover running text first so the normal output pass can stay streaming.
  let drop = if !options.keep_running && view.kind != "scroll" {
    markdown_running_nodes(document, view, options, resolve)
  } else {
    Map([])
  }
  let mut layer_index = 0
  let track_list_edges = view.pages.length() > 1 ||
    view.pages.any(page => page.layers.length() > 1)
  let mut previous_layer_list : (Int, MarkdownListEdge)? = None
  for page in view.pages {
    for layer in page.layers {
      if role_skipped(options, layer.role) {
        continue
      }
      let resources = @core.decode_object_resources(document.part(layer.object)) catch {
        _ =>
          raise MarkdownError(
            "markdownbdf: object " + layer.object + " missing or invalid",
          )
      }
      let (extracted, origins, image_containers) = @render.extract_text_with_media_origins(
        resources, resolve,
      ) catch {
        @render.InvalidOperands(message) if message ==
          "objects draw objects too deep" ||
          message == "objects are drawn too many times" =>
          raise MarkdownError("bdf: " + message)
        _ => {
          warnings.push("text layer could not be extracted")
          continue
        }
      }
      let content = populated_table_cells(
        markdown_without_running(extracted, layer_index, drop),
        image_containers,
      )
      layer_index += 1
      let images : Array[ImagePlacement] = []
      let root_commands : Ref[Array[@render.Command]?] = Ref::Ref(None)
      let outside_figures = Ref::Ref(0)
      let image_warnings = collect_images(
        document,
        resources,
        (1.0, 0.0, 0.0, 1.0, 0.0, 0.0),
        0,
        images,
        nested_figures=related is Some(_),
        outside_figures=Some(outside_figures),
        on_root_commands=if options.images != "none" && related is None &&
          !track_list_edges && drop.is_empty() {
          Some(commands => {
            root_commands.val = Some(commands)
          })
        } else {
          None
        },
      )
      warnings.append(image_warnings)
      let figure_order = related.bind(csv => related_figure_order(content, origins, images, csv))
      let image_blocks : Array[String] = []
      for index, image in images {
        if figure_order is Some(order) {
          let node = order.image_nodes[index]
          if node >= 0 && !order.visible[node] {
            image_blocks.push("")
            continue
          }
        }
        let already = emitted.contains(image.hash)
        let markdown = image_markdown(
          document,
          image,
          image.alt,
          options.images,
          files,
          warnings,
          emitted,
        )
        image_blocks.push(markdown)
        if markdown != "" {
          if !already {
            image_count += 1
          }
        }
      }
      let list_edges : MarkdownLayerListEdges = { first: None, last: None, }
      embedded_bold.late_layer_base = Some(view_base + blocks.length())
      let layer_blocks = ordered_figure_blocks(
        content,
        origins,
        images,
        image_blocks,
        options,
        related~,
        figure_order~,
        outside_figures=outside_figures.val,
        standalone_node=if image_warnings.is_empty() && images.length() == 1 &&
          images[0].origin is None && image_blocks[0] != "" &&
          root_commands.val is Some(commands) {
          standalone_image_anchor(commands, extracted)
        } else {
          None
        },
        text_only_figures=image_warnings.is_empty() && image_containers.is_empty(),
        figure_alt_source=if image_warnings.is_empty() {
          Some((extracted, image_containers))
        } else {
          None
        },
        embedded_bold=Some(embedded_bold),
        list_edges=if track_list_edges { Some(list_edges) } else { None },
      )
      embedded_bold.late_layer_base = None
      previous_layer_list = append_markdown_block_group(
        blocks, layer_blocks, list_edges, previous_layer_list,
      )
    }
  }
  (blocks, image_count)
}

///|
/// Write an opened BDF document as Markdown.
pub fn write_document(
  document : @core.Document,
  options : MarkdownOptions,
) -> MarkdownResult raise {
  let views = selected_views(document, options)
  match options.tables {
    "" | "inline" | "files" | "none" => ()
    mode =>
      raise MarkdownError(
        "markdownbdf: Tables must be inline, files or none, not " +
        Json::string(mode).stringify(),
      )
  }
  let blocks : Array[String] = []
  let warnings : Array[String] = []
  let files : Array[MarkdownFile] = []
  let mut image_count = 0
  let related = if options.tables != "none" && !document.manifest.tables.is_empty() {
    Some(RelatedTables::new(document, files, warnings, options.tables == "files"))
  } else {
    None
  }
  let emitted : Map[String, String] = Map([])
  let embedded_bold = MarkdownEmbeddedBold::new(document)
  for view in views {
    if views.length() > 1 {
      let title = if view.title == "" { view.id } else { view.title }
      blocks.push("# " + markdown_escape(title))
    }
    let (view_blocks, count) = view_blocks(
      document, view, options, files, warnings, emitted, related, embedded_bold,
      blocks.length(),
    )
    image_count += count
    for block in view_blocks {
      blocks.push(block)
    }
    if view.kind == "sheet" && options.tables == "files" && related is Some(csv) {
      csv.sheet_links(view, blocks)
    }
  }
  embedded_bold.finish_spaced_paragraphs(blocks, options)
  let meta = match (if @core.manifest_json(document.data) is Object(obj) { obj.get("meta") } else { None }) {
    Some(value) => value
    None => Json::empty_object()
  }
  let front = front_matter(meta)
  let body = blocks.join("\n\n").trim().to_owned()
  let content = if front == "" {
    body
  } else if body == "" {
    front
  } else {
    front + "\n\n" + body
  }
  let markdown = content + "\n"
  {
    markdown,
    files,
    warnings,
    views: views.length(),
    images: image_count,
    tables: related.map(csv => csv.count).unwrap_or(0),
  }
}

///|
/// Write a single-file BDF document as Markdown.
pub fn write_bytes(
  data : Bytes,
  options : MarkdownOptions,
) -> MarkdownResult raise {
  write_document(@core.open_single(data), options)
}
