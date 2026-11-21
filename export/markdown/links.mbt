///|
/// Match the first link whose rectangle contains the run's text anchor, as
/// upstream markdownbdf does. Internal destinations are optional.
fn markdown_run_link(
  content : @render.TextContent,
  run : @render.TextRun,
  options : MarkdownOptions,
) -> String {
  let x = run.x + run.size * 0.3
  let y = run.y - run.size * 0.35
  for link in content.links {
    if link.url == "" {
      continue
    }
    if link.url.has_prefix("#") && !options.internal_links {
      continue
    }
    if x >= link.x &&
      x <= link.x + link.width &&
      y >= link.y &&
      y <= link.y + link.height {
      return link.url
    }
  }
  ""
}

///|
fn markdown_font_style(run : @render.TextRun) -> (Bool, Bool, Bool) {
  guard run.font is Some(font) else { return (false, false, false) }
  let family = font.family.to_lower()
  // Match the pinned Go exporter, including names in a CSS family list.
  let mono = [
    "monospace", "courier", "mono", "consolas", "menlo", "source code", "fira code",
    "cascadia",
  ].any(name => family.contains(name))
  (font.weight >= 600, font.style != 0, mono)
}

///|
// Unicode White_Space, as used by Go strings.TrimSpace.
let markdown_prose_whitespace : String =
  "\u{0009}\u{000A}\u{000B}\u{000C}\u{000D}\u{0020}\u{0085}\u{00A0}\u{1680}" +
  "\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200A}" +
  "\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}"

///|
fn markdown_trim_prose(text : String) -> StringView {
  text.trim(chars=markdown_prose_whitespace)
}

///|
fn markdown_span_space(text : StringView, legacy : StringView) -> StringView {
  if !text.contains("\u{00A0}") && !text.contains("\u{202F}") {
    return legacy
  }
  let space = StringBuilder()
  for ch in text {
    if ch == ' ' || ch == '\u{00A0}' || ch == '\u{202F}' {
      space.write_char(ch)
    }
  }
  space.to_string()[:]
}

///|
fn markdown_code_text(text : String) -> String {
  text
  .replace_all(old="\r\n", new=" ")
  .replace_all(old="\r", new=" ")
  .replace_all(old="\n", new=" ")
}

///|
fn markdown_code_span(body : String) -> String {
  let mut longest = 0
  let mut run = 0
  for character in body {
    if character == '`' {
      run += 1
      longest = Int32::max(longest, run)
    } else {
      run = 0
    }
  }
  let delimiter = "`".repeat(longest + 1)
  // Keep edge backticks separate from the delimiter. CommonMark removes
  // one surrounding space from a nonblank code value.
  let padding = if body.has_prefix("`") || body.has_suffix("`") {
    " "
  } else {
    ""
  }
  delimiter + padding + body + padding + delimiter
}

///|
priv struct MarkdownInlineWriter {
  output : StringBuilder
  protect_links : Bool
  destinations_already_escaped : Bool
  preserve_nonbreaking_space : Bool
  mut pending_bang : Bool
}

///|
fn MarkdownInlineWriter::append(
  self : MarkdownInlineWriter,
  fragment : StringView,
  link~ : Bool = false,
) -> Unit {
  if fragment.is_empty() {
    return
  }
  // Defer only the final literal !. Empty fragments cannot determine
  // whether it is adjacent to an actual link or followed by visible text.
  if self.pending_bang {
    self.output.write_string(if link { "&#33;" } else { "!" })
    self.pending_bang = false
  }
  if self.protect_links && !link && fragment[fragment.length() - 1] == '!' {
    self.output.write_stringview(fragment[:fragment.length() - 1])
    self.pending_bang = true
  } else {
    self.output.write_stringview(fragment)
  }
}

///|
fn markdown_shift(
  run : @render.TextRun,
  reference : @render.TextRun,
) -> Int {
  let (a, b, c, d, _, _) = run.matrix
  guard !run.alt_text && !reference.alt_text &&
    run.text != "" && reference.text != "" &&
    run.size > 0.0 && reference.size > run.size * 1.15 &&
    run.align == 0 && reference.align == 0 &&
    run.node == reference.node && run.matrix == reference.matrix &&
    a > 0.0 && d > 0.0 && b == 0.0 && c == 0.0 else { return 0 }
  let dy = reference.y - run.y
  if dy > reference.size * 0.15 && dy < reference.size * 1.2 {
    1
  } else if dy < -reference.size * 0.05 && dy > -reference.size * 0.8 {
    -1
  } else {
    0
  }
}

