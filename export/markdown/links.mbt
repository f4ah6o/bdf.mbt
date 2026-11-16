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
fn markdown_flush_link(
  output : StringBuilder,
  raw : String,
  url : String,
) -> Unit {
  if url == "" {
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
  output.write_string("[" + markdown_escape(core) + "](" + url + ")")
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
) -> String {
  let output = StringBuilder()
  let segment = StringBuilder()
  let mut current = ""
  for index, run in runs {
    let url = markdown_run_link(content, run, options)
    let separator = if index == 0 || run.separator == 0 {
      ""
    } else if preserve_newlines && run.separator == 2 {
      "\n"
    } else {
      " "
    }
    if index > 0 && current != url {
      markdown_flush_link(output, segment.to_string(), current)
      segment.reset()
      output.write_string(separator)
    } else {
      segment.write_string(separator)
    }
    current = url
    segment.write_string(
      if preserve_newlines {
        run.text
      } else {
        run.text.replace(old="\n", new=" ")
      },
    )
  }
  markdown_flush_link(output, segment.to_string(), current)
  output.to_string().trim().to_string()
}
