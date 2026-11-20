///|
const MARKDOWN_FONT_PART_LIMIT : Int32 = 2097152

///|
const MARKDOWN_FONT_ATTEMPT_LIMIT : Int32 = 16

///|
priv struct MarkdownEmbeddedBold {
  document : @core.Document
  cache : Map[String, Bool]
  mut stored_remaining : Int32
  mut part_remaining : Int32
  mut stream_remaining : Int32
}

///|
fn MarkdownEmbeddedBold::new(document : @core.Document) -> MarkdownEmbeddedBold {
  {
    document,
    cache: Map([]),
    stored_remaining: 4194304,
    part_remaining: 4194304,
    stream_remaining: 8388608,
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
) -> Bool {
  for index, run in runs {
    let core = markdown_trim_prose(run.text)
    guard !core.is_empty() && core.length() == run.text.trim(chars=" ").length() else {
      return false
    }
    if index > 0 && run.separator == 0 && !run.text.has_prefix(" ") {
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