///|
fn markdown_adjacent(left : @render.TextRun, right : @render.TextRun) -> Bool {
  let (scale, _, _, _, _, _) = left.matrix
  let gap = right.x - (left.x + scale * left.advance)
  left.node == right.node && left.matrix == right.matrix &&
  left.align == 0 && right.align == 0 &&
  left.advance > 0.0 && right.x >= left.x &&
  gap < left.size * 0.3 && gap.abs() < left.size
}

///|
fn markdown_shift_reference(
  runs : Array[@render.TextRun],
  index : Int,
) -> (Int, Double) {
  let run = runs[index]
  if index > 0 && markdown_adjacent(runs[index - 1], run) {
    let reference = runs[index - 1]
    let shift = markdown_shift(run, reference)
    if shift != 0 {
      return (shift, reference.y)
    }
  }
  // A leading note marker can precede its baseline reference. A smaller
  // prose word followed by a larger word is ambiguous in that direction.
  if run.text.length() <= 4 && index + 1 < runs.length() &&
    markdown_adjacent(run, runs[index + 1]) {
    let reference = runs[index + 1]
    let shift = markdown_shift(run, reference)
    if shift != 0 {
      return (shift, reference.y)
    }
  }
  (0, run.y)
}

///|
fn markdown_flush_span(
  output : MarkdownInlineWriter,
  raw : String,
  style : (String, Bool, Bool, Bool, Int),
  heading : Bool,
  emphasis : Bool,
  follows_code : Bool,
) -> Bool {
  if raw == "" {
    return follows_code
  }
  let (url, bold, italic, mono, shift) = style
  if !emphasis && url == "" {
    output.append(markdown_escape(raw)[:])
    return false
  }
  let (core, leading, trailing) = if emphasis {
    // The span core trims Unicode whitespace, while the original ASCII
    // spaces on either side stay outside the markup.
    (
      markdown_trim_prose(raw),
      raw.length() - raw.trim_start(chars=" ").length(),
      raw.length() - raw.trim_end(chars=" ").length(),
    )
  } else {
    (
      raw.trim(),
      raw.length() - raw.trim_start().length(),
      raw.length() - raw.trim_end().length(),
    )
  }
  if !emphasis && core == "" {
    output.append(raw[:])
    return false
  }
  let (prefix, suffix) = if emphasis && output.preserve_nonbreaking_space &&
    (raw.contains("\u{00A0}") || raw.contains("\u{202F}")) {
    // Move no-break spaces outside Markdown syntax. A whitespace-only
    // segment has one boundary and must emit its text only once.
    let start = raw.length() - raw.trim_start(chars=markdown_prose_whitespace).length()
    let end = raw.trim_end(chars=markdown_prose_whitespace).length()
    let prefix = markdown_span_space(raw[:start], raw[:leading])
    let suffix = if core.is_empty() {
      ""[:]
    } else {
      markdown_span_space(raw[end:], raw[raw.length() - trailing:])
    }
    (prefix, suffix)
  } else {
    (raw[:leading], raw[raw.length() - trailing:])
  }
  output.append(prefix)
  // An empty style boundary can leave a preceding code delimiter adjacent.
  let code = mono && (url != "" || !prefix.is_empty() || !follows_code)
  if core != "" {
    let styled = if code {
      markdown_code_span(markdown_code_text(core.to_owned()))
    } else if mono {
      markdown_escape(markdown_code_text(core.to_owned()))
    } else {
      let markers = (if bold && !heading { "**" } else { "" }) +
        (if italic { "*" } else { "" })
      markers + markdown_escape(core.to_owned()) + markers
    }
    let styled = match shift {
      1 => "<sup>" + styled + "</sup>"
      -1 => "<sub>" + styled + "</sub>"
      _ => styled
    }
    if url == "" {
      output.append(styled[:])
    } else {
      let destination = if output.protect_links && !output.destinations_already_escaped {
        markdown_link_destination(url, in_table=false)
      } else {
        url
      }
      let link = "[" + styled + "](" + destination + ")"
      output.append(link[:], link=true)
    }
  }
  output.append(suffix)
  if core == "" {
    follows_code && prefix.is_empty() && suffix.is_empty()
  } else {
    code && url == "" && suffix.is_empty()
  }
}

///|
fn markdown_destination_entity(text : String, start : Int) -> Bool {
  let limit = Int::min(start + 33, text.length())
  let mut end = start + 1
  if end < limit && text[end] == '#' {
    end += 1
  }
  while end < limit {
    let unit = text[end]
    if !((unit >= 'a' && unit <= 'z') ||
      (unit >= 'A' && unit <= 'Z') ||
      (unit >= '0' && unit <= '9')) {
      break
    }
    end += 1
  }
  if end > start + 1 && end < text.length() && text[end] == ';' {
    let reference = text[start:end + 1].to_owned()
    @htmlro.unescape_string(reference, attribute=true) != reference
  } else {
    false
  }
}

