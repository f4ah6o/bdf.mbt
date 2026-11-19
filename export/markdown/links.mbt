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
    "monospace", "courier", "mono", "consolas", "menlo", "source code",
    "fira code", "cascadia",
  ].any(name => family.contains(name))
  (font.weight >= 600, font.style != 0, mono)
}

///|
// Unicode White_Space, as used by Go strings.TrimSpace.
fn markdown_trim_prose(text : String) -> StringView {
  text.trim(
    chars="\u{0009}\u{000A}\u{000B}\u{000C}\u{000D}\u{0020}\u{0085}\u{00A0}\u{1680}" +
      "\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200A}" +
      "\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}",
  )
}

///|
fn markdown_flush_span(
  output : StringBuilder,
  raw : String,
  style : (String, Bool, Bool, Bool),
  heading : Bool,
  emphasis : Bool,
) -> Unit {
  if raw == "" {
    return
  }
  let (url, bold, italic, mono) = style
  if !emphasis && url == "" {
    output.write_string(markdown_escape(raw))
    return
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
    output.write_string(raw)
    return
  }
  output.write_stringview(raw[:leading])
  if core != "" {
    let styled = if mono {
      // Go doubles literal backticks within the inline code span.
      "`" + core.to_owned().replace_all(old="`", new="``") + "`"
    } else {
      let markers = (if bold && !heading { "**" } else { "" }) +
        (if italic { "*" } else { "" })
      markers + markdown_escape(core.to_owned()) + markers
    }
    if url == "" {
      output.write_string(styled)
    } else {
      output.write_string("[" + styled + "](" + url + ")")
    }
  }
  output.write_stringview(raw[raw.length() - trailing:])
}

///|
fn markdown_inline(
  content : @render.TextContent,
  runs : Array[@render.TextRun],
  options : MarkdownOptions,
  preserve_newlines~ : Bool = false,
  emphasis~ : Bool = true,
  heading~ : Bool = false,
) -> String {
  let output = StringBuilder()
  let segment = StringBuilder()
  let mut current = ("", false, false, false)
  for index, run in runs {
    let (bold, italic, mono) = if emphasis {
      markdown_font_style(run)
    } else {
      (false, false, false)
    }
    let style = (markdown_run_link(content, run, options), bold, italic, mono)
    let separator = if index == 0 || run.separator == 0 {
      ""
    } else if preserve_newlines && run.separator == 2 {
      "\n"
    } else {
      " "
    }
    if index > 0 && current != style {
      markdown_flush_span(
        output,
        segment.to_string(),
        current,
        heading,
        emphasis,
      )
      segment.reset()
      output.write_string(separator)
    } else {
      segment.write_string(separator)
    }
    current = style
    segment.write_string(
      if preserve_newlines {
        run.text
      } else {
        run.text.replace(old="\n", new=" ")
      },
    )
  }
  markdown_flush_span(output, segment.to_string(), current, heading, emphasis)
  let text = output.to_string()
  (if emphasis { markdown_trim_prose(text) } else { text.trim() }).to_owned()
}
