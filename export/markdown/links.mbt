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
fn markdown_font_emphasis(run : @render.TextRun) -> (Bool, Bool) {
  guard run.font is Some(font) else { return (false, false) }
  let bold = font.weight >= 600
  let italic = font.style != 0
  if bold || italic {
    // Upstream gives monospaced runs code styling instead of emphasis.
    let family = font.family.to_lower()
    for
      name in [
        "monospace", "courier", "mono", "consolas", "menlo", "source code", "fira code",
        "cascadia",
      ] {
      if family.contains(name) {
        return (false, false)
      }
    }
  }
  (bold, italic)
}

///|
fn markdown_flush_span(
  output : StringBuilder,
  raw : String,
  style : (String, Bool, Bool),
  heading : Bool,
) -> Unit {
  let (url, bold, italic) = style
  let markers = (if bold && !heading { "**" } else { "" }) +
    (if italic { "*" } else { "" })
  if url == "" && markers == "" {
    output.write_string(markdown_escape(raw))
    return
  }
  let core = raw.trim().to_string()
  if core == "" {
    output.write_string(raw)
    return
  }
  let leading = raw.length() - raw.trim_start().length()
  let trailing = raw.length() - raw.trim_end().length()
  output.write_string(raw[:leading].to_owned())
  let styled = markers + markdown_escape(core) + markers
  if url == "" {
    output.write_string(styled)
  } else {
    output.write_string("[" + styled + "](" + url + ")")
  }
  if trailing > 0 {
    output.write_string(raw[raw.length() - trailing:].to_owned())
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
) -> String {
  let output = StringBuilder()
  let segment = StringBuilder()
  let mut current = ("", false, false)
  for index, run in runs {
    let (bold, italic) = if emphasis {
      markdown_font_emphasis(run)
    } else {
      (false, false)
    }
    let style = (markdown_run_link(content, run, options), bold, italic)
    let separator = if index == 0 || run.separator == 0 {
      ""
    } else if preserve_newlines && run.separator == 2 {
      "\n"
    } else {
      " "
    }
    if index > 0 && current != style {
      markdown_flush_span(output, segment.to_string(), current, heading)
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
  markdown_flush_span(output, segment.to_string(), current, heading)
  output.to_string().trim().to_string()
}