///|
fn markdown_link_destination(destination : String, in_table~ : Bool) -> String {
  let out = StringBuilder()
  let hex = "0123456789ABCDEF"
  let mut enclose = false
  let mut depth = 0
  let mut index = 0
  for character in destination {
    let code = character.to_int()
    if code <= 0x20 ||
      code == 0x7F ||
      (in_table && character == '|') ||
      character == '\\' ||
      character == '<' ||
      character == '>' {
      let high = code / 16
      let low = code % 16
      out.write_char('%')
      out.write_stringview(hex[high:high + 1])
      out.write_stringview(hex[low:low + 1])
    } else if character == '&' &&
      (in_table || markdown_destination_entity(destination, index)) {
      // CommonMark unescapes entities in destinations once.
      out.write_string("&amp;")
    } else {
      // Preserve balanced bare destinations. Angle brackets protect stray
      // parentheses and nesting beyond CommonMark implementations' limits.
      if character == '(' {
        depth += 1
        enclose = enclose || in_table || depth > 32
      } else if character == ')' {
        depth -= 1
        enclose = enclose || in_table || depth < 0
      }
      out.write_char(character)
    }
    index += if code > 0xFFFF { 2 } else { 1 }
  }
  let url = out.to_string()
  if enclose || depth != 0 {
    "<" + url + ">"
  } else {
    url
  }
}

///|
fn markdown_inline(
  content : @render.TextContent,
  runs : Array[@render.TextRun],
  options : MarkdownOptions,
  preserve_newlines~ : Bool = false,
  emphasis~ : Bool = true,
  heading~ : Bool = false,
  trim_output~ : Bool = true,
  escape_table_destination~ : Bool = false,
  protect_links~ : Bool = false,
  preserve_nonbreaking_space~ : Bool = false,
  embedded_bold~ : FixedArray[Bool]? = None,
) -> String {
  let output : MarkdownInlineWriter = {
    output: StringBuilder(),
    protect_links,
    destinations_already_escaped: escape_table_destination,
    preserve_nonbreaking_space,
    pending_bang: false,
  }
  let segment = StringBuilder()
  let mut current = ("", false, false, false, 0)
  let mut follows_code = false
  let mut segment_ends_space = false
  for index, run in runs {
    let (bold, italic, mono) = if emphasis {
      markdown_font_style(run)
    } else {
      (false, false, false)
    }
    let destination = markdown_run_link(content, run, options)
    let url = if escape_table_destination {
      markdown_link_destination(destination, in_table=true)
    } else {
      destination
    }
    let bold = bold || (embedded_bold is Some(flags) && flags[index])
    let (shift, _) = if emphasis { markdown_shift_reference(runs, index) } else { (0, run.y) }
    let style = (url, bold, italic, mono, shift)
    let (previous_url, _, _, previous_mono, previous_shift) = current
    let separator = if index == 0 || run.separator == 0 ||
      ((shift != 0 || previous_shift != 0) && markdown_adjacent(runs[index - 1], run)) {
      ""
    } else if preserve_newlines && run.separator == 2 {
      "\n"
    } else {
      " "
    }
    let merge_code = previous_mono &&
      mono &&
      previous_url == "" &&
      url == "" &&
      shift == previous_shift &&
      separator == "" &&
      !segment_ends_space &&
      !run.text.has_prefix(" ")
    if index > 0 && current != style && !merge_code {
      follows_code = markdown_flush_span(
        output,
        segment.to_string(),
        current,
        heading,
        emphasis,
        follows_code,
      )
      segment.reset()
      segment_ends_space = false
      output.append(separator[:])
      if separator != "" {
        follows_code = false
      }
    } else {
      segment.write_string(separator)
      if separator != "" {
        segment_ends_space = separator == " "
      }
    }
    current = style
    let text = if preserve_newlines || mono {
      run.text
    } else {
      run.text.replace(old="\n", new=" ")
    }
    segment.write_string(text)
    if text != "" {
      segment_ends_space = text.has_suffix(" ")
    }
  }
  ignore(
    markdown_flush_span(
      output,
      segment.to_string(),
      current,
      heading,
      emphasis,
      follows_code,
    ),
  )
  if output.pending_bang {
    output.output.write_char('!')
  }
  let text = output.output.to_string()
  if !trim_output {
    text
  } else {
    (if emphasis { markdown_trim_prose(text) } else { text.trim() }).to_owned()
  }
}
