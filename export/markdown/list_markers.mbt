///|
priv struct MarkdownDrawnListMarker {
  glyph : String
  ordinal : Int
  removable : Bool
}

///|
// DrawingML separates its marker from the item with LINE on the same
// baseline. A bare number or a marker joined to prose may be item text.
fn drawn_list_marker(
  content : @render.TextContent,
  runs : Array[@render.TextRun],
  options : MarkdownOptions,
  ordered : Bool,
) -> MarkdownDrawnListMarker? {
  guard runs.length() >= 2 else { return None }
  let mark = runs[0]
  let first = runs[1]
  let (a, b, c, d, _, _) = mark.matrix
  if first.separator != 1 ||
    mark.text.contains("\r") ||
    mark.text.contains("\n") ||
    markdown_trim_prose(first.text).is_empty() ||
    mark.align != 0 ||
    first.align != 0 ||
    a <= 0.0 ||
    d <= 0.0 ||
    b != 0.0 ||
    c != 0.0 ||
    mark.matrix != first.matrix ||
    mark.y != first.y ||
    mark.advance <= 0.0 ||
    first.x <= mark.x + a * mark.advance {
    return None
  }
  let marker = markdown_trim_prose(mark.text).to_owned()
  let number = if ordered {
    let length = marker.length()
    if length < 2 ||
      length > 10 ||
      !(marker.has_suffix(".") || marker.has_suffix(")")) {
      return None
    }
    let mut value = 0
    for i in 0..<(length - 1) {
      let digit = marker[i].to_int() - 48
      if digit < 0 || digit > 9 {
        return None
      }
      value = value * 10 + digit
    }
    value
  } else {
    // Keep check states and punctuation that can be part of the item text.
    let glyphs = "•◦▪▫●○■□◆◇‣⁃►➢"
    if marker.length() != 1 || !glyphs.contains(marker) {
      return None
    }
    0
  }
  // Links, styles and alternative text can carry meaning. Identify the
  // glyph either way, since it still distinguishes its item from its peers.
  let (bold, italic, mono) = markdown_font_style(mark)
  let removable = !bold && !italic && !mono && !mark.alt_text &&
    !first.alt_text &&
    markdown_run_link(content, mark, { ..options, internal_links: true, }) == ""
  Some({ glyph: marker, ordinal: number, removable })
}

///|
fn plain_list_paragraph(node : @render.TextNode) -> Bool {
  (node.kind == "paragraph" || node.kind == "heading") &&
  node.quote == 0 &&
  !node.code
}

///|
fn escaped_list_marker(
  text : String,
  tab~ : Bool = false,
) -> String? {
  if text == "+" || text == "-" ||
    (tab && (text.has_prefix("+\t") || text.has_prefix("-\t"))) {
    return Some("\\" + text)
  }
  let mut n = 0
  while n < text.length() && n < 9 && text[n].to_int() >= 48 && text[n].to_int() <= 57 {
    n += 1
  }
  if n > 0 && n < text.length() &&
    (text[n].to_int() == 46 || text[n].to_int() == 41) &&
    (n + 1 == text.length() || (tab && text[n + 1].to_int() == 9)) {
    return Some(text[:n].to_owned() + "\\" + text[n:].to_owned())
  }
  None
}

///|
fn literal_list_label(text : String) -> String {
  match escaped_list_marker(text, tab=true) {
    Some(literal) => literal
    None => markdown_escape_start(text)
  }
}

///|
fn simple_list_runs(runs : Array[@render.TextRun]) -> Bool {
  !runs.any(run => run.text.contains("\r") || run.text.contains("\n"))
}

///|
fn marked_list_has_sublist(index : MarkdownTextIndex, list : Int) -> Bool {
  index.children(list).any(item =>
    index.children(item).any(child => index.content.nodes[child].kind == "list"),
  )
}

