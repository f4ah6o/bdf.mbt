///|
/// Fixed upstream fontdb.IsCJK ranges, used only for source soft breaks.
/// Do not classify all non-ASCII characters as East Asian.
fn md_soft_break_cjk(ch : Char) -> Bool {
  let c = ch.to_int()
  (c >= 0x1100 && c <= 0x11FF) ||
  (c >= 0x2E80 && c <= 0x2FDF) ||
  (c >= 0x2FF0 && c <= 0x303F) ||
  (c >= 0x3040 && c <= 0x33FF) ||
  (c >= 0x3400 && c <= 0x4DBF) ||
  (c >= 0x4E00 && c <= 0x9FFF) ||
  (c >= 0xA960 && c <= 0xA97F) ||
  (c >= 0xAC00 && c <= 0xD7FF) ||
  (c >= 0xF900 && c <= 0xFAFF) ||
  (c >= 0xFE30 && c <= 0xFE4F) ||
  (c >= 0xFF00 && c <= 0xFFEF) ||
  (c >= 0x20000 && c <= 0x3FFFF)
}

///|
/// Resolve after inline traversal so emphasis/link boundaries cannot hide the
/// neighbouring characters. Only marked source breaks are candidates: literal
/// spaces, hard breaks, and code-span text are not reinterpreted.
fn md_resolve_soft_breaks(runs : Array[MdRun]) -> Array[MdRun] {
  let out : Array[MdRun] = []
  for index, run in runs {
    let mut omit = false
    if run.soft_break && index > 0 && index + 1 < runs.length() {
      let previous = runs[index - 1]
      let next = runs[index + 1]
      if previous.image is None && next.image is None {
        let before = previous.text.to_array()
        let after = next.text.to_array()
        omit = !before.is_empty() && !after.is_empty() &&
          md_soft_break_cjk(before[before.length() - 1]) &&
          md_soft_break_cjk(after[0])
      }
    }
    if !omit {
      match run.image {
        Some(image) => md_push_image(out, image, run.style, run.link)
        None => md_push_run(out, run.text, run.style, run.link)
      }
    }
  }
  out
}

///|
/// The existing block reader trims paragraph lines. Preserve its one-space
/// boundary when the source explicitly ends a line with spaces/tabs, rather
/// than turning that explicit whitespace into an elidable source-only break.
/// Two spaces are preserved for the inline collector only when the paragraph
/// has no backticks; otherwise keep the old join to protect code spans.
fn md_join_paragraph_lines(lines : Array[String]) -> String {
  let out = StringBuilder()
  let mut has_backtick = false
  for line in lines {
    if line.contains("`") {
      has_backtick = true
      break
    }
  }
  // Only completed, unescaped tags get the space-joining exception.
  // An unmatched or escaped <tag remains ordinary Markdown text.
  let html_boundaries = lines.map(_ => false)
  let mut html_open = false
  let mut html_quote : Char? = None
  let pending : Array[Int] = []
  for index, line in lines {
    if index > 0 && html_open { pending.push(index) }
    let chars = line.to_array()
    let mut escaped = false
    for i, ch in chars {
      if html_open {
        match html_quote {
          Some(q) => if ch == q { html_quote = None }
          None => if ch == '"' || ch == '\'' {
            html_quote = Some(ch)
          } else if ch == '>' {
            html_open = false
            for boundary in pending { html_boundaries[boundary] = true }
            pending.clear()
          }
        }
      } else if escaped {
        escaped = false
      } else if ch == '\\' {
        escaped = true
      } else if ch == '<' && i + 1 < chars.length() {
        let next = chars[i + 1]
        if (next >= 'a' && next <= 'z') || (next >= 'A' && next <= 'Z') ||
          next == '/' || next == '!' || next == '?' {
          // A tag name cannot contain a backslash or arbitrary punctuation.
          // Do not let a later > turn literal <tag\ text into HTML.
          let mut end = i + 1
          if chars[end] == '/' { end += 1 }
          while end < chars.length() &&
            ((chars[end] >= 'a' && chars[end] <= 'z') ||
             (chars[end] >= 'A' && chars[end] <= 'Z') ||
             (chars[end] >= '0' && chars[end] <= '9') ||
             chars[end] == ':' || chars[end] == '-' || chars[end] == '_') {
            end += 1
          }
          html_open = next == '!' || next == '?' || end == chars.length() ||
            chars[end] == ' ' || chars[end] == '\t' || chars[end] == '\r' ||
            chars[end] == '>' ||
            (chars[end] == '/' && end + 1 < chars.length() && chars[end + 1] == '>')
        }
      }
    }
  }
  for index, line in lines {
    if index > 0 {
      let raw_previous = lines[index - 1]
      let previous = if raw_previous.has_suffix("\r") {
        raw_previous[:raw_previous.length() - 1].to_owned()
      } else {
        raw_previous
      }
      out.write_string(if html_boundaries[index] && !has_backtick && previous.has_suffix("  ") {
        " "
      } else if !has_backtick && previous.has_suffix("  ") {
        "  \n"
      } else if raw_previous.has_suffix(" ") || raw_previous.has_suffix("\t") {
        " "
      } else {
        "\n"
      })
    }
    out.write_string(line.trim().to_string())

  }
  out.to_string()
}
