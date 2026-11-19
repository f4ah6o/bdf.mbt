///|
/// Map linked cell text by position while preserving the table extractor's
/// ordering and duplicate-cell behavior. Runs are assigned to their direct
/// table cell by walking their node ancestry once.
fn markdown_table_links(
  content : @render.TextContent,
  table : Int32,
  options : MarkdownOptions,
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
    let mut linked = false
    for run in runs {
      if markdown_run_link(content, run, options) != "" {
        linked = true
        break
      }
    }
    let value = if linked {
      has_link[pos] = true
      markdown_inline(content, runs, options, preserve_newlines=true, emphasis=false)
    } else {
      markdown_escape(@render.join_text(runs))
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
    if has_link.contains(pos) {
      out[pos] = values.join(" ")
    }
  }
  out
}
