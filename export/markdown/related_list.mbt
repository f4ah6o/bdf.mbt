///|
fn render_list_fragment(
  out : StringBuilder,
  fragment : String,
  indent : String,
) -> Unit {
  if fragment == "" {
    return
  }
  out.write_string("\n\n")
  let mut first = true
  for line in fragment.split("\n") {
    if !first {
      out.write_char('\n')
    }
    first = false
    if line != "" {
      out.write_string(indent)
      out.write_stringview(line)
    }
  }
}

///|
fn render_related_list(
  content : @render.TextContent,
  root : Int32,
  children : Map[Int32, Array[Int32]],
  options : MarkdownOptions,
  render_figure : (Int32, Bool) -> Array[String],
) -> Array[String] {
  let ordered = content.nodes[root].list == Some("ordered")
  let items : Array[String] = []
  let mut number = 0
  for index in children.get(root).unwrap_or([]) {
    if content.nodes[index].kind != "item" {
      items.append(render_node(content, index, options, in_cell=true))
      continue
    }
    let item = children.get(index).unwrap_or([])
    let lead = item
      .get(0)
      .filter(child => {
        ["paragraph", "heading", "caption", "cell"].contains(
          content.nodes[child].kind,
        )
      })
    let runs = lead
      .map(child => runs_for(content, child, include_empty=true))
      .unwrap_or([])
    // Retain the ordinary list-head rendering while the figure content
    // becomes an indented continuation of its own item.
    let title = markdown_inline(
      content,
      runs,
      options,
      heading=lead
        .map(child => content.nodes[child].kind == "heading")
        .unwrap_or(false),
    )
    number += 1
    let marker = if ordered { number.to_string() + ". " } else { "- " }
    let indent = " ".repeat(marker.length())
    let out = StringBuilder()
    out.write_string(marker)
    out.write_string(title)
    for child in item {
      if lead == Some(child) {
        continue
      }
      let parts = if content.nodes[child].kind == "figure" {
        render_figure(child, true)
      } else {
        render_node(content, child, options, in_cell=true)
      }
      for part in parts {
        render_list_fragment(out, part, indent)
      }
    }
    items.push(out.to_string())
  }
  if items.is_empty() {
    []
  } else {
    [items.join("\n")]
  }
}
