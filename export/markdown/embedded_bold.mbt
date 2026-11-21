///|
const MARKDOWN_FONT_PART_LIMIT : Int32 = 2097152

///|
const MARKDOWN_FONT_ATTEMPT_LIMIT : Int32 = 16

///|
priv struct MarkdownLateBoldParagraph {
  slot : Int
  original : String
  runs : Array[@render.TextRun]
}

///|
priv struct MarkdownEmbeddedBold {
  document : @core.Document
  cache : Map[String, Bool]
  mut stored_remaining : Int32
  mut part_remaining : Int32
  mut stream_remaining : Int32
  late : Array[MarkdownLateBoldParagraph]
  mut late_layer_base : Int?
  mut late_bytes : Int
  mut late_runs : Int
}

///|
fn MarkdownEmbeddedBold::new(document : @core.Document) -> MarkdownEmbeddedBold {
  {
    document,
    cache: Map([]),
    stored_remaining: 4194304,
    part_remaining: 4194304,
    stream_remaining: 8388608,
    late: [],
    late_layer_base: None,
    late_bytes: 0,
    late_runs: 0,
  }
}

///|
// Bind preflight to the first matching entry used by Document::part.
fn MarkdownEmbeddedBold::load(
  self : MarkdownEmbeddedBold,
  hash : String,
) -> Bytes? {
  let document = self.document
  for entry in document.manifest.parts {
    if entry.hash != hash {
      continue
    }
    guard entry.kind == "font" &&
      entry.length > 0 &&
      entry.size > 0 &&
      entry.length <=
      Int32::min(MARKDOWN_FONT_PART_LIMIT, self.stored_remaining) &&
      entry.size <= Int32::min(MARKDOWN_FONT_PART_LIMIT, self.part_remaining) &&
      (
        entry.encoding == "deflate-raw" ||
        (entry.encoding == "identity" && entry.length == entry.size)
      ) else {
      return None
    }
    // An externally assembled Document can bypass container validation.
    let header = document.header
    let start = header.manifest_offset.to_int64() +
      header.manifest_length.to_int64() +
      entry.offset.to_int64()
    guard header.manifest_offset >= 0 &&
      header.manifest_length >= 0 &&
      entry.offset >= 0 &&
      start + entry.length.to_int64() <= document.data.length().to_int64() else {
      return None
    }
    self.stored_remaining -= entry.length
    self.part_remaining -= entry.size
    let bytes = document.part(hash) catch { _ => return None }
    return if bytes.length() == entry.size { Some(bytes) } else { None }
  }
  None
}

///|
fn MarkdownEmbeddedBold::prefix(
  self : MarkdownEmbeddedBold,
  data : Bytes,
) -> Bytes? {
  if data.has_prefix(b"wOF2") {
    guard @woff2.plan_os2_prefix(
        data,
        max_member=MARKDOWN_FONT_PART_LIMIT,
        max_output=Int32::min(MARKDOWN_FONT_PART_LIMIT, self.stream_remaining),
      )
      is Some(plan) else {
      return None
    }
    self.stream_remaining -= plan.output_length()
    plan.read(max_window_bits=21)
  } else {
    @sfnt.os2_prefix(data)
  }
}

///|
fn MarkdownEmbeddedBold::is_bold(
  self : MarkdownEmbeddedBold,
  hash : String,
) -> Bool {
  if self.cache.get(hash) is Some(bold) {
    return bold
  }
  guard self.cache.length() < MARKDOWN_FONT_ATTEMPT_LIMIT else { return false }
  self.cache[hash] = false
  guard self.load(hash) is Some(data) && self.prefix(data) is Some(os2) else {
    return false
  }
  let weight = os2[4].to_int() * 256 + os2[5].to_int()
  guard weight >= 1 && weight <= 1000 else { return false }
  let bold = weight >= 600 || (os2[63].to_int() & 32) != 0
  self.cache[hash] = bold
  bold
}

///|
// Splitting a run with no visible core can repeat its boundary whitespace.
// At a touching style/link boundary bold delimiters may also become literal.
fn markdown_bold_boundaries(
  content : @render.TextContent,
  runs : Array[@render.TextRun],
  options : MarkdownOptions,
  period~ : Int = -1,
) -> Bool {
  for index, run in runs {
    let core = markdown_trim_prose(run.text)
    guard !core.is_empty() && core.length() == run.text.trim(chars=" ").length() else {
      return false
    }
    if index > 0 && index != period &&
      run.separator == 0 && !run.text.has_prefix(" ") {
      let previous = runs[index - 1]
      if !previous.text.has_suffix(" ") {
        guard run.alt_text == previous.alt_text &&
          run.font.bind(font => font.hash) ==
          previous.font.bind(font => font.hash) &&
          markdown_font_style(run) == markdown_font_style(previous) &&
          markdown_run_link(content, run, options) ==
          markdown_run_link(content, previous, options) else {
          return false
        }
      }
    }
  }
  true
}

