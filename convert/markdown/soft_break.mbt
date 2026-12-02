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
        omit = !before.is_empty() &&
          !after.is_empty() &&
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
/// has no backticks, `<`, or preprocessed math/SVG; otherwise keep the old join.
fn md_join_paragraph_lines(
  lines : Array[String],
  source_protected~ : Bool = false,
  promotion~ : Bool? = None,
) -> String {
  let out = StringBuilder()
  // The source flag survives footnote replacement and recursive block slicing.
  let conservative_join = !promotion.unwrap_or_else(fn() {
    md_promotes_paragraph(lines, source_protected)
  })
  for index, line in lines {
    if index > 0 {
      let raw_previous = lines[index - 1]
      let previous = if raw_previous.has_suffix("\r") {
        raw_previous[:raw_previous.length() - 1].to_owned()
      } else {
        raw_previous
      }
      out.write_string(
        if !conservative_join &&
          previous.has_suffix("  ") &&
          !md_legacy_crlf_backslash(raw_previous) {
          if raw_previous.has_suffix("\r") {
            "  \r\n"
          } else {
            "  \n"
          }
        } else if raw_previous.has_suffix(" ") || raw_previous.has_suffix("\t") {
          " "
        } else {
          "\n"
        },
      )
    }
    out.write_string(line.trim().to_owned())
  }
  out.to_string()
}

///|
/// Capture before footnote replacement. Existing math/SVG placeholders denote
/// conservatively guards source, not new user-visible control characters.
fn md_source_line_protected(line : String) -> Bool {
  (if line.has_suffix("\r") {
    line[:line.length() - 1].to_owned().contains("\r")
  } else {
    line.contains("\r")
  }) ||
  line.contains("`") ||
  line.contains("<") ||
  line.contains("\uE000") ||
  line.contains("\uE002")
}

///|
/// Write unchanged source or an existing placeholder and carry output-line
/// provenance. SVG removal marks the current line explicitly before emitting
/// nothing; unlike control markers, this side channel cannot enter the output.
fn md_source_write(
  out : StringBuilder,
  text : String,
  guards : Array[Bool],
) -> Unit {
  out.write_string(text)
  for ch in text {
    if ch == '\n' {
      guards.push(false)
    } else if ch == '<' || ch == '`' || ch == '\uE000' || ch == '\uE002' {
      guards[guards.length() - 1] = true
    }
  }
}

///|
/// A scoped parser change is needed only when the join actually introduces a
/// new two-space hardbreak, not for ordinary soft-break-only paragraphs.
fn md_has_two_space_boundary(lines : Array[String]) -> Bool {
  for index in 1..<lines.length() {
    let line = lines[index - 1]
    let end = if line.has_suffix("\r") {
      line[:line.length() - 1].to_owned()
    } else {
      line
    }
    if end.has_suffix("  ") && !md_legacy_crlf_backslash(line) {
      return true
    }
  }
  false
}

///|
/// Conservative scope: inline destinations must be single-line and paragraphs
/// containing inline links/images must not also contain emphasis/strike markers.
/// This is a source guard, not an attempted Markdown syntax recognizer. Escaped
/// markers and URL underscores deliberately fall back too. Plain multiline link
/// labels remain supported when the destination is single-line.
fn md_ambiguous_inline_paragraph(lines : Array[String]) -> Bool {
  let text = lines.join("\n")
  if !text.contains("](") {
    return false
  }
  if text.contains("*") || text.contains("_") || text.contains("~") {
    return true
  }
  let mut depth = 0
  let mut i = 0
  while i < text.length() {
    if depth > 0 {
      if text[i] == '\n' || text[i] == '\r' {
        return true
      }
      if text[i] == '(' {
        depth += 1
      }
      if text[i] == ')' {
        depth -= 1
      }
    } else if i + 1 < text.length() && text[i] == ']' && text[i + 1] == '(' {
      depth = 1
      i += 1
    }
    i += 1
  }
  depth != 0
}

///|
/// One eligibility decision per paragraph, reused by both join and parser.
fn md_promotes_paragraph(lines : Array[String], is_protected : Bool) -> Bool {
  !is_protected &&
  md_has_two_space_boundary(lines) &&
  !lines.any(md_source_line_protected) &&
  !md_ambiguous_inline_paragraph(lines)
}

///|
/// Legacy CRLF joining removes trailing padding, exposing an odd backslash as
/// an existing hardbreak. Do not insert new spaces that make it visible text.
fn md_legacy_crlf_backslash(line : String) -> Bool {
  if !line.has_suffix("\r") {
    return false
  }
  let trimmed = line.trim().to_owned()
  let mut end = trimmed.length()
  let mut count = 0
  while end > 0 && trimmed[end - 1] == '\\' {
    count += 1
    end -= 1
  }
  count % 2 == 1
}
