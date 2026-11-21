///|
priv struct RunningCandidate {
  layer : Int32
  node : Int32
  page : Int32
  place : String
  key : String
  number : Bool
}

///|
fn markdown_running_edge(ch : Char) -> Bool {
  ch == ' ' ||
  ch == '-' ||
  ch == '–' ||
  ch == '—' ||
  ch == '·' ||
  ch == '|' ||
  ch == '[' ||
  ch == ']' ||
  ch == '(' ||
  ch == ')'
}

///|
fn markdown_running_trim(text : String) -> String {
  let chars : Array[Char] = []
  for ch in text {
    chars.push(ch)
  }
  let mut start = 0
  let mut end = chars.length()
  while start < end && markdown_running_edge(chars[start]) {
    start += 1
  }
  while end > start && markdown_running_edge(chars[end - 1]) {
    end -= 1
  }
  let output = StringBuilder()
  for index in start..<end {
    output.write_char(chars[index])
  }
  output.to_string()
}

///|
// Go's regexp \s excludes Unicode spaces and vertical tab.
const MARKDOWN_PAGE_NUMBER_SPACE = " \t\n\r\u{000C}"

///|
fn markdown_running_digits(text : String) -> (Int32, String) {
  let mut n = 0
  while n < text.length() && text[n] >= 48 && text[n] <= 57 {
    n += 1
  }
  let rest = text[n:].trim_start(chars=MARKDOWN_PAGE_NUMBER_SPACE).to_owned()
  (n, rest)
}

///|
fn markdown_running_page_suffix(text : String) -> String {
  if text.has_prefix("ページ") {
    text["ページ".length():].to_owned()
  } else if text.has_prefix("頁") {
    text["頁".length():].to_owned()
  } else {
    text
  }
}

///|
fn markdown_is_page_number(input : String) -> Bool {
  let mut text = markdown_running_trim(
    markdown_trim_prose(input).to_owned(),
  ).to_lower()
  if text == "" {
    return false
  }
  let mut roman = true
  let mut count = 0
  for ch in text {
    if !"ivxlcdm".contains(ch.to_string()) {
      roman = false
    }
    count += 1
  }
  if roman && count <= 7 {
    return true
  }
  for prefix in ["page", "pg.", "pg", "p.", "第"] {
    if text.has_prefix(prefix) {
      text = text[prefix.length():].to_owned()
      break
    }
  }
  let (digits, remainder) = markdown_running_digits(
    text.trim_start(chars=MARKDOWN_PAGE_NUMBER_SPACE).to_owned(),
  )
  if digits == 0 || digits > 4 {
    return false
  }
  text = markdown_running_page_suffix(remainder)
  if text == "" {
    return true
  }
  // A suffix at the end cannot be followed by whitespace. Only the optional
  // total allows whitespace after the first number's suffix.
  text = text.trim_start(chars=MARKDOWN_PAGE_NUMBER_SPACE).to_owned()
  let mut found = false
  for prefix in ["of", "/", "／"] {
    if text.has_prefix(prefix) {
      text = text[prefix.length():]
        .trim_start(chars=MARKDOWN_PAGE_NUMBER_SPACE)
        .to_owned()
      found = true
      break
    }
  }
  if !found {
    return false
  }
  let (second, rest) = markdown_running_digits(text)
  second > 0 && second <= 4 && markdown_running_page_suffix(rest) == ""
}

///|
fn markdown_running_normalize(text : String) -> String {
  let output = StringBuilder()
  let mut in_digits = false
  for ch in text {
    if ch >= '0' && ch <= '9' {
      if !in_digits {
        output.write_char('#')
      }
      in_digits = true
    } else {
      in_digits = false
      output.write_char(ch)
    }
  }
  output.to_string()
}

///|
fn markdown_running_nodes(
  document : @core.Document,
  view : @core.View,
  options : MarkdownOptions,
  resolve : (String) -> @core.ObjectResources? raise,
) -> Map[String, Bool] {
  let candidates : Array[RunningCandidate] = []
  let counts : Map[String, Int32] = Map([])
  let mut layer_index = 0
  for page_index, page in view.pages {
    for layer in page.layers {
      if role_skipped(options, layer.role) {
        continue
      }
      let resources = @core.decode_object_resources(document.part(layer.object)) catch {
        _ => continue
      }
      let content = @render.extract_text(resources, resolve) catch {
        _ => continue
      }
      let current_layer = layer_index
      layer_index += 1
      let height = page.height
      if height <= 0.0 {
        continue
      }
      let text_index = MarkdownTextIndex::new(content)
      for node_index, node in content.nodes {
        if node.parent != -1 ||
          (node.kind != "paragraph" && node.kind != "heading") {
          continue
        }
        let runs = text_index.runs_for(node_index)
        if runs.is_empty() {
          continue
        }
        let mut top = runs[0].y - runs[0].size * 0.8
        let mut bottom = runs[0].y
        for run in runs {
          top = Double::min(top, run.y - run.size * 0.8)
          bottom = Double::max(bottom, run.y)
        }
        let band = if bottom <= height * 0.1 {
          -1
        } else if top >= height * 0.9 {
          1
        } else {
          0
        }
        if band == 0 {
          continue
        }
        let text = markdown_trim_prose(@render.join_text(runs)).to_owned()
        if text == "" || text.char_length() > 120 {
          continue
        }
        let place = band.to_string() +
          ":" +
          (runs[0].y / (height * 0.02)).round().to_int().to_string()
        let key = place + ":" + markdown_running_normalize(text)
        counts[key] = counts.get(key).unwrap_or(0) + 1
        candidates.push({
          layer: current_layer,
          node: node_index,
          page: page_index,
          place,
          key,
          number: markdown_is_page_number(text),
        })
      }
    }
  }
  let places : Map[String, Bool] = Map([])
  for item in candidates {
    if item.number || counts.get(item.key).unwrap_or(0) >= 2 {
      places[item.place] = true
    }
  }
  let drop : Map[String, Bool] = Map([])
  for item in candidates {
    if item.number ||
      counts.get(item.key).unwrap_or(0) >= 2 ||
      (item.page > 0 && places.contains(item.place)) {
      drop[item.layer.to_string() + ":" + item.node.to_string()] = true
    }
  }
  drop
}

///|
fn markdown_without_running(
  content : @render.TextContent,
  layer : Int32,
  drop : Map[String, Bool],
) -> @render.TextContent {
  if drop.is_empty() {
    return content
  }
  let runs : Array[@render.TextRun] = []
  for run in content.runs {
    let mut remove = false
    let mut index = run.node
    let mut steps = 0
    while index >= 0 &&
          index < content.nodes.length() &&
          steps < content.nodes.length() {
      if drop.contains(layer.to_string() + ":" + index.to_string()) {
        remove = true
        break
      }
      index = content.nodes[index].parent
      steps += 1
    }
    if !remove {
      runs.push(run)
    }
  }
  { ..content, runs, }
}
