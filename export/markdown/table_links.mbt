///|
// Keep entity-looking source text literal. An exclamation mark immediately
// before an inserted link must remain a character rather than open an image.
fn markdown_cell_literal_entities(text : String) -> String {
  text.replace_all(old="&", new="&amp;").replace_all(old="!", new="&#33;")
}

///|
fn markdown_cell_newlines(text : String) -> String {
  text.replace_all(old="\r\n", new="\n").replace_all(old="\r", new="\n")
}

///|
fn markdown_complete_cell_runs(
  runs : Array[@render.TextRun],
) -> Array[@render.TextRun] {
  let mut previous_ends_cr = false
  let display : Array[@render.TextRun] = []
  for index, run in runs {
    let mut text = run.text
    let mut separator = run.separator
    if index > 0 && previous_ends_cr {
      // A CR can pair with a literal LF in the next run, or with the
      // newline inserted by the extractor between the runs.
      if separator == 0 && text.has_prefix("\n") {
        text = text[1:].to_owned()
      } else if separator == 2 {
        separator = 0
      }
    }
    previous_ends_cr = run.text.has_suffix("\r")
    display.push({
      ..run,
      text: markdown_cell_literal_entities(markdown_cell_newlines(text)),
      separator,
    })
  }
  display
}

///|
fn markdown_cell_link_fragment(
  content : @render.TextContent,
  runs : Array[@render.TextRun],
  options : MarkdownOptions,
  preserve_value~ : Bool,
  escape_table_destination~ : Bool = false,
) -> String? {
  guard runs.any(run => markdown_run_link(content, run, options) != "") else {
    return None
  }
  let display = if (preserve_value || escape_table_destination) &&
    runs.any(run => {
      run.text.contains("\r") ||
      run.text.contains("&") ||
      run.text.contains("!")
    }) {
    markdown_complete_cell_runs(runs)
  } else {
    runs
  }
  Some(
    markdown_inline(
      content,
      display,
      options,
      preserve_newlines=true,
      emphasis=false,
      trim_output=!preserve_value,
      escape_table_destination~,
    ),
  )
}

///|
fn markdown_drawn_cell_label(text : String, linked~ : Bool) -> String? {
  // Preserve line breaks. Other outer whitespace can be trimmed by GFM when
  // it ends up outside the link.
  let core = text.trim(chars="\r\n")
  if linked && core.trim().length() != core.length() {
    None
  } else {
    Some(text)
  }
}

///|
fn markdown_format_cell_value(
  value : String,
  linked : String?,
  preserve_value~ : Bool,
) -> String {
  let inline = match linked {
    Some(fragment) => fragment
    None =>
      markdown_escape(
        if preserve_value {
          markdown_cell_literal_entities(value)
        } else {
          value
        },
      )
  }
  if preserve_value {
    markdown_cell_newlines(inline).replace_all(old="\n", new="<br>")
  } else {
    inline.replace(old="\n", new="<br>")
  }
}

///|
/// Map linked cell text by position while preserving the table extractor's
/// ordering and duplicate-cell behavior. Runs are assigned to their direct
/// table cell by walking their node ancestry once.
fn markdown_table_links(
  content : @render.TextContent,
  table : Int32,
  options : MarkdownOptions,
  complete_values~ : Map[(Int32, Int32), String] = Map([]),
) -> Map[(Int32, Int32), String] {
  if content.links.is_empty() {
    return Map([])
  }
  let node_runs : Map[Int32, Array[@render.TextRun]] = Map([])
  let owners : Map[Int32, Int32] = Map([])
  for run in content.runs {
    if run.text == "" {
      continue
    }
    let mut node = run.node
    let mut steps = 0
    while node >= 0 &&
          node < content.nodes.length() &&
          steps < content.nodes.length() {
      match owners.get(node) {
        Some(owner) => {
          node = owner
          break
        }
        None => ()
      }
      let candidate = content.nodes[node]
      if candidate.kind == "cell" &&
        candidate.parent == table &&
        candidate.row is Some(_) &&
        candidate.col is Some(_) {
        break
      }
      node = candidate.parent
      steps += 1
    }
    if node < 0 ||
      node >= content.nodes.length() ||
      steps >= content.nodes.length() {
      owners[run.node] = -1
      continue
    }
    owners[run.node] = node
    match node_runs.get(node) {
      Some(runs) => runs.push(run)
      None => node_runs[node] = [run]
    }
  }
  let parts : Map[(Int32, Int32), Array[String]] = Map([])
  let drawn : Map[(Int32, Int32), Array[String?]] = Map([])
  let has_link : Map[(Int32, Int32), Bool] = Map([])
  for index, node in content.nodes {
    if node.kind != "cell" ||
      node.parent != table ||
      node.row is None ||
      node.col is None {
      continue
    }
    let pos = (node.row.unwrap(), node.col.unwrap())
    let runs = node_runs.get(index).unwrap_or([])
    let check_complete = complete_values.contains(pos)
    // Headings rendered inside an explicit table are cell text. Use the
    // same escaping as the unpositioned table path without changing other
    // positioned cells or worksheet grid cells.
    let heading_cell = table >= 0 && runs.all(run =>
      content.nodes.get(run.node) is Some({ kind: "heading", .. }),
    )
    let fragment = markdown_cell_link_fragment(
      content,
      runs,
      options,
      preserve_value=check_complete,
      escape_table_destination=heading_cell,
    )
    let linked = fragment is Some(_)
    let text = if check_complete || !linked {
      @render.join_text(runs)
    } else {
      ""
    }
    let value = match fragment {
      Some(inline) => {
        has_link[pos] = true
        inline
      }
      None =>
        markdown_escape(
          if check_complete {
            markdown_cell_literal_entities(text)
          } else {
            text
          },
        )
    }
    if check_complete && (text != "" || value != "") {
      let label = markdown_drawn_cell_label(text, linked~)
      match drawn.get(pos) {
        Some(labels) => labels.push(label)
        None => drawn[pos] = [label]
      }
    }
    if value == "" {
      continue
    }
    match parts.get(pos) {
      Some(values) => values.push(value)
      None => parts[pos] = [value]
    }
  }
  let out : Map[(Int32, Int32), String] = Map([])
  for pos, values in parts {
    if !has_link.contains(pos) {
      continue
    }
    if complete_values.get(pos) is Some(complete) {
      let labels = drawn.get(pos).unwrap_or([])
      if labels.any(label => label is None) ||
        labels.map(label => label.unwrap_or("")).join(" ") != complete {
        continue
      }
    }
    out[pos] = values.join(" ")
  }
  out
}