///|
// A leading word span can close strong emphasis immediately before a
// separate full stop. Keep every other boundary on the existing rules.
fn MarkdownEmbeddedBold::cached_bold_before_period(
  self : MarkdownEmbeddedBold,
  content : @render.TextContent,
  runs : Array[@render.TextRun],
  options : MarkdownOptions,
) -> FixedArray[Bool]? {
  guard content.links.is_empty() && runs.length() >= 3 &&
    runs[0].font is Some({ hash: Some(hash), .. }) else {
    return None
  }
  let mut period = 0
  for index, run in runs {
    if run.text == "." {
      period = index
      break
    }
    guard !run.alt_text && !run.text.is_empty() &&
      run.text.iter().all(ch => ch.is_ascii_alphabetic()) &&
      (index == 0 || run.separator == 1) &&
      run.font is Some({ hash: Some(face), weight, style: 0, .. }) &&
      face == hash && weight < 600 &&
      markdown_font_style(run) == (false, false, false) else {
      return None
    }
  }
  guard period > 0 && runs[period].separator == 0 &&
    runs[period].font is Some({ hash: face, .. }) && face != Some(hash) &&
    markdown_font_style(runs[period]) == (false, false, false) &&
    runs.get(period + 1) is Some(next) && next.separator == 1 &&
    next.text.iter().next() is Some(first) && first.is_ascii_alphabetic() else {
    return None
  }
  // Avoid new delimiter interactions with literal markup, URLs and code.
  for index in period..<runs.length() {
    let run = runs[index]
    let (_, _, mono) = markdown_font_style(run)
    guard !mono && !run.alt_text && !run.text.to_lower().contains("www") &&
      !run.text.iter().any(ch =>
        ch.is_ascii_control() || "\\*_[]<>~`@/:!&".contains(ch.to_string()),
      ) else {
      return None
    }
  }
  guard markdown_bold_boundaries(content, runs, options, period~) &&
    self.cache.get(hash) == Some(true) else {
    return None
  }
  let flags = FixedArray::make(runs.length(), false)
  for index in 0..<period {
    flags[index] = true
  }
  Some(flags)
}

///|
// A word bounded by a space and a plain comma can be styled independently
// when unrelated runs elsewhere make paragraph-wide recovery ambiguous.
fn MarkdownEmbeddedBold::bold_before_comma(
  self : MarkdownEmbeddedBold,
  content : @render.TextContent,
  runs : Array[@render.TextRun],
  options : MarkdownOptions,
) -> FixedArray[Bool]? {
  let mut flags : FixedArray[Bool]? = None
  let all_links = { ..options, internal_links: true }
  for index in 1..<(runs.length() - 1) {
    let run = runs[index]
    let next = runs[index + 1]
    if run.separator == 1 && next.separator == 0 && next.text == "," &&
      runs[index - 1].y == run.y && next.y == run.y &&
      !run.alt_text && !next.alt_text &&
      !run.text.is_empty() && run.text.iter().all(ch => ch.is_ascii_alphabetic()) &&
      markdown_font_style(run) == (false, false, false) &&
      markdown_font_style(next) == (false, false, false) &&
      markdown_run_link(content, run, all_links) == "" &&
      markdown_run_link(content, next, all_links) == "" &&
      run.font.bind(font => font.hash) is Some(hash) &&
      runs[index - 1].font.bind(font => font.hash) != Some(hash) && self.is_bold(hash) {
      let recovered = flags.unwrap_or_else(() => FixedArray::make(runs.length(), false))
      recovered[index] = true
      flags = Some(recovered)
    }
  }
  flags
}

///|
// Inline spans own their links. Adding bold must neither split an existing
// anchor nor merge two anchors with the same destination.
fn MarkdownEmbeddedBold::paragraph_bold(
  self : MarkdownEmbeddedBold,
  content : @render.TextContent,
  runs : Array[@render.TextRun],
  options : MarkdownOptions,
) -> FixedArray[Bool]? {
  let flags = FixedArray::make(runs.length(), false)
  let mut changed = false
  let mut previous_url = ""
  let mut previous_style = (false, false, false)
  let mut previous_bold = false
  for index, run in runs {
    let (bold, italic, mono) = markdown_font_style(run)
    let recovered = !bold &&
      !mono &&
      !run.alt_text &&
      run.font is Some({ hash: Some(hash), .. }) &&
      self.is_bold(hash)
    let styled_bold = bold || recovered
    let style = (bold, italic, mono)
    let url = markdown_run_link(content, run, options)
    if url != "" && previous_url == url {
      let (_, previous_italic, previous_mono) = previous_style
      let was_joined = previous_style == style
      let would_join = (previous_bold, previous_italic, previous_mono) ==
        (styled_bold, italic, mono)
      guard was_joined == would_join else { return None }
    }
    flags[index] = recovered
    changed = changed || recovered
    previous_url = url
    previous_style = style
    previous_bold = styled_bold
  }
  if changed {
    Some(flags)
  } else {
    None
  }
}