///|
// Format a marked root list in place. Ordinary continuations and
// nested lists keep their item context. Cap depth because each level adds
// indentation to every descendant line.
fn render_marked_list(
  index : MarkdownTextIndex,
  list : Int,
  options : MarkdownOptions,
  depth~ : Int = 0,
) -> String? {
  let content = index.content
  let node = content.nodes[list]
  let ordered = node.list == Some("ordered")
  if node.quote != 0 || (!ordered && node.list != Some("bullet")) {
    return None
  }
  let children_of_list = index.children(list)
  if depth == 0 && !marked_list_has_sublist(index, list) &&
    !children_of_list.any(item => {
      match index.children(item).get(0) {
        Some(lead) if plain_list_paragraph(content.nodes[lead]) =>
          drawn_list_marker(content, index.runs_for(lead, include_empty=true), options, ordered) is Some({ removable: true, .. })
        _ => false
      }
    }) {
    return None
  }
  let mut number = 1
  let mut bullet_glyph : String? = None
  let items : Array[String] = []
  for item in children_of_list {
    guard content.nodes[item].kind == "item" else { return None }
    let children = index.children(item)
    if children.is_empty() {
      continue
    }
    let lead = children[0]
    guard plain_list_paragraph(content.nodes[lead]) else { return None }
    let runs = index.runs_for(lead, include_empty=true)
    guard simple_list_runs(runs) else { return None }
    let marker = drawn_list_marker(content, runs, options, ordered)
    if marker is Some({ glyph, ordinal, removable }) {
      if ordered {
        if removable {
          // GFM counts from the first marker. Keep the existing layout if
          // normalizing it would hide a drawn restart, gap, or larger marker.
          if glyph.length() > 5 || (!items.is_empty() && ordinal != number) {
            return None
          }
          number = ordinal
        }
      } else {
        // Compare every identified glyph, including glyphs kept as text.
        if bullet_glyph is Some(previous) && previous != glyph {
          return None
        }
        bullet_glyph = Some(glyph)
      }
    }
    // A conventional bullet can be represented by Markdown's list marker.
    // Any other drawn glyph can distinguish this item even in a one-item list.
    let replace_marker = match marker {
      Some({ glyph, removable: true, .. }) => ordered || glyph == "•" || (depth > 0 && glyph == "◦")
      _ => false
    }
    let head = markdown_inline(
      content,
      if replace_marker { runs[1:].to_array() } else { runs },
      options,
      heading=content.nodes[lead].kind == "heading",
      protect_links=true,
      escape_table_destination=true,
    )
    if head == "" {
      if children.length() > 1 {
        return None
      }
      continue
    }
    let prefix = if ordered { number.to_string() + ". " } else { "- " }
    number += 1
    let indent = " ".repeat(prefix.length())
    let out = StringBuilder()
    out.write_string(prefix)
    out.write_string(literal_list_label(head))
    let mut previous_nested : String? = None
    for child in children[1:] {
      let part = content.nodes[child]
      if plain_list_paragraph(part) {
        let runs = index.runs_for(child, include_empty=true)
        guard simple_list_runs(runs) else { return None }
        let fragment = markdown_inline(
          content,
          runs,
          options,
          heading=part.kind == "heading",
          protect_links=true,
          escape_table_destination=true,
        )
        let fragment = if part.kind == "heading" && fragment != "" {
          "**" + fragment + "**"
        } else {
          literal_list_label(fragment)
        }
        if fragment != "" {
          previous_nested = None
        }
        render_list_fragment(out, fragment, indent)
      } else if part.kind == "list" && depth < 16 {
        guard render_marked_list(index, child, options, depth=depth + 1) is Some(lines) else {
          return None
        }
        if lines != "" {
          // A blank line alone does not separate adjacent lists using the
          // same marker. Keep the source labels if their groups would merge.
          if previous_nested == part.list {
            return None
          }
          previous_nested = part.list
          // A list starting at a number other than 1 cannot interrupt
          // a paragraph in CommonMark.
          if part.list == Some("ordered") && !lines.has_prefix("1. ") {
            out.write_char('\n')
          }
          for line in lines.split("\n") {
            out.write_char('\n')
            if line != "" {
              out.write_string(indent)
              out.write_stringview(line)
            }
          }
        }
      } else {
        return None
      }
    }
    items.push(out.to_string())
  }
  Some(items.join("\n"))
}