///|
// Only ordinary ASCII words alternating with unstyled, independent spaces
// have unambiguous Markdown emphasis boundaries in this optional path.
fn spaced_bold_runs(
  source : Array[@render.TextRun],
  bytes_limit : Int,
  runs_limit : Int,
) -> (Array[@render.TextRun], Int)? {
  guard source.length() >= 3 && source.length() <= 32 &&
    source.length() % 2 == 1 &&
    (source.length() + 1) / 2 <= runs_limit else {
    return None
  }
  let runs : Array[@render.TextRun] = []
  let mut bytes = 0
  for index, run in source {
    let (bold, italic, mono) = markdown_font_style(run)
    guard !run.alt_text && !mono && (index == 0 || run.separator == 0) else {
      return None
    }
    if index % 2 == 1 {
      guard run.text == " " && !bold && !italic else { return None }
      continue
    }
    guard !run.text.is_empty() && run.text.length() <= bytes_limit - bytes &&
      run.text.iter().all(ch => ch.is_ascii_alphabetic() || ch.is_ascii_digit()) else {
      return None
    }
    let hash = run.font.bind(font => font.hash)
    if hash is Some(value) {
      guard value.length() == 32 && value.iter().all(ch => ch.is_ascii_hexdigit()) else {
        return None
      }
      bytes += value.length()
    }
    let text = if index + 1 < source.length() { run.text + " " } else { run.text }
    bytes += text.length()
    guard bytes <= bytes_limit else { return None }
    // Retain only bounded text and the font flags used by the inline writer.
    runs.push({
      text, x: 0.0, y: 0.0, advance: 0.0, size: 0.0, align: 0,
      matrix: (1.0, 0.0, 0.0, 1.0, 0.0, 0.0),
      font: Some({ hash, family: "sans-serif", weight: if bold { 700 } else { 400 },
        style: if italic { 1 } else { 0 } }),
      separator: 0, ordinal: 0, alt_text: false, lang: "", node: -1,
    })
  }
  Some((runs, bytes))
}

///|
fn MarkdownEmbeddedBold::queue_spaced_paragraph(
  self : MarkdownEmbeddedBold,
  offset : Int,
  original : String,
  index : MarkdownTextIndex,
  node : Int32,
  options : MarkdownOptions,
) -> Unit {
  guard self.late_layer_base is Some(base) && self.late.length() < 64 &&
    index.content.links.is_empty() && index.ranges() is Some(ranges) &&
    ranges.first_runs[node] >= 0 &&
    ranges.run_ends[node] - ranges.first_runs[node] <= 32 else {
    return
  }
  let retained = Int::min(1024, 65536 - self.late_bytes) - original.length()
  guard retained > 0 &&
    spaced_bold_runs(index.runs_for(node, include_empty=true), retained, 1024 - self.late_runs)
    is Some((runs, bytes)) else {
    return
  }
  let content : @render.TextContent = { runs: [], nodes: [], links: [] }
  guard markdown_inline(
    content, runs, options, protect_links=true, preserve_nonbreaking_space=true,
  ) == original else {
    return
  }
  self.late.push({ slot: base + offset, original, runs, })
  self.late_bytes += original.length() + bytes
  self.late_runs += runs.length()
}

///|
// Run after all legacy paragraphs in all selected views have spent their
// budget. A stale output slot is rejected before any font lookup.
fn MarkdownEmbeddedBold::finish_spaced_paragraphs(
  self : MarkdownEmbeddedBold,
  blocks : Array[String],
  options : MarkdownOptions,
) -> Unit {
  let content : @render.TextContent = { runs: [], nodes: [], links: [] }
  for candidate in self.late {
    guard blocks.get(candidate.slot) == Some(candidate.original) &&
      self.paragraph_bold(content, candidate.runs, options) is Some(flags) else {
      continue
    }
    blocks[candidate.slot] = markdown_inline(
      content, candidate.runs, options, protect_links=true,
      preserve_nonbreaking_space=true, embedded_bold=Some(flags),
    )
  }
}
